# =====================================================================
# Grand-Désert - revert.ps1
# Ramène le checkout officiel à l'état vierge du tag épinglé (.112),
# en défaisant overlay + patches + domain substitution.
# =====================================================================
$ErrorActionPreference = "Stop"
$Src         = "C:\cr\chromium\src"
$Version     = "159.0.8154.112"
$DomsubCache = "C:\cr\_domsub_cache.tar.gz"
$env:Path    = "C:\cr\depot_tools;$env:Path"

# 1) Revert domain substitution via le cache (best-effort ; le sync --reset le referait de toute façon)
if (Test-Path $DomsubCache) {
  Write-Host "== Revert domain substitution (cache) ==" -ForegroundColor Cyan
  try {
    & C:\cr\depot_tools\python3.bat C:\cr\ungoogled\utils\domain_substitution.py revert -c $DomsubCache $Src
  } catch { Write-Host "  (revert cache ignore : $_)" -ForegroundColor Yellow }
}

# 2) Remise au tag + reset complet de toutes les dépendances gclient
Write-Host "== git checkout + gclient sync --reset ==" -ForegroundColor Cyan
git -C $Src checkout -f $Version
& C:\cr\depot_tools\gclient.bat sync --with_branch_heads --with_tags -D --force --reset --jobs 2
if ($LASTEXITCODE -ne 0) { throw "Echec gclient sync --reset" }

# 3) Nettoyage des fichiers non suivis ajoutés par l'overlay/les patches
Write-Host "== git clean (fichiers non suivis) ==" -ForegroundColor Cyan
git -C $Src clean -fd

Write-Host "== Checkout revenu vierge ($Version) ==" -ForegroundColor Green
