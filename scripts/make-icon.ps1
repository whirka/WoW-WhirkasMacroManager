<#
.SYNOPSIS
  Draws the project logo: a parchment page of macro lines ("/cast ..."), with
  a badge of two arrows (sending and receiving) at the lower right.

.EXAMPLE
  .\scripts\make-icon.ps1             # media\icon-400.png
  .\scripts\make-icon.ps1 -Size 1024  # media\icon-1024.png
#>
param([int]$Size = 400)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "media\icon-$Size.png"
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null

$s = $Size / 400.0 # everything below is laid out on a 400 px canvas
function P([double]$v) { [float]($v * $s) }
function Color([int]$a, [int]$r, [int]$g, [int]$b) { [Drawing.Color]::FromArgb($a, $r, $g, $b) }
function Pt([double]$x, [double]$y) { New-Object Drawing.PointF (P $x), (P $y) }
function RoundPen($color, [double]$width) {
    $pen = New-Object Drawing.Pen $color, (P $width)
    $pen.StartCap = [Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [Drawing.Drawing2D.LineJoin]::Round
    $pen
}

$bmp = New-Object Drawing.Bitmap $Size, $Size
$g = [Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.Clear([Drawing.Color]::Transparent)

# Background: a dark disc, lighter in the middle
$disc = New-Object Drawing.Drawing2D.GraphicsPath
$disc.AddEllipse((P 8), (P 8), (P 384), (P 384))
$bg = New-Object Drawing.Drawing2D.PathGradientBrush $disc
$bg.CenterColor = Color 255 46 40 54
$bg.SurroundColors = @(Color 255 14 12 18)
$g.FillPath($bg, $disc)

# Metal rim: dark edge, bronze band, light bevel
$g.DrawEllipse((New-Object Drawing.Pen (Color 255 8 6 4), (P 10)), (P 13), (P 13), (P 374), (P 374))
$g.DrawEllipse((New-Object Drawing.Pen (Color 255 150 122 74), (P 8)), (P 18), (P 18), (P 364), (P 364))
$g.DrawEllipse((New-Object Drawing.Pen (Color 200 222 196 140), (P 2)), (P 23), (P 23), (P 354), (P 354))

# Warm glow behind the page
$glowPath = New-Object Drawing.Drawing2D.GraphicsPath
$glowPath.AddEllipse((P 60), (P 60), (P 260), (P 260))
$glow = New-Object Drawing.Drawing2D.PathGradientBrush $glowPath
$glow.CenterColor = Color 110 255 200 110
$glow.SurroundColors = @(Color 0 255 170 60)
$g.FillPath($glow, $glowPath)

# The page: parchment, tilted a little, with a folded corner
$state = $g.Save()
$g.TranslateTransform((P 180), (P 190))
$g.RotateTransform(-8)
$page = New-Object Drawing.Drawing2D.GraphicsPath
$page.AddPolygon(@((Pt -95 -125), (Pt 65 -125), (Pt 95 -95), (Pt 95 125), (Pt -95 125)))
$pageRect = New-Object Drawing.RectangleF (P -95), (P -125), (P 190), (P 250)
$g.FillPath((New-Object Drawing.Drawing2D.LinearGradientBrush $pageRect, (Color 255 246 230 190), (Color 255 214 184 128), 60), $page)
$g.DrawPath((New-Object Drawing.Pen (Color 255 92 64 30), (P 5)), $page)
$fold = New-Object Drawing.Drawing2D.GraphicsPath
$fold.AddPolygon(@((Pt 65 -125), (Pt 65 -95), (Pt 95 -95)))
$g.FillPath((New-Object Drawing.SolidBrush (Color 255 190 158 104)), $fold)
$g.DrawPath((New-Object Drawing.Pen (Color 255 92 64 30), (P 3)), $fold)

# Macro lines: a "/" in gold, then ink of different lengths
$slash = RoundPen (Color 255 196 128 20) 7
$ink = RoundPen (Color 255 70 50 30) 8
$lines = @(110, 80, 125, 60, 100)
for ($i = 0; $i -lt $lines.Count; $i++) {
    $y = -85 + $i * 42
    $g.DrawLine($slash, (P -72), (P ($y + 10)), (P -62), (P ($y - 10)))
    $g.DrawLine($ink, (P -46), (P $y), (P (-46 + $lines[$i])), (P $y))
}
$g.Restore($state)

# The badge, lower right: two arrows going round (send and receive)
$g.FillEllipse((New-Object Drawing.SolidBrush (Color 255 12 30 50)), (P 232), (P 232), (P 124), (P 124))
$badgeRect = New-Object Drawing.RectangleF (P 238), (P 238), (P 112), (P 112)
$g.FillEllipse((New-Object Drawing.Drawing2D.LinearGradientBrush $badgeRect, (Color 255 90 170 240), (Color 255 30 80 150), 90), $badgeRect)
$g.DrawEllipse((New-Object Drawing.Pen (Color 255 222 196 140), (P 4)), $badgeRect)

$arrow = RoundPen (Color 255 250 250 240) 10
$g.DrawArc($arrow, (P 262), (P 262), (P 64), (P 64), 200, 130)
$g.DrawArc($arrow, (P 262), (P 262), (P 64), (P 64), 20, 130)
# Arrow heads at the end of each arc
$head = New-Object Drawing.SolidBrush (Color 255 250 250 240)
$g.FillPolygon($head, @((Pt 328 268), (Pt 336 296), (Pt 308 288)))
$g.FillPolygon($head, @((Pt 260 344), (Pt 252 316), (Pt 280 324)))

$g.Dispose()
$bmp.Save($out, [Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "Saved $out"
