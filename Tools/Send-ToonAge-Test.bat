@echo off
setlocal
title ToonAge -- Send Self-Test to Discord
echo ============================================================
echo   ToonAge 1-Click Self-Test Exporter (100%% Verbatim)
echo ============================================================
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop'; " ^
  "$q = [char]34; $bs = [char]92; " ^
  "$candidates = @(); " ^
  "if ($env:TOONAGE_WOW_ROOT) { $candidates += $env:TOONAGE_WOW_ROOT }; " ^
  "try { " ^
  "  $reg = Get-ItemProperty -Path 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft' -Name InstallPath -ErrorAction SilentlyContinue; " ^
  "  if ($reg -and $reg.InstallPath) { $candidates += $reg.InstallPath.TrimEnd($bs) }; " ^
  "} catch {}; " ^
  "$candidates += @('C:\Program Files (x86)\World of Warcraft', 'C:\Program Files\World of Warcraft', 'D:\World of Warcraft', 'E:\World of Warcraft'); " ^
  "$wowRoot = $null; " ^
  "foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { $wowRoot = $c; break } }; " ^
  "if (-not $wowRoot) { " ^
  "  $wowRoot = Read-Host 'Enter your World of Warcraft folder path (e.g. C:\Program Files (x86)\World of Warcraft)'; " ^
  "}; " ^
  "if (-not (Test-Path $wowRoot)) { throw ('World of Warcraft folder not found: ' + $wowRoot) }; " ^
  "$flavors = @('_forever_', '_retail_', '_ptr_', '_xptr_', '_anniversary_', '_classic_', '_classic_era_'); " ^
  "$svFiles = @(); " ^
  "foreach ($fl in $flavors) { " ^
  "  $acctDir = Join-Path (Join-Path $wowRoot $fl) 'WTF\Account'; " ^
  "  if (Test-Path $acctDir) { " ^
  "    Get-ChildItem -Path $acctDir -Directory -ErrorAction SilentlyContinue | ForEach-Object { " ^
  "      $sv = Join-Path $_.FullName 'SavedVariables\ToonAge.lua'; " ^
  "      if (Test-Path $sv) { $svFiles += [PSCustomObject]@{ Flavor = $fl; File = (Get-Item $sv) } }; " ^
  "    }; " ^
  "  }; " ^
  "}; " ^
  "if ($svFiles.Count -eq 0) { " ^
  "  Write-Host 'No ToonAge SavedVariables found yet.' -ForegroundColor Yellow; " ^
  "  Write-Host 'In WoW: open ToonAge Settings -> Run Self-test -> click Save & Reload, then run this again.' -ForegroundColor White; " ^
  "  exit 1; " ^
  "}; " ^
  "$unesc = { param($s) " ^
  "  $sb = New-Object System.Text.StringBuilder; $i = 0; " ^
  "  while ($i -lt $s.Length) { " ^
  "    if ($s[$i] -eq $bs -and ($i + 1) -lt $s.Length) { " ^
  "      $n = $s[$i + 1]; " ^
  "      if ($n -eq 'n') { [void]$sb.Append([char]10) } " ^
  "      elseif ($n -eq 'r') { [void]$sb.Append([char]13) } " ^
  "      elseif ($n -eq 't') { [void]$sb.Append([char]9) } " ^
  "      else { [void]$sb.Append($n) }; " ^
  "      $i += 2; " ^
  "    } else { [void]$sb.Append($s[$i]); $i++ }; " ^
  "  }; " ^
  "  return $sb.ToString(); " ^
  "}; " ^
  "$extractBlock = { param($text, $keyName) " ^
  "  $needle = '[' + $q + $keyName + $q + ']'; " ^
  "  $idx = $text.IndexOf($needle); " ^
  "  if ($idx -lt 0) { return $null }; " ^
  "  $open = $text.IndexOf('{', $idx); " ^
  "  if ($open -lt 0) { return $null }; " ^
  "  $depth = 0; $inStr = $false; $esc = $false; " ^
  "  for ($k = $open; $k -lt $text.Length; $k++) { " ^
  "    $ch = $text[$k]; " ^
  "    if ($inStr) { if ($esc) { $esc = $false } elseif ($ch -eq $bs) { $esc = $true } elseif ($ch -eq $q) { $inStr = $false }; continue }; " ^
  "    if ($ch -eq $q) { $inStr = $true } elseif ($ch -eq '{') { $depth++ } elseif ($ch -eq '}') { $depth--; if ($depth -eq 0) { return $text.Substring($open + 1, $k - $open - 1) } }; " ^
  "  }; " ^
  "  return $null; " ^
  "}; " ^
  "$stKey = '[' + $q + 'selfTest' + $q + ']'; " ^
  "$picked = $null; $pickedText = $null; " ^
  "foreach ($item in ($svFiles | Sort-Object { $_.File.LastWriteTime } -Descending)) { " ^
  "  $raw = [System.IO.File]::ReadAllText($item.File.FullName, [System.Text.Encoding]::UTF8); " ^
  "  if ($raw.IndexOf($stKey) -ge 0) { $picked = $item; $pickedText = $raw; break }; " ^
  "}; " ^
  "if (-not $picked) { " ^
  "  Write-Host 'No saved self-test found in ToonAge.lua yet.' -ForegroundColor Yellow; " ^
  "  Write-Host 'In WoW: open ToonAge Settings -> Run Self-test -> click Save & Reload, then run this again.' -ForegroundColor White; " ^
  "  exit 1; " ^
  "}; " ^
  "$stBody = & $extractBlock $pickedText 'selfTest'; " ^
  "$linesBody = if ($stBody) { & $extractBlock $stBody 'lines' } else { $null }; " ^
  "$flavorTag = $picked.Flavor.Trim('_'); $testStamp = ''; " ^
  "$pFlavor = '\[' + $q + 'flavor' + $q + '\]\s*=\s*' + $q + '([^' + $q + ']+)' + $q; " ^
  "$pAt = '\[' + $q + 'at' + $q + '\]\s*=\s*' + $q + '([^' + $q + ']+)' + $q; " ^
  "if ($stBody -match $pFlavor) { $flavorTag = $Matches[1] }; " ^
  "if ($stBody -match $pAt) { $testStamp = $Matches[1] }; " ^
  "$strPat = '^\s*' + $q + '((?:\\.|[^' + $q + '\\])*)' + $q + ',?\s*(?:--.*)?$'; " ^
  "$lines = [System.Collections.Generic.List[string]]::new(); " ^
  "if ($linesBody) { " ^
  "  foreach ($ln in ($linesBody -split [string][char]10)) { " ^
  "    $trimLn = $ln.TrimEnd([char]13); " ^
  "    if ($trimLn -match $strPat) { $lines.Add((& $unesc $Matches[1])) }; " ^
  "  }; " ^
  "}; " ^
  "$errEntries = [System.Collections.Generic.List[string]]::new(); " ^
  "$errBody = & $extractBlock $pickedText 'errorLog'; " ^
  "if ($errBody) { " ^
  "  $blocks = [regex]::Matches($errBody, '\{[^{}]*\}'); $idx = 0; " ^
  "  $mkField = { param($fn) '\[' + $q + $fn + $q + '\]\s*=\s*' + $q + '((?:\\.|[^' + $q + '\\])*)' + $q }; " ^
  "  $pT = & $mkField 'time'; $pS = & $mkField 'source'; $pM = & $mkField 'msg'; $pK = & $mkField 'stack'; " ^
  "  foreach ($m in $blocks) { " ^
  "    $b = $m.Value; $idx++; " ^
  "    $t = if ($b -match $pT) { & $unesc $Matches[1] } else { '' }; " ^
  "    $s = if ($b -match $pS) { & $unesc $Matches[1] } else { '' }; " ^
  "    $mg = if ($b -match $pM) { & $unesc $Matches[1] } else { '' }; " ^
  "    $sk = if ($b -match $pK) { & $unesc $Matches[1] } else { '' }; " ^
  "    $errEntries.Add(('[' + $idx + '] ' + $t + ' | ' + $s)); " ^
  "    $errEntries.Add('  ' + $mg); " ^
  "    if ($sk) { $errEntries.Add('  Stack: ' + $sk) }; " ^
  "  }; " ^
  "}; " ^
  "$out = [System.Collections.Generic.List[string]]::new(); " ^
  "foreach ($l in $lines) { $out.Add($l) }; " ^
  "$out.Add(''); " ^
  "if ($errEntries.Count -gt 0) { " ^
  "  $out.Add('== Saved Error Log =='); " ^
  "  foreach ($e in $errEntries) { $out.Add($e) }; " ^
  "} else { " ^
  "  $out.Add('== Saved Error Log: 0 entries =='); " ^
  "}; " ^
  "$stamp = Get-Date -Format 'yyyy-MM-dd_HHmm'; " ^
  "$outDir = if ($env:TOONAGE_OUT_DIR) { $env:TOONAGE_OUT_DIR } else { $env:TEMP }; " ^
  "$outFile = Join-Path $outDir ('ToonAge-Report-' + $flavorTag + '-' + $stamp + '.txt'); " ^
  "$utf8NoBom = New-Object System.Text.UTF8Encoding($false); " ^
  "[System.IO.File]::WriteAllLines($outFile, $out, $utf8NoBom); " ^
  "if (-not $env:TOONAGE_NO_CLIPBOARD) { Set-Clipboard -Path $outFile }; " ^
  "$kb = [math]::Round((Get-Item $outFile).Length / 1024, 1); " ^
  "Write-Host ('Found test: ' + $flavorTag + ' (' + $testStamp + ') -- ' + $lines.Count + ' lines, ' + $kb + ' KB') -ForegroundColor Cyan; " ^
  "Write-Host ('Saved file: ' + $outFile) -ForegroundColor DarkGray; " ^
  "Write-Host ''; " ^
  "Write-Host '============================================================' -ForegroundColor Green; " ^
  "Write-Host '  READY TO SEND IN DISCORD! (100%% Full Verbatim Report)' -ForegroundColor Green; " ^
  "Write-Host '============================================================' -ForegroundColor Green; " ^
  "Write-Host '  1. Click into your Discord chat' -ForegroundColor White; " ^
  "Write-Host '  2. Press  Ctrl + V' -ForegroundColor Yellow; " ^
  "Write-Host '  3. Press  Enter' -ForegroundColor Yellow; " ^
  "Write-Host '============================================================' -ForegroundColor Green;"

echo.
if not defined TOONAGE_NO_PAUSE pause
