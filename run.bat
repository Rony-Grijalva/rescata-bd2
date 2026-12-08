@echo off
cd /d "%~dp0"
where python >nul 2>nul || (echo No se encontro Python. Instala Python 3 desde python.org y vuelve a intentar. & pause & exit /b 1)
echo RESCATA se abre en http://localhost:8000  (Ctrl+C para cerrar)
start "" http://localhost:8000
python backend\server.py
pause
