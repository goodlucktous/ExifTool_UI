# Turns logo.png into the multi-size Windows icon the runner embeds.
#
# The logo is square and drawn with slightly rounded corners, so the icon
# reads well on the taskbar, in the title bar and in Explorer. Sizes follow
# what Windows asks for; 16 to 64 are stored as 32-bit bitmaps, 128 and 256
# as PNG, like Explorer's own icons.
param(
  [string]$Source = (Join-Path $PSScriptRoot '..\logo.png'),
  [string]$Target = (Join-Path $PSScriptRoot '..\windows\runner\resources\app_icon.ico')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$sizes = 16, 24, 32, 48, 64, 128, 256
$logo = [System.Drawing.Image]::FromFile((Resolve-Path -LiteralPath $Source).Path)
$blobs = @()

foreach ($size in $sizes) {
  $bitmap = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  try {
    $graphics.Clear([System.Drawing.Color]::Transparent)
    $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

    $radius = [Math]::Max(2, [int]($size * 0.18))
    $diameter = $radius * 2
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc(0, 0, $diameter, $diameter, 180, 90)
    $path.AddArc($size - $diameter, 0, $diameter, $diameter, 270, 90)
    $path.AddArc($size - $diameter, $size - $diameter, $diameter, $diameter, 0, 90)
    $path.AddArc(0, $size - $diameter, $diameter, $diameter, 90, 90)
    $path.CloseFigure()
    $graphics.SetClip($path)

    $graphics.DrawImage($logo, 0, 0, $size, $size)
  } finally {
    $graphics.Dispose()
  }

  # PNG compression is only defined for 256×256 inside an icon; everything
  # else is stored as a 32-bit bitmap, which every Windows version reads.
  if ($size -ge 256) {
    $stream = New-Object System.IO.MemoryStream
    $bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
    $blobs += ,$stream.ToArray()
    $stream.Dispose()
    $bitmap.Dispose()
    continue
  }

  # A 32-bit bitmap entry: BITMAPINFOHEADER, top-down pixels stored the
  # bottom-up way DIBs want them, then the (unused, all-zero) AND mask.
  $rect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
  $data = $bitmap.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  try {
    $stride = [Math]::Abs($data.Stride)
    $row = New-Object byte[] ($size * 4)
    $pixels = New-Object System.IO.MemoryStream
    try {
      for ($y = $size - 1; $y -ge 0; $y--) {
        $rowOffset = if ($data.Stride -ge 0) { $y * $stride } else { ($size - 1 - $y) * $stride }
        [System.Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($data.Scan0, $rowOffset), $row, 0, $size * 4)
        $pixels.Write($row, 0, $row.Length)
      }
      $maskRow = [int]([Math]::Ceiling($size / 32.0)) * 4
      $mask = New-Object byte[] ($maskRow * $size)
      $pixels.Write($mask, 0, $mask.Length)

      $blob = New-Object System.IO.MemoryStream
      $writer = New-Object System.IO.BinaryWriter($blob)
      try {
        $writer.Write([int]40)                         # BITMAPINFOHEADER size
        $writer.Write([int]$size)                      # width
        $writer.Write([int]($size * 2))                # height, doubled for XOR+AND
        $writer.Write([int16]1)                        # planes
        $writer.Write([int16]32)                       # bits per pixel
        $writer.Write([int]0)                          # no compression
        $writer.Write([int]$pixels.Length)             # image size
        $writer.Write([int]0)                          # x pixels per metre
        $writer.Write([int]0)                          # y pixels per metre
        $writer.Write([int]0)                          # colours used
        $writer.Write([int]0)                          # important colours
        $writer.Write($pixels.ToArray())
        $blobs += ,$blob.ToArray()
      } finally {
        $writer.Dispose()
        $blob.Dispose()
      }
    } finally {
      $pixels.Dispose()
    }
  } finally {
    $bitmap.UnlockBits($data)
    $bitmap.Dispose()
  }
}

$icon = New-Object System.IO.MemoryStream
$writer = New-Object System.IO.BinaryWriter($icon)
try {
  $writer.Write([int16]0)                 # reserved
  $writer.Write([int16]1)                 # type: icon
  $writer.Write([int16]$sizes.Count)
  $offset = 6 + 16 * $sizes.Count
  for ($i = 0; $i -lt $sizes.Count; $i++) {
    $size = $sizes[$i]
    $writer.Write([byte]$(if ($size -ge 256) { 0 } else { $size }))
    $writer.Write([byte]$(if ($size -ge 256) { 0 } else { $size }))
    $writer.Write([byte]0)                # palette colours
    $writer.Write([byte]0)                # reserved
    $writer.Write([int16]1)               # planes
    $writer.Write([int16]32)              # bits per pixel
    $writer.Write([int]$blobs[$i].Length)
    $writer.Write([int]$offset)
    $offset += $blobs[$i].Length
  }
  foreach ($blob in $blobs) {
    $writer.Write($blob)
  }
  $targetPath = if ([System.IO.Path]::IsPathRooted($Target)) { $Target } else { Join-Path (Get-Location) $Target }
  [System.IO.File]::WriteAllBytes($targetPath, $icon.ToArray())
} finally {
  $writer.Dispose()
  $icon.Dispose()
  $logo.Dispose()
}

Write-Host "Wrote $Target with sizes: $($sizes -join ', ')"
