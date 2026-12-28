# =====================================================================
# Grand-Désert - apply.ps1
# Applique le tuning de-googling + corporate PAR-DESSUS le checkout officiel.
# Ordre (conforme ungoogled) : overlay -> patches core -> patches Windows
#   -> patches locaux (branding/corporate) -> domain substitution.
# Réversible : scripts\revert.ps1 (gclient sync --reset + revert domain sub via cache).
# =====================================================================
$ErrorActionPreference = "Stop"
$Src          = "C:\cr\chromium\src"
$Tuning       = Split-Path $PSScriptRoot -Parent
$Ungoogled    = "C:\cr\ungoogled"
$UngoogledWin = "C:\cr\ungoogled-win"
$PatchBin     = "C:\Program Files\Git\usr\bin\patch.exe"
$Py           = "C:\cr\depot_tools\python3.bat"
$DomsubCache  = "C:\cr\_domsub_cache.tar.gz"
$env:Path     = "C:\cr\depot_tools;$env:Path"

function Apply-PatchFile([string]$file) {
  & $PatchBin -p1 --ignore-whitespace -i "$file" -d "$Src" --no-backup-if-mismatch --forward
  if ($LASTEXITCODE -ne 0) { throw "Echec patch : $file" }
}

# 1) Overlay de fichiers (BRANDING, etc.)
Write-Host "== 1/5 Overlay de fichiers ==" -ForegroundColor Cyan
$overlay = Join-Path $Tuning "overlay"
if (Test-Path $overlay) {
  Get-ChildItem $overlay -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($overlay.Length + 1)
    $dst = Join-Path $Src $rel
    New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
    Copy-Item $_.FullName $dst -Force
    Write-Host "  overlay -> $rel"
  }
}

# 2) Patches ungoogled CORE (série complète)
Write-Host "== 2/5 Patches ungoogled core ==" -ForegroundColor Cyan
$coreRoot = Join-Path $Ungoogled "patches"
$coreSeries = Get-Content (Join-Path $coreRoot "series") | ForEach-Object { $_.Trim() } |
  Where-Object { $_ -ne "" -and -not $_.StartsWith("#") }
foreach ($p in $coreSeries) { Apply-PatchFile (Join-Path $coreRoot $p) }
Write-Host "  $($coreSeries.Count) patches core OK"

# 3) Patches Windows - sous-ensemble retenu (voir patches\windows.series)
Write-Host "== 3/5 Patches Windows (sous-ensemble) ==" -ForegroundColor Cyan
$winRoot = Join-Path $UngoogledWin "patches"
$winSeries = Get-Content (Join-Path $Tuning "patches\windows.series") | ForEach-Object { $_.Trim() } |
  Where-Object { $_ -ne "" -and -not $_.StartsWith("#") }
foreach ($p in $winSeries) { Apply-PatchFile (Join-Path $winRoot $p) }
Write-Host "  $($winSeries.Count) patches Windows OK"

# 4) Patches locaux (branding / corporate : 0001, 0002, ...)
Write-Host "== 4/5 Patches locaux (corporate) ==" -ForegroundColor Cyan
$localPatches = Get-ChildItem (Join-Path $Tuning "patches") -Filter "0*.patch" | Sort-Object Name
foreach ($p in $localPatches) { Write-Host "  $($p.Name)"; Apply-PatchFile $p.FullName }

# 4b) Patches Grand-Désert (thème Dark Alpine, NTP exploration, first-run brandé,
#     préinstallation Proton Pass). Générés à partir de l'arbre post-ungoogled ;
#     neutres vis-à-vis du domain substitution (aucun domaine à substituer dans les
#     hunks), donc appliqués ici, avant la substitution. Les NOUVEAUX fichiers
#     (chrome/.../exploration/*) sont fournis par l'overlay (étape 1).
$gdDir = Join-Path $Tuning "patches\grand-desert"
if (Test-Path $gdDir) {
  $gdPatches = Get-ChildItem $gdDir -Filter "*.patch" | Sort-Object Name
  foreach ($p in $gdPatches) { Write-Host "  grand-desert/$($p.Name)"; Apply-PatchFile $p.FullName }
  Write-Host "  $($gdPatches.Count) patches Grand-Desert OK"
}

# 5) Domain substitution (ceinture + bretelles de-googling)
Write-Host "== 5/5 Domain substitution ==" -ForegroundColor Cyan
if (Test-Path $DomsubCache) { Remove-Item $DomsubCache -Force }
& $Py (Join-Path $Ungoogled "utils\domain_substitution.py") apply `
  -r (Join-Path $Ungoogled "domain_regex.list") `
  -f (Join-Path $UngoogledWin "domain_substitution.list") `
  -c $DomsubCache $Src
if ($LASTEXITCODE -ne 0) { throw "Echec domain substitution" }

# 6) Patches CŒUR (rebrand étendu : settings/components/extensions + xtb FR, section compte).
#    Générés à partir de l'arbre POST-domain-substitution (leurs hunks contiennent des domaines
#    déjà substitués), donc appliqués APRÈS l'étape 5. Contexte = arbre final.
$coeurDir = Join-Path $Tuning "patches\coeur"
if (Test-Path $coeurDir) {
  Write-Host "== 6/6 Patches CŒUR (post-domain-sub) ==" -ForegroundColor Cyan
  $coeurPatches = Get-ChildItem $coeurDir -Filter "*.patch" | Sort-Object Name
  foreach ($p in $coeurPatches) { Write-Host "  coeur/$($p.Name)"; Apply-PatchFile $p.FullName }
  Write-Host "  $($coeurPatches.Count) patches CŒUR OK"
}

Write-Host "== Tuning Grand-Desert applique ==" -ForegroundColor Green
