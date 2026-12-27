@echo off
setlocal
cd /d "%~dp0ComfyUI"
if errorlevel 1 exit /b 1
call "%~dp0.venv\Scripts\activate.bat"
python main.py --enable-manager --reserve-vram 1.0 --fp8_e4m3fn-unet --listen 127.0.0.1 --port 8188
if errorlevel 1 (
  echo.
  echo ComfyUI completed with an error.
  pause
  exit /b 1
)
rem Current ComfyUI uses normal VRAM by default; --normalvram is not required.
rem For older versions only, the requested command was:
rem python main.py --enable-manager --normalvram --reserve-vram 1.0 --fp8_e4m3fn-unet --listen 127.0.0.1 --port 8188
rem If OOM occurs, try the fallback below instead of the active command:
rem python main.py --enable-manager --lowvram --reserve-vram 1.0 --fp8_e4m3fn-unet --listen 127.0.0.1 --port 8188
rem If logs show manual FP8 casting on Ada, add --supports-fp8-compute to the active command.
