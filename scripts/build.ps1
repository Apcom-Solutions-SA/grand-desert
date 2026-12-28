# Compile Grand-Désert (config de distribution config\args.gn).
# -Out : dossier de sortie (défaut out\GrandDesert).
# -Jobs : parallélisme ninja. Le build OFFICIEL (is_official_build + LTO +
#   bundlers node) sature la mémoire à pleine charge ; sur une machine 64 Go
#   avec un petit fichier de pagination, 12 évite l'erreur WinError 1455
#   (« fichier de pagination insuffisant »). Monter si le pagefile est large.
# -Installer : compile aussi mini_installer.exe (à utiliser avec out\Official).
param([string]$Out = "out\GrandDesert", [int]$Jobs = 12, [switch]$Installer)
$ErrorActionPreference = "Stop"
$Src    = "C:\cr\chromium\src"
$Tuning = Split-Path $PSScriptRoot -Parent
$env:Path = "C:\cr\depot_tools;$env:Path"
$env:DEPOT_TOOLS_WIN_TOOLCHAIN = "0"

Set-Location $Src
New-Item -ItemType Directory -Force $Out | Out-Null
Copy-Item (Join-Path $Tuning "config\args.gn") "$Out\args.gn" -Force

# Secret de build : jeton du « gate » grand-desert.ch. Lu depuis un fichier LOCAL
# NON versionné (config\apcom-search-token.local) et injecté dans l'args.gn de
# SORTIE uniquement — jamais dans le fichier versionné config\args.gn.
# Absent -> arg vide -> le throttle est un no-op (page brandee « Acces reserve »).
$TokenFile = Join-Path $Tuning "config\apcom-search-token.local"
if (Test-Path $TokenFile) {
  $Token = (Get-Content $TokenFile -Raw).Trim()
  if ($Token) {
    Add-Content "$Out\args.gn" "`ngrand_desert_search_token=`"$Token`""
    Write-Host "  jeton grand-desert.ch injecte dans $Out\args.gn (gate actif)" -ForegroundColor DarkCyan
  }
} else {
  Write-Host "  (pas de jeton local : gate inactif, build sans secret)" -ForegroundColor DarkYellow
}

# Extensions installées (Proton Pass, uBlock Origin Lite) : la charge utile
# est déposée dans l'arbre source, puis copiée par la règle GN
# //chrome/browser/extensions/default_extensions (dont dépend mini_installer).
# Ne PAS la copier directement dans $Out : mini_installer l'écraserait.
$extRel = "chrome\browser\extensions\default_extensions"
Copy-Item (Join-Path $Tuning "overlay\$extRel\BUILD.gn") (Join-Path $Src $extRel) -Force
Copy-Item (Join-Path $Tuning "extensions\*") (Join-Path $Src $extRel) -Force
# Copy-Item conserve la date d'origine : plus ancienne que la sortie, elle ferait
# croire au build que rien n'a changé. Supprimer la sortie force la recopie.
if (Test-Path "$Out\extensions") { Remove-Item "$Out\extensions\*" -Force }

Write-Host "== gn gen $Out ==" -ForegroundColor Cyan
& C:\cr\depot_tools\gn.bat gen $Out
$Targets = @("chrome", "chrome/browser/extensions/default_extensions")
if ($Installer) { $Targets += "mini_installer" }
Write-Host "== autoninja $Targets (-j $Jobs) ==" -ForegroundColor Cyan
& C:\cr\depot_tools\autoninja.bat -C $Out -j $Jobs @Targets
if ($LASTEXITCODE -ne 0) { throw "Echec build" }

Write-Host "== Build OK -> $Src\$Out\chrome.exe ==" -ForegroundColor Green
