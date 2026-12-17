# THRIFTY QA - one-command test runner.
# Assumes the Android emulator, Appium server, Express backend and ML service
# are already running (see the reproduction section of the QA report).
param(
  [switch]$CaptureTerminal,
  [switch]$SkipFlutter,
  [switch]$SkipAppium
)

$ErrorActionPreference = "Stop"
$QaDir = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent $QaDir
$LogDir = Join-Path $QaDir "evidence\logs"
$TermDir = Join-Path $QaDir "evidence\terminal"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
New-Item -ItemType Directory -Force -Path $TermDir | Out-Null
$CaptureScript = Join-Path $PSScriptRoot "capture_terminal.ps1"

function To-UnixPath([string]$p) {
  $u = $p -replace '\\', '/'
  if ($u -match '^([A-Za-z]):(.*)$') { return '/' + $Matches[1].ToLower() + $Matches[2] }
  return $u
}

function Invoke-QaStep {
  param(
    [string]$Title,
    [string]$CommandLine,
    [string]$LogName,
    [string]$ImageName,
    [string]$WorkingDirectory = $RepoRoot,
    [int]$FontHeight = 9,
    [int]$TailLines = 0,
    [string]$ShortenPrefix = ""
  )
  $log = Join-Path $LogDir $LogName
  $image = Join-Path $TermDir $ImageName
  Write-Host ""
  Write-Host "=== $Title ===" -ForegroundColor Cyan
  if ($CaptureTerminal) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $CaptureScript `
      -Title $Title -CommandLine $CommandLine -OutputImage $image -LogFile $log `
      -WorkingDirectory $WorkingDirectory -FontHeight $FontHeight -TailLines $TailLines -ShortenPrefix $ShortenPrefix
    if ($LASTEXITCODE -ne 0) { throw "Step failed: $Title" }
  } else {
    Push-Location $WorkingDirectory
    try {
      & cmd.exe /c "call $CommandLine > `"$log`" 2>&1"
      $code = $LASTEXITCODE
    } finally {
      Pop-Location
    }
    Get-Content -LiteralPath $log -ErrorAction SilentlyContinue | ForEach-Object {
      if ($_ -match '^\[PASS\]|All tests passed|RESULT:') { Write-Host $_ -ForegroundColor Green }
      elseif ($_ -match '^\[FAIL\]') { Write-Host $_ -ForegroundColor Red }
      else { Write-Host $_ }
    }
    if ($code -ne 0) { throw "Step failed: $Title (exit $code)" }
  }
}

if (-not $SkipFlutter) {
  $flutterCmd = Get-Command flutter.bat -ErrorAction SilentlyContinue
  $flutterBat = if ($flutterCmd) { $flutterCmd.Source } else { "C:\WiseBrilliance\Flutter\flutter\bin\flutter.bat" }
  $frontendDir = Join-Path $RepoRoot "frontend"
  $flutterCommand = if ($CaptureTerminal) {
    "'" + (To-UnixPath $flutterBat) + "' test"
  } else {
    "`"$flutterBat`" test"
  }
  $shorten = if ($CaptureTerminal) { (To-UnixPath (Join-Path $frontendDir "test")) + "/" } else { "" }
  Invoke-QaStep -Title "THRIFTY QA | FLUTTER TEST" -CommandLine $flutterCommand `
    -LogName "flutter_test.log" -ImageName "flutter_test_terminal.png" `
    -WorkingDirectory $frontendDir -FontHeight 7 -TailLines 20 -ShortenPrefix $shorten
}

Invoke-QaStep -Title "THRIFTY QA | API TEST" `
  -CommandLine "node Testing_QA/scripts/api/run_api_tests.js" `
  -LogName "api_test.log" -ImageName "api_test_terminal.png" -FontHeight 6

Invoke-QaStep -Title "THRIFTY QA | E2E TEST" `
  -CommandLine "node Testing_QA/scripts/e2e/run_e2e_tests.js" `
  -LogName "e2e_test.log" -ImageName "e2e_test_terminal.png" -FontHeight 9

Invoke-QaStep -Title "THRIFTY QA | BLACK-BOX CHECKLIST" `
  -CommandLine "node Testing_QA/scripts/blackbox/build_blackbox_checklist.js" `
  -LogName "blackbox_checklist.log" -ImageName "blackbox_checklist_terminal.png" -FontHeight 7

if (-not $SkipAppium) {
  Invoke-QaStep -Title "THRIFTY QA | APPIUM TEST" `
    -CommandLine "node Testing_QA/scripts/appium/run_appium_tests.js" `
    -LogName "appium_test.log" -ImageName "appium_test_terminal.png" -FontHeight 6 -TailLines 34
}

Write-Host ""
Write-Host "All selected QA suites completed. Results are in Testing_QA\evidence." -ForegroundColor Green
