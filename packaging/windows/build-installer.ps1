# build-installer.ps1 — Construit l'assistant d'installation Windows « Grand-Désert ».
# Étape 1 : copie le mini_installer.exe fraîchement compilé dans stage\.
# Étape 2 : compile l'assistant NSIS (Installer-Grand-Desert.exe).
#
# Usage :  powershell -ExecutionPolicy Bypass -File build-installer.ps1
#          [-OutDir C:\cr\chromium\src\out\Official] [-Makensis <chemin>]

param(
  [string]$OutDir  = "C:\cr\chromium\src\out\Official",
  [string]$Makensis = ""
)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $here

$mini = Join-Path $OutDir "mini_installer.exe"
if (-not (Test-Path $mini)) {
  throw "mini_installer.exe introuvable dans $OutDir. Compilez d'abord la cible Official (autoninja -C out\Official mini_installer)."
}

# Garde-fou : l'archive de mini_installer doit contenir nos extensions, à
# l'identique. Le manifeste vide de Chromium a déjà été livré par erreur.
$sevenZip = "C:\cr\chromium\src\third_party\lzma_sdk\bin\win64\7za.exe"
$archive = Join-Path $OutDir "chrome.7z"
$check = Join-Path ([IO.Path]::GetTempPath()) ("gd-ext-" + [guid]::NewGuid())
try {
  & $sevenZip e $archive "-o$check" -r external_extensions.json "*.crx" -y | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "Lecture de $archive impossible." }
  foreach ($f in Get-ChildItem (Join-Path $here "..\..\extensions") -File) {
    $packed = Join-Path $check $f.Name
    if (-not (Test-Path $packed) -or
        (Get-FileHash $packed).Hash -ne (Get-FileHash $f.FullName).Hash) {
      throw "Extension absente ou differente dans l'installateur : $($f.Name). Relancez scripts\build.ps1 -Out out\Official -Installer."
    }
    Write-Host "  extension embarquee : $($f.Name)"
  }
} finally {
  if (Test-Path $check) { Remove-Item $check -Recurse -Force }
}

New-Item -ItemType Directory -Force -Path (Join-Path $here "stage") | Out-Null
Copy-Item $mini (Join-Path $here "stage\mini_installer.exe") -Force
Write-Host "mini_installer stagé ($([math]::Round((Get-Item $mini).Length/1MB)) Mo)."

if (-not $Makensis) {
  $cand = @(
    "$env:ProgramFiles\NSIS\makensis.exe",
    "${env:ProgramFiles(x86)}\NSIS\makensis.exe",
    "$env:USERPROFILE\scoop\shims\makensis.exe"
  )
  $Makensis = $cand | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Makensis) { throw "makensis introuvable. Installez NSIS." }

Write-Host "Compilation de l'assistant avec $Makensis ..."
& $Makensis "grand-desert-setup.nsi"
if ($LASTEXITCODE -ne 0) { throw "makensis a échoué (code $LASTEXITCODE)." }

$outExe = Join-Path $here "Installer-Grand-Desert.exe"
if (Test-Path $outExe) {
  Write-Host "OK -> $outExe ($([math]::Round((Get-Item $outExe).Length/1MB)) Mo)"
} else {
  throw "L'assistant n'a pas été produit."
}
