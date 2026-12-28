# Positionne la copie Chromium officielle sur la version suivie, proprement.
$ErrorActionPreference = "Stop"
$Version = "159.0.8154.112"
$Src     = "C:\cr\chromium\src"
$env:Path = "C:\cr\depot_tools;$env:Path"
$env:DEPOT_TOOLS_WIN_TOOLCHAIN = "0"

Write-Host "== Sync Chromium $Version ==" -ForegroundColor Cyan
Set-Location $Src
git fetch origin "+refs/tags/$Version:refs/tags/$Version" --no-tags
git checkout -f $Version
& C:\cr\depot_tools\gclient.bat sync --with_branch_heads --with_tags -D --force --reset --jobs 2
& C:\cr\depot_tools\gclient.bat runhooks
Write-Host "== Sync OK : $(git describe --tags) ==" -ForegroundColor Green
