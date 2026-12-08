# Builds windows/runner/resources/app_icon.ico from assets/images/favicon.png.
#   powershell -ExecutionPolicy Bypass -File tool/installer/make_icon.ps1
Add-Type -AssemblyName System.Drawing
$root = Resolve-Path "$PSScriptRoot\..\.."
$source = [System.Drawing.Image]::FromFile("$root\assets\images\favicon.png")
Write-Host "source $($source.Width)x$($source.Height)"
$sizes = 16, 24, 32, 48, 64, 128, 256
$images = @()
foreach ($size in $sizes) {
  $bitmap = New-Object System.Drawing.Bitmap $size, $size
  $g = [System.Drawing.Graphics]::FromImage($bitmap)
  $g.InterpolationMode = 'HighQualityBicubic'
  $g.SmoothingMode = 'HighQuality'
  $g.PixelOffsetMode = 'HighQuality'
  # Keeps the mark's shape inside the square.
  $scale = [Math]::Min($size / $source.Width, $size / $source.Height)
  $w = $source.Width * $scale; $h = $source.Height * $scale
  $g.DrawImage($source, [single](($size - $w) / 2), [single](($size - $h) / 2), [single]$w, [single]$h)
  $stream = New-Object System.IO.MemoryStream
  $bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
  $images += , $stream.ToArray()
  $g.Dispose(); $bitmap.Dispose()
}
$out = New-Object System.IO.MemoryStream
$writer = New-Object System.IO.BinaryWriter $out
$writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
  $dim = if ($sizes[$i] -eq 256) { 0 } else { $sizes[$i] }
  $writer.Write([byte]$dim); $writer.Write([byte]$dim); $writer.Write([byte]0); $writer.Write([byte]0)
  $writer.Write([uint16]1); $writer.Write([uint16]32)
  $writer.Write([uint32]$images[$i].Length); $writer.Write([uint32]$offset)
  $offset += $images[$i].Length
}
foreach ($image in $images) { $writer.Write($image) }
[System.IO.File]::WriteAllBytes("$root\windows\runner\resources\app_icon.ico", $out.ToArray())
$source.Dispose()
Write-Host "app_icon.ico written"
