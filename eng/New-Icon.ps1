# Regenerate the app artwork with PowerShell 7 on Windows. No external fonts or image tools.
using namespace System.Drawing
using namespace System.Drawing.Drawing2D
using namespace System.Drawing.Imaging
using namespace System.IO

$ErrorActionPreference = 'Stop'
$assets = Join-Path $PSScriptRoot '../src/PinyinPatch/Assets'
New-Item -ItemType Directory -Path $assets -Force | Out-Null

function New-KeyFace([int] $top) {
    $path = [GraphicsPath]::new()
    $path.AddArc(-73, $top, 56, 56, 180, 90)
    $path.AddArc(17, $top, 56, 56, 270, 90)
    $path.AddArc(17, ($top + 86), 56, 56, 0, 90)
    $path.AddArc(-73, ($top + 86), 56, 56, 90, 90)
    $path.CloseFigure()
    return $path
}

function Draw-Key([Graphics] $g, [int] $x, [int] $y, [int] $angle, [bool] $chinese) {
    $state = $g.Save()
    $g.TranslateTransform($x, $y)
    $g.RotateTransform($angle)
    $colors = if ($chinese) { '#459FFD', '#3243CC', '#202F9E', '#FFFFFF' }
              else { '#F2FDFF', '#80DDF9', '#399ED9', '#1246A0' }
    $face = New-KeyFace -72
    $base = New-KeyFace -62
    $shine = [Pen]::new([Color]::FromArgb(100, 255, 255, 255), 3)
    $side = [SolidBrush]::new([ColorTranslator]::FromHtml($colors[2]))
    $gradient = [LinearGradientBrush]::new([Point]::new(-45, -76), [Point]::new(49, 82),
        [ColorTranslator]::FromHtml($colors[0]), [ColorTranslator]::FromHtml($colors[1]))
    $ink = [SolidBrush]::new([ColorTranslator]::FromHtml($colors[3]))
    $g.FillPath($side, $base)
    $g.FillPath($gradient, $face)
    $g.DrawPath($shine, $face)
    if ($chinese) {
        $g.TranslateTransform(-5, -6)
        $g.ScaleTransform(0.91, 0.91)
        $g.FillRectangle($ink, -47, -31, 94, 14)
        $g.FillRectangle($ink, -47, 11, 94, 14)
        $g.FillRectangle($ink, -47, -29, 14, 56)
        $g.FillRectangle($ink, 33, -29, 14, 56)
        $g.FillRectangle($ink, -8, -48, 16, 94)
    } else {
        $g.FillPolygon($ink, [Point[]]@(
            [Point]::new(-46, 42), [Point]::new(-12, -45), [Point]::new(12, -45),
            [Point]::new(46, 42), [Point]::new(25, 42), [Point]::new(0, -23), [Point]::new(-25, 42)))
        $g.FillRectangle($ink, -25, 5, 50, 15)
    }
    foreach ($item in @($face, $base, $shine, $gradient, $side, $ink)) { $item.Dispose() }
    $g.Restore($state)
}

$canvas = [Bitmap]::new(1024, 1024)
$graphics = [Graphics]::FromImage($canvas)
$graphics.SmoothingMode = [SmoothingMode]::AntiAlias
$graphics.ScaleTransform(4, 4)
Draw-Key $graphics 86 84 -8 $true
Draw-Key $graphics 171 164 8 $false
$graphics.Dispose()

$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$header = [MemoryStream]::new()
$images = [MemoryStream]::new()
$writer = [BinaryWriter]::new($header)
$writer.Write([uint16]0)
$writer.Write([uint16]1)
$writer.Write([uint16]$sizes.Count)
foreach ($size in $sizes) {
    $bitmap = [Bitmap]::new($size, $size)
    $graphics = [Graphics]::FromImage($bitmap)
    $graphics.InterpolationMode = [InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode = [PixelOffsetMode]::HighQuality
    $graphics.DrawImage($canvas, 0, 0, $size, $size)
    $graphics.Dispose()
    $image = [MemoryStream]::new()
    $bitmap.Save($image, [ImageFormat]::Png)
    if ($size -eq 256) { [File]::WriteAllBytes((Join-Path $assets 'Logo.png'), $image.ToArray()) }
    $writer.Write([byte]($size % 256))
    $writer.Write([byte]($size % 256))
    $writer.Write([uint16]0)
    $writer.Write([uint16]1)
    $writer.Write([uint16]32)
    $writer.Write([uint32]$image.Length)
    $writer.Write([uint32](6 + 16 * $sizes.Count + $images.Length))
    $image.WriteTo($images)
    $image.Dispose()
    $bitmap.Dispose()
}
$images.WriteTo($header)
[File]::WriteAllBytes((Join-Path $assets 'PinyinPatch.ico'), $header.ToArray())
$writer.Dispose()
$images.Dispose()
$canvas.Dispose()
