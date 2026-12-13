@echo off
cd /d "%~dp0\.."
set PYTHON_CMD=python
where python >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    if exist "%LOCALAPPDATA%\Programs\Python\Python313\python.exe" (
        set PYTHON_CMD="%LOCALAPPDATA%\Programs\Python\Python313\python.exe"
    ) else (
        echo [ERROR] Python not found.
        pause
        exit /b 1
    )
)
echo Menjalankan Thrifty Fast Labeling Studio di http://127.0.0.1:8501 ...
%PYTHON_CMD% ml/training/label_tool.py
pause
