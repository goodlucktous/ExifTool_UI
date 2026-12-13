@echo off
rem Builds the app and wraps dist\exiftool_ui into a Windows installer.
rem Needs Inno Setup 6; ISCC is looked up in the usual places, or set ISCC.
setlocal
set "ROOT=%~dp0.."
if not defined FLUTTER set "FLUTTER=flutter.bat"

if not defined ISCC set "ISCC=%LOCALAPPDATA%\Programs\InnoSetup6\ISCC.exe"
if not exist "%ISCC%" set "ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
if not exist "%ISCC%" set "ISCC=%ProgramFiles%\Inno Setup 6\ISCC.exe"
if not exist "%ISCC%" (
  echo Inno Setup 6 not found. Install it from https://jrsoftware.org/isdl.php
  echo or set ISCC to the full path of ISCC.exe.
  exit /b 1
)

rem The icon is embedded through Runner.rc; make sure it is compiled again
rem after app_icon.ico changed.
powershell -NoProfile -Command "if (Test-Path '%ROOT%\windows\runner\Runner.rc') { (Get-Item '%ROOT%\windows\runner\Runner.rc').LastWriteTime = Get-Date }"

call "%~dp0build_windows.bat"
if errorlevel 1 exit /b 1

"%ISCC%" "%~dp0installer\installer.iss"
if errorlevel 1 exit /b 1

echo.
echo Installer written to dist\installer.
