# =============================================================================
# sign.ps1 : signature Authenticode des binaires Grand-Désert.
# -----------------------------------------------------------------------------
# apcom solutions SA — à exécuter AVEC le certificat de signature de code apcom.
# Ce script ne contient AUCUN secret : la clé privée reste dans le magasin de
# certificats Windows (ou un HSM/token via CSP), jamais dans l'arbre versionné.
#
# Il signe, en SHA-256 avec horodatage RFC-3161 (obligatoire pour que la
# signature reste valide après expiration du certificat), les artefacts dans le
# bon ORDRE : d'abord les binaires internes (chrome.exe, chrome.dll) AVANT que
# mini_installer ne les empaquète, puis les installateurs.
#
# Prérequis : un certificat de signature de code (OV ou, recommandé, EV pour une
# réputation SmartScreen immédiate) présent dans Cert:\CurrentUser\My (ou
# Cert:\LocalMachine\My), identifié par son empreinte (thumbprint). Pour un
# token/HSM, signtool utilise la clé via le CSP : passer -Thumbprint suffit.
#
# EXEMPLES
#   # Signer les binaires officiels avant packaging :
#   .\sign.ps1 -Thumbprint <THUMBPRINT> -Stage binaries
#   # Signer les installateurs après packaging :
#   .\sign.ps1 -Thumbprint <THUMBPRINT> -Stage installers
#   # Tout vérifier sans signer :
#   .\sign.ps1 -VerifyOnly
# =============================================================================
[CmdletBinding()]
param(
  # Empreinte SHA-1 du certificat de signature dans le magasin Windows.
  [string]$Thumbprint,
  # Quels artefacts : 'binaries' (chrome.exe/chrome.dll avant mini_installer),
  # 'installers' (mini_installer.exe + Installer-Grand-Desert.exe), 'all'.
  [ValidateSet('binaries','installers','all')]
  [string]$Stage = 'all',
  # Racine du build officiel.
  [string]$OutDir = 'C:\cr\chromium\src\out\Official',
  # Installateur habillé final (NSIS), relatif à ce dossier.
  [string]$Installer = 'Installer-Grand-Desert.exe',
  # URL d'horodatage RFC-3161 (neutre ; remplaçable par la TSA retenue par apcom).
  [string]$TimestampUrl = 'http://timestamp.digicert.com',
  # Ne rien signer : seulement vérifier les signatures présentes.
  [switch]$VerifyOnly
)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path

function Find-SignTool {
  $roots = @(
    "${env:ProgramFiles(x86)}\Windows Kits\10\bin",
    "${env:ProgramFiles}\Windows Kits\10\bin"
  )
  $cands = foreach ($r in $roots) {
    if (Test-Path $r) {
      Get-ChildItem $r -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match '\\x64\\' }
    }
  }
  $pick = $cands | Sort-Object { $_.VersionInfo.ProductVersion } -Descending | Select-Object -First 1
  if (-not $pick) { throw "signtool.exe introuvable (installer le SDK Windows)." }
  return $pick.FullName
}

function Resolve-Targets {
  param([string]$Stage)
  $bin = @('chrome.exe','chrome.dll') | ForEach-Object { Join-Path $OutDir $_ }
  $ins = @(
    (Join-Path $OutDir 'mini_installer.exe'),
    (Join-Path (Join-Path $here 'stage') 'mini_installer.exe'),
    (Join-Path $here $Installer)
  )
  switch ($Stage) {
    'binaries'   { $bin }
    'installers' { $ins }
    default      { $bin + $ins }
  }
}

$signtool = Find-SignTool
Write-Host "signtool : $signtool" -ForegroundColor DarkCyan
$targets = Resolve-Targets -Stage $Stage | Where-Object { Test-Path $_ } | Select-Object -Unique

if (-not $targets) { Write-Warning "Aucun artefact trouvé à traiter pour l'étape '$Stage'."; return }

if ($VerifyOnly) {
  foreach ($f in $targets) {
    Write-Host "== vérif : $f ==" -ForegroundColor Cyan
    & $signtool verify /pa /v $f
  }
  return
}

if (-not $Thumbprint) { throw "-Thumbprint requis pour signer (ou utiliser -VerifyOnly)." }

foreach ($f in $targets) {
  Write-Host "== signe : $f ==" -ForegroundColor Cyan
  & $signtool sign /sha1 $Thumbprint /fd SHA256 /td SHA256 /tr $TimestampUrl /d "Grand-Désert" /du "https://apcom.app" $f
  if ($LASTEXITCODE -ne 0) { throw "Échec de signature : $f (code $LASTEXITCODE)" }
  & $signtool verify /pa /v $f
  if ($LASTEXITCODE -ne 0) { throw "Signature invalide après signature : $f" }
}
Write-Host "== Signature + vérification OK ($($targets.Count) fichier(s)) ==" -ForegroundColor Green
