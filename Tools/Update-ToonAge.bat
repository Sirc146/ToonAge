@echo off
setlocal
title ToonAge 1-Click Updater
echo ============================================================
echo   ToonAge 1-Click Updater (All WoW Flavors + WoW Forever)
echo ============================================================
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop'; " ^
  "$branch = if ($env:TOONAGE_BRANCH) { $env:TOONAGE_BRANCH } else { 'antigravity/sprint2-public-polish' }; " ^
  "$zipUrl = 'https://github.com/Sirc146/ToonAge/archive/refs/heads/' + $branch + '.zip'; " ^
  "$candidates = @('C:\Program Files (x86)\World of Warcraft', 'C:\Program Files\World of Warcraft', 'D:\World of Warcraft', 'E:\World of Warcraft'); " ^
  "$wowRoot = $null; " ^
  "foreach ($c in $candidates) { if (Test-Path $c) { $wowRoot = $c; break } }; " ^
  "if (-not $wowRoot) { " ^
  "  $wowRoot = Read-Host 'Enter your World of Warcraft folder path (e.g. C:\Program Files (x86)\World of Warcraft)'; " ^
  "}; " ^
  "if (-not (Test-Path $wowRoot)) { throw ('World of Warcraft folder not found: ' + $wowRoot) }; " ^
  "Write-Host ('WoW folder: ' + $wowRoot) -ForegroundColor Cyan; " ^
  "$tmp = Join-Path $env:TEMP ('ToonAgeUpdate_' + [guid]::NewGuid().ToString('N')); " ^
  "New-Item -ItemType Directory -Path $tmp -Force | Out-Null; " ^
  "try { " ^
  "  $zipPath = Join-Path $tmp 'toonage.zip'; " ^
  "  Write-Host ('Downloading latest ToonAge (' + $branch + ') ...') -ForegroundColor Yellow; " ^
  "  Invoke-WebRequest -Uri $zipUrl -OutFile $zipPath -UseBasicParsing; " ^
  "  Expand-Archive -Path $zipPath -DestinationPath $tmp -Force; " ^
  "  $src = Get-ChildItem -Path $tmp -Directory | Select-Object -First 1; " ^
  "  if (-not $src) { throw 'Extracted archive had no root folder.' }; " ^
  "  $flavors = @( " ^
  "    @{ Dir = '_forever_';     Toc = 'ToonAge_Camelot.toc';  Label = 'WoW Forever' }, " ^
  "    @{ Dir = '_retail_';      Toc = 'ToonAge_Mainline.toc'; Label = 'Retail' }, " ^
  "    @{ Dir = '_ptr_';         Toc = 'ToonAge_Mainline.toc'; Label = 'PTR' }, " ^
  "    @{ Dir = '_xptr_';        Toc = 'ToonAge_Mainline.toc'; Label = 'XPTR' }, " ^
  "    @{ Dir = '_anniversary_'; Toc = 'ToonAge_TBC.toc';      Label = 'TBC Anniversary' }, " ^
  "    @{ Dir = '_classic_';     Toc = 'ToonAge_Mists.toc';    Label = 'Mists Classic' }, " ^
  "    @{ Dir = '_classic_era_'; Toc = 'ToonAge_Vanilla.toc';  Label = 'Classic Era' } " ^
  "  ); " ^
  "  $excludeDirs = @('.git', '.github', '.agents', 'Tools', 'Docs', 'Releases', 'Archive', 'deepseek-tui', '_workflows'); " ^
  "  $installed = 0; " ^
  "  foreach ($fl in $flavors) { " ^
  "    $flRoot = Join-Path $wowRoot $fl.Dir; " ^
  "    if (Test-Path $flRoot) { " ^
  "      $addons = Join-Path $flRoot 'Interface\AddOns'; " ^
  "      New-Item -ItemType Directory -Path $addons -Force | Out-Null; " ^
  "      $dest = Join-Path $addons 'ToonAge'; " ^
  "      if (Test-Path $dest) { Remove-Item -Path $dest -Recurse -Force }; " ^
  "      New-Item -ItemType Directory -Path $dest -Force | Out-Null; " ^
  "      Get-ChildItem -Path $src.FullName -Force | Where-Object { $excludeDirs -notcontains $_.Name -and $_.Name -notlike '.*' } | Copy-Item -Destination $dest -Recurse -Force; " ^
  "      $tocSrc = Join-Path $dest $fl.Toc; " ^
  "      if (Test-Path $tocSrc) { " ^
  "        Copy-Item -Path $tocSrc -Destination (Join-Path $dest 'ToonAge.toc') -Force; " ^
  "        if ($fl.Dir -eq '_forever_') { Copy-Item -Path $tocSrc -Destination (Join-Path $dest 'ToonAge_Mainline.toc') -Force }; " ^
  "      }; " ^
  "      Write-Host ('  [OK] Updated ' + $fl.Label + ' -> ' + $dest) -ForegroundColor Green; " ^
  "      $installed++; " ^
  "    } " ^
  "  }; " ^
  "  if ($installed -eq 0) { Write-Host 'No WoW flavor folders (_forever_, _retail_, etc.) found inside that path.' -ForegroundColor Red } " ^
  "  else { Write-Host ''; Write-Host ('Done! Updated ' + $installed + ' WoW client(s). SavedVariables were untouched. Type /reload in-game.') -ForegroundColor Green }; " ^
  "} finally { " ^
  "  if (Test-Path $tmp) { Remove-Item -Path $tmp -Recurse -Force -ErrorAction SilentlyContinue } " ^
  "}"

echo.
pause
