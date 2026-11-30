@echo off
setlocal
cd /d "%~dp0..\.."
if not exist ".venv\Scripts\python.exe" (
    echo Crea el entorno .venv e instala requirements-test.txt desde la raiz.
    exit /b 1
)
".venv\Scripts\python.exe" -m uvicorn services.usuarios.app.main:app --reload
