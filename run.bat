@echo off
setlocal

where love >nul 2>nul
if %errorlevel%==0 (
  love .
  exit /b
)

if exist "C:\Program Files\LOVE\love.exe" (
  "C:\Program Files\LOVE\love.exe" .
  exit /b
)

if exist "C:\Program Files (x86)\LOVE\love.exe" (
  "C:\Program Files (x86)\LOVE\love.exe" .
  exit /b
)

echo LÖVE was not found.
echo Install it from https://love2d.org/ then run this again.
pause
