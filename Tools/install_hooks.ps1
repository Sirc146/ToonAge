[CmdletBinding()]
param(
    [switch]$Verify
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$expectedHooksPath = "Tools/hooks"
$requiredFiles = @("pre-commit", "pre_commit.py", "pre-push", "pre_push.py")

if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
    Write-Error "[FAIL] Not a git repository root: $repoRoot"
    exit 1
}

foreach ($f in $requiredFiles) {
    $full = Join-Path (Join-Path $repoRoot "Tools/hooks") $f
    if (-not (Test-Path $full)) {
        Write-Error "[FAIL] Missing required tracked hook file: Tools/hooks/$f"
        exit 1
    }
}

$currentPath = (git -C $repoRoot config --local --get core.hooksPath 2>$null)
if ($LASTEXITCODE -ne 0) {
    $currentPath = ""
} else {
    $currentPath = "$currentPath".Trim()
}

if ($Verify) {
    if ($currentPath -ne $expectedHooksPath) {
        Write-Error "[FAIL] core.hooksPath is '$currentPath' (expected '$expectedHooksPath'). Run Tools/install_hooks.ps1."
        exit 1
    }
    Write-Output "[OK] Git hooks verified: core.hooksPath = $currentPath"
    exit 0
}

if ($currentPath -and ($currentPath -ne $expectedHooksPath)) {
    Write-Error "[REFUSED] core.hooksPath is already set to '$currentPath'. Will not overwrite existing configuration."
    exit 1
}

$gitHooksDir = (git -C $repoRoot rev-parse --git-path hooks 2>$null)
if ($LASTEXITCODE -ne 0) {
    Write-Error "[FAIL] Unable to resolve git hooks directory."
    exit 1
}
$gitHooksDir = "$gitHooksDir".Trim()
if (-not [System.IO.Path]::IsPathRooted($gitHooksDir)) {
    $gitHooksDir = Join-Path $repoRoot $gitHooksDir
}

if (Test-Path $gitHooksDir) {
    $existing = Get-ChildItem -Path $gitHooksDir -File -Force | Where-Object { -not $_.Name.EndsWith(".sample") }
    if ($existing.Count -gt 0) {
        $names = ($existing | ForEach-Object { $_.Name }) -join ", "
        Write-Error "[REFUSED] Existing hook(s) found in .git/hooks/: $names. Remove or merge them manually before running install_hooks.ps1."
        exit 1
    }
}

git -C $repoRoot config --local core.hooksPath $expectedHooksPath
if ($LASTEXITCODE -ne 0) {
    Write-Error "[FAIL] Failed to set core.hooksPath to $expectedHooksPath."
    exit 1
}

Write-Output "[OK] Configured core.hooksPath = $expectedHooksPath"
exit 0
