@echo off
REM Everything the server needs -- config.bat, server.py -- sits next to
REM this file in server\. The venv is the one exception: it lives at the
REM repo root ("%~dp0..\venv"), shared with the client role so a box that
REM runs both doesn't need two copies of it.
cd /d "%~dp0"
REM The driver caches compiled GPU kernels, but its default 256 MB limit is
REM smaller than Parakeet's ~640 MB, so every start recompiled them (~40 s).
REM With room for them a start takes ~4 s (#49).
set CUDA_CACHE_MAXSIZE=4294967296
if exist "%~dp0config.bat" call "%~dp0config.bat"
"%~dp0..\venv\Scripts\python.exe" "%~dp0server.py"
pause
