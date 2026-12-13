@echo off
rem Runs the app from the sources on Windows, with the debugger's output.
rem Anything given here is passed on to "flutter run".
rem
rem   tool\run_windows.bat
rem   tool\run_windows.bat --release
rem
rem flutter has to be on the PATH, or name it first:
rem   set FLUTTER=D:\develop\flutter\bin\flutter.bat
setlocal
cd /d "%~dp0.."
if not defined FLUTTER set "FLUTTER=flutter"
call "%FLUTTER%" pub get
if errorlevel 1 exit /b 1
call "%FLUTTER%" run -d windows %*
