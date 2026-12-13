@echo off
rem Builds the app for Windows and puts it into dist\exiftool_ui, together
rem with the ExifTool copy that lies in this project. That folder is the
rem whole program: copy it anywhere and run exiftool_ui.exe in it.
rem
rem   tool\build_windows.bat
rem
rem flutter has to be on the PATH, or name it first:
rem   set FLUTTER=D:\develop\flutter\bin\flutter.bat
setlocal
cd /d "%~dp0.."

if not defined FLUTTER set "FLUTTER=flutter"
rem "call", because flutter.bat is a batch file itself and would otherwise
rem take over instead of coming back here.
call "%FLUTTER%" --version >nul 2>nul
if errorlevel 1 (
  echo flutter was not found. Put it on the PATH, or set FLUTTER to flutter.bat:
  echo     set FLUTTER=D:\develop\flutter\bin\flutter.bat
  exit /b 1
)

call "%FLUTTER%" build windows --release
if errorlevel 1 exit /b 1

set "OUT=dist\exiftool_ui"
if exist "%OUT%" rmdir /s /q "%OUT%"
mkdir "%OUT%"
if errorlevel 1 exit /b 1

rem The program with everything it needs to run: Flutter, the plugins, the app.
xcopy /e /i /q /y "build\windows\x64\runner\Release" "%OUT%" >nul
if errorlevel 1 exit /b 1

rem ExifTool next to the program, where the app looks for it first.
if not exist "exiftool\exiftool.exe" (
  echo Note: exiftool\exiftool.exe is not in this project, so no ExifTool was
  echo added. The app then looks for exiftool.exe on the PATH.
) else (
  mkdir "%OUT%\exiftool"
  copy /y "exiftool\exiftool.exe" "%OUT%\exiftool\" >nul
  xcopy /e /i /q /y "exiftool\exiftool_files" "%OUT%\exiftool\exiftool_files" >nul
)

echo.
echo Done. The program is in %OUT%: run exiftool_ui.exe there.
