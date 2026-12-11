@echo off
REM Same as start.bat but silent, writing to server\kubundictate.log
REM instead of a console -- this is what the boot-time scheduled task
REM runs. The venv lives at the repo root ("%~dp0..\venv"), shared with
REM the client role; everything else sits next to this file.
cd /d "%~dp0"
REM The driver caches compiled GPU kernels, but its default 256 MB limit is
REM smaller than Parakeet's ~640 MB, so every start recompiled them (~40 s).
REM With room for them a start takes ~4 s (#49).
set CUDA_CACHE_MAXSIZE=4294967296
if exist "%~dp0config.bat" call "%~dp0config.bat"
"%~dp0..\venv\Scripts\python.exe" "%~dp0server.py" > "%~dp0kubundictate.log" 2>&1
