# Launcher untuk Thrifty Fast Labeling Studio
$ErrorActionPreference = "Stop"
$workspaceRoot = Split-Path -Parent $PSScriptRoot
Set-Location $workspaceRoot

$pythonCmd = "python"
if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    $fallback = "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe"
    if (Test-Path $fallback) {
        $pythonCmd = $fallback
    } else {
        Write-Error "Python executable not found."
        exit 1
    }
}

Write-Host "Menjalankan Thrifty Fast Labeling Studio di http://127.0.0.1:8501 ..." -ForegroundColor Cyan
& $pythonCmd ml/training/label_tool.py
