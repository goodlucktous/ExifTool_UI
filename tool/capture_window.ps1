# Saves a picture of one program's window, and of nothing else: not the
# taskbar, not other windows. For checking how the app looks on a machine
# without sitting in front of it.
#
#   powershell -ExecutionPolicy Bypass -File tool\capture_window.ps1 ^
#       -Process exiftool_ui -Out build\screenshots\real_window.png
#
# -Process is the name of the process as the Task Manager shows it, without
# ".exe". The picture is taken once the window exists and has had a moment
# to draw its first frame.
#
# The window is put in front and read off the screen, because a Flutter
# window draws with Direct3D and comes out blank when it is asked to print
# itself. That puts the window on the desktop for a moment. -Print takes the
# picture the other way, without touching the desktop, and is enough for
# windows of the usual kind.
param(
  [Parameter(Mandatory = $true)][string]$Process,
  [Parameter(Mandatory = $true)][string]$Out,
  [int]$WaitSeconds = 15,
  [switch]$Print
)

Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class WindowShot {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int command);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern void keybd_event(byte key, IntPtr scan, uint flags, UIntPtr extra);
}
"@

# Real pixels, not scaled ones, whatever the display is set to.
[void][WindowShot]::SetProcessDPIAware()

$deadline = (Get-Date).AddSeconds($WaitSeconds)
$window = $null
while ($null -eq $window -and (Get-Date) -lt $deadline) {
  $window = Get-Process -Name $Process -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($null -eq $window) { Start-Sleep -Milliseconds 300 }
}
if ($null -eq $window) {
  Write-Error "No window of a process called '$Process' was found."
  exit 1
}
Start-Sleep -Seconds 2

$handle = $window.MainWindowHandle
if (-not $Print) {
  if ([WindowShot]::IsIconic($handle)) { [void][WindowShot]::ShowWindow($handle, 9) }  # SW_RESTORE
  # Windows lets a process bring a window to the front only right after it
  # had input of its own; a tap on Alt is such input.
  [WindowShot]::keybd_event(0x12, [IntPtr]::Zero, 0, [UIntPtr]::Zero)
  [WindowShot]::keybd_event(0x12, [IntPtr]::Zero, 2, [UIntPtr]::Zero)
  [void][WindowShot]::SetForegroundWindow($handle)
  Start-Sleep -Milliseconds 1200
}

$rect = New-Object WindowShot+RECT
[void][WindowShot]::GetWindowRect($handle, [ref]$rect)
$width = $rect.Right - $rect.Left
$height = $rect.Bottom - $rect.Top
$bitmap = New-Object System.Drawing.Bitmap $width, $height
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
if ($Print) {
  $hdc = $graphics.GetHdc()
  # 2 is PW_RENDERFULLCONTENT: the whole window, also where another one covers it.
  [void][WindowShot]::PrintWindow($handle, $hdc, 2)
  $graphics.ReleaseHdc($hdc)
} else {
  # Only the rectangle of the window: nothing else of the screen is read.
  $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bitmap.Size)
}

$folder = Split-Path -Parent $Out
if ($folder) { New-Item -ItemType Directory -Force -Path $folder | Out-Null }
$bitmap.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Output "$width x $height -> $Out (title: $($window.MainWindowTitle))"
