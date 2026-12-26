param(
    [Parameter(Mandatory)][string] $Source,
    [Parameter(Mandatory)][string] $Output,
    [Parameter(Mandatory)][int] $Cell,
    [Parameter(Mandatory)][int] $Side,
    [Parameter(Mandatory)][int] $Padding
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
[string[]] $icons = @(Get-ChildItem -LiteralPath $Source -File -Filter '*.png' | Select-Object -ExpandProperty Name)
[Array]::Sort($icons, [StringComparer]::Ordinal)
$bitmap = [Drawing.Bitmap]::new($Side, $Side, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$attributes = [Drawing.Imaging.ImageAttributes]::new()
try {
    $graphics.Clear([Drawing.Color]::Transparent)
    $graphics.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy
    $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $mask = [Drawing.Imaging.ColorMatrix]::new()
    $mask.Matrix00 = $mask.Matrix11 = $mask.Matrix22 = 0
    $mask.Matrix40 = $mask.Matrix41 = $mask.Matrix42 = 1
    $attributes.SetColorMatrix($mask)
    $columns = [int]($Side / $Cell)
    for ($index = 0; $index -lt $icons.Count; $index++) {
        $icon = [Drawing.Bitmap]::new((Join-Path $Source $icons[$index]))
        try {
            $left = $icon.Width
            $top = $icon.Height
            $right = $bottom = -1
            for ($y = 0; $y -lt $icon.Height; $y++) {
                for ($x = 0; $x -lt $icon.Width; $x++) {
                    if ($icon.GetPixel($x, $y).A -eq 0) { continue }
                    $left = [Math]::Min($left, $x)
                    $right = [Math]::Max($right, $x)
                    $top = [Math]::Min($top, $y)
                    $bottom = [Math]::Max($bottom, $y)
                }
            }
            if ($right -lt $left) { throw "Empty icon $($icons[$index])" }
            $width = $right - $left + 1
            $height = $bottom - $top + 1
            $scale = ($Cell - 2 * $Padding) / [Math]::Max($width, $height)
            $drawWidth = [Math]::Max(1, [int]($width * $scale))
            $drawHeight = [Math]::Max(1, [int]($height * $scale))
            $offsetX = ($index % $columns) * $Cell + [int](($Cell - $drawWidth) / 2)
            $offsetY = [int][Math]::Floor($index / $columns) * $Cell + [int](($Cell - $drawHeight) / 2)
            $target = [Drawing.Rectangle]::new($offsetX, $offsetY, $drawWidth, $drawHeight)
            $graphics.DrawImage($icon, $target, $left, $top, $width, $height, [Drawing.GraphicsUnit]::Pixel, $attributes)
        } finally {
            $icon.Dispose()
        }
    }
    $bitmap.Save($Output, [Drawing.Imaging.ImageFormat]::Png)
} finally {
    $attributes.Dispose()
    $graphics.Dispose()
    $bitmap.Dispose()
}
