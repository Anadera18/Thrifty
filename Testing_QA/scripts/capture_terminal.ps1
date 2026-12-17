# Runs a QA command inside a dedicated Mintty terminal window, saves its output
# to a log file, and captures a real screenshot of that terminal window.
param(
  [Parameter(Mandatory = $true)] [string]$Title,
  [Parameter(Mandatory = $true)] [string]$CommandLine,
  [Parameter(Mandatory = $true)] [string]$OutputImage,
  [Parameter(Mandatory = $true)] [string]$LogFile,
  [int]$TailLines = 0,
  [int]$FontHeight = 9,
  [string]$ShortenPrefix = "",
  [string]$WorkingDirectory = "C:\WiseBrilliance\ThriftyDevel\Thrifty",
  [int]$TimeoutSeconds = 900
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class NativeShot {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
}
"@

function To-UnixPath([string]$p) {
  $u = $p -replace '\\', '/'
  if ($u -match '^([A-Za-z]):(.*)$') {
    return '/' + $Matches[1].ToLower() + $Matches[2]
  }
  return $u
}

function Quote-Bash([string]$s) {
  return "'" + ($s -replace "'", "'\''") + "'"
}

$outDir = Split-Path -Parent $OutputImage
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
if (Test-Path $OutputImage) { Remove-Item $OutputImage -Force }

$token = [Guid]::NewGuid().ToString("N")
$tmpDir = "C:\Users\andhi\AppData\Local\Temp\opencode"
if (-not (Test-Path $tmpDir)) { New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null }
$scriptPath = Join-Path $tmpDir "term_$token.sh"
$markerPath = Join-Path $tmpDir "term_$token.done"
$stopPath = Join-Path $tmpDir "term_$token.stop"

$uScript = To-UnixPath $scriptPath
$uMarker = To-UnixPath $markerPath
$uStop = To-UnixPath $stopPath
$uLog = To-UnixPath $LogFile
$uWd = To-UnixPath $WorkingDirectory

$tailBlock = if ($TailLines -gt 0) { "tail -n $TailLines `"$uLog`"" } else { "cat `"$uLog`"" }
$shortenLine = if ($ShortenPrefix) {
  "line=`$(printf '%s' `"`$line`" | sed 's|$ShortenPrefix||')"
} else {
  ":"
}

$bash = @"
#!/usr/bin/env bash
printf '\033[2J\033[H'
printf '\033[1;36m  $($Title -replace "'", "")\033[0m\n'
printf '\033[1;33m  PS> $($CommandLine -replace "'", "")\033[0m\n'
printf '\033[90m  %s\033[0m\n' '--------------------------------------------------------------------------------------------------------'
cd $uWd
CMD=$($(Quote-Bash $CommandLine))
eval "`$CMD" > "$uLog" 2>&1
code=`$?
if [ -f "$uLog" ]; then
  while IFS= read -r line || [ -n "`$line" ]; do
    $shortenLine
    case "`$line" in
      \[PASS\]*) printf '\033[32m%s\033[0m\n' "`$line" ;;
      \[FAIL\]*) printf '\033[31m%s\033[0m\n' "`$line" ;;
      *"All tests passed"*|*"RESULT:"*) printf '\033[1;32m%s\033[0m\n' "`$line" ;;
      *) printf '\033[37m%s\033[0m\n' "`$line" ;;
    esac
  done < <($tailBlock)
fi
printf '\033[90m  %s\033[0m\n' '--------------------------------------------------------------------------------------------------------'
if [ `$code -eq 0 ]; then
  printf '\033[1;32m  Exit code: %s\033[0m\n' "`$code"
else
  printf '\033[1;31m  Exit code: %s\033[0m\n' "`$code"
fi
echo "`$code" > "$uMarker"
for i in `$(seq 1 6000); do
  [ -f "$uStop" ] && break
  sleep 0.2
done
"@
[System.IO.File]::WriteAllText($scriptPath, ($bash -replace "`r`n", "`n"), (New-Object System.Text.UTF8Encoding($false)))

$mintty = "C:\Program Files\Git\usr\bin\mintty.exe"
$bashExe = "C:\Program Files\Git\bin\bash.exe"
$beforePids = @(Get-Process -Name mintty -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })

$argList = @(
  '-t', "`"$Title`"",
  '-s', '150,46',
  '-o', 'Font=Consolas',
  '-o', "FontHeight=$FontHeight",
  "`"$bashExe`"",
  '-lc', "`"source '$uScript'`""
)
Start-Process -FilePath $mintty -ArgumentList $argList | Out-Null

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while (-not (Test-Path $markerPath) -and (Get-Date) -lt $deadline) {
  Start-Sleep -Milliseconds 500
}
if (-not (Test-Path $markerPath)) {
  Set-Content -LiteralPath $stopPath -Value "stop" -Encoding ASCII
  throw "Terminal command did not finish within $TimeoutSeconds seconds: $CommandLine"
}

Start-Sleep -Milliseconds 600
$target = $null
for ($i = 0; $i -lt 30 -and -not $target; $i++) {
  $candidates = @(Get-Process -Name mintty -ErrorAction SilentlyContinue | Where-Object { $beforePids -notcontains $_.Id -and $_.MainWindowHandle -ne [IntPtr]::Zero })
  if ($candidates.Count -gt 0) { $target = $candidates[0] }
  else { Start-Sleep -Milliseconds 300 }
}
if (-not $target) {
  Set-Content -LiteralPath $stopPath -Value "stop" -Encoding ASCII
  throw "Could not find the Mintty terminal window."
}

$hwnd = $target.MainWindowHandle
[void][NativeShot]::ShowWindow($hwnd, 9)
[void][NativeShot]::SetWindowPos($hwnd, [IntPtr](-1), 6, 6, 1440, 766, 0x0040)
[void][NativeShot]::BringWindowToTop($hwnd)
[void][NativeShot]::MoveWindow($hwnd, 6, 6, 1440, 766, $true)
[void][NativeShot]::SetForegroundWindow($hwnd)
Start-Sleep -Milliseconds 1000

$rect = New-Object NativeShot+RECT
[void][NativeShot]::GetWindowRect($hwnd, [ref]$rect)
$width = [Math]::Max(200, $rect.Right - $rect.Left)
$height = [Math]::Max(200, $rect.Bottom - $rect.Top)
$bmp = New-Object System.Drawing.Bitmap($width, $height)
$gfx = [System.Drawing.Graphics]::FromImage($bmp)
$gfx.CopyFromScreen($rect.Left, $rect.Top, 0, 0, (New-Object System.Drawing.Size($width, $height)))
$bmp.Save($OutputImage, [System.Drawing.Imaging.ImageFormat]::Png)
$gfx.Dispose()
$bmp.Dispose()

Set-Content -LiteralPath $stopPath -Value "stop" -Encoding ASCII
Start-Sleep -Milliseconds 800
try { Stop-Process -Id $target.Id -Force -ErrorAction SilentlyContinue } catch {}
Remove-Item -LiteralPath $scriptPath -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $markerPath -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue

Write-Output "Captured $OutputImage ($width x $height)"
