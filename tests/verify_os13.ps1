# =============================================================================
# ZeroOS 13.0 Automated Verification Suite
# Tests:
#   1. ZS-32 v9.0 IEEE-754 Single-Precision Hardware FPU Bare-Metal Verification
#   2. Pure User-Space Hardware FPU 3D Raytracer (zray.app: 3 Reflective Spheres
#      + Checkerboard Floor + Hard Raytraced Shadows + Phong Highlights)
#   3. Interactive IEEE-754 Mandelbrot Fractal Explorer + Click-to-Zoom 2x
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os13"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Convert-BmpToPng($bmpPath, $pngPath) {
    $bmp = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Remove-Item $bmpPath -Force
}

Write-Host "=== [Test 1/3] ZS-32 v9.0 IEEE-754 Hardware FPU Self-Test ===" -ForegroundColor Cyan
$fpuOut = & $VM --headless "$Build\test_fpu.rom"
if ($LASTEXITCODE -ne 0 -or $fpuOut.Trim() -notmatch "IEEE-754 HARDWARE FPU.*PASS!") {
    throw "FAIL: test_fpu.rom failed (rc=$LASTEXITCODE): $fpuOut"
}
Write-Host "  [PASS] Hardware FADD/FSUB/FMUL/FDIV/FSQRT/ITOF/FTOI/FLT/FNEG verified bit-accurately!" -ForegroundColor Green

Write-Host "=== [Test 2/3] Pure User-Space Hardware FPU 3D Raytracer (zray.app) ===" -ForegroundColor Cyan
$BmpRay = "$Shots\01_fpu_ray3d.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click [OS13] (24,6) -> FPU RAY3D (90,154), let full raytraced frame(s) render!
& $VM --headless $Rom --disk $Disk --max-frames 130 `
    --mouse "10-12:24:6:1,22-24:90:154:1" `
    --dump-fb $BmpRay 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

$bmp = [System.Drawing.Bitmap]::FromFile($BmpRay)
$uniqCols = New-Object System.Collections.Generic.HashSet[int]
$cyanSpec = 0
$goldSpec = 0
$greenSpec = 0
for ($x = 308; $x -le 600; $x += 2) {
    for ($y = 45; $y -le 198; $y += 2) {
        $px = $bmp.GetPixel($x, $y)
        $rgb = ($px.R -shl 16) -bor ($px.G -shl 8) -bor $px.B
        $null = $uniqCols.Add($rgb)
        if ($px.B -ge 160 -and $px.G -ge 140) { $cyanSpec++ }
        if ($px.R -ge 160 -and $px.G -ge 80 -and $px.B -le 100) { $goldSpec++ }
        if ($px.G -ge 140 -and $px.R -le 100 -and $px.B -le 120) { $greenSpec++ }
    }
}
$bmp.Save("$Shots\01_fpu_ray3d.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Remove-Item $BmpRay -Force

if ($uniqCols.Count -lt 80 -or $cyanSpec -lt 20 -or $greenSpec -lt 10) {
    throw "FAIL: 3D Raytracer image lacks expected Phong/reflection color richness! cols=$($uniqCols.Count) cyan=$cyanSpec gold=$goldSpec green=$greenSpec"
}
Write-Host "  [PASS] 3D Raytracer rendered cleanly ($($uniqCols.Count) unique Phong RGB shades, cyan=$cyanSpec, gold=$goldSpec, green=$greenSpec)!" -ForegroundColor Green

Write-Host "=== [Test 3/3] Interactive IEEE-754 Mandelbrot Fractal + 2x Click-to-Zoom ===" -ForegroundColor Cyan
$BmpMb1 = "$Shots\02_fpu_mandelbrot.bmp"
$BmpMb2 = "$Shots\03_fpu_mandelbrot_zoom.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Open FPU RAY3D (306,20,296,172) -> Click [FRACT] at (306+1+70, 20+11+6) = (377, 37)
& $VM --headless $Rom --disk $Disk --max-frames 240 `
    --mouse "10-12:24:6:1,22-24:90:154:1,38-40:377:37:1" `
    --dump-fb $BmpMb1 2>&1 | Out-Null
$rc3a = $LASTEXITCODE

# Click [FRACT], wait for render, then click Mandelbrot boundary at (410, 110) to zoom 2x!
& $VM --headless $Rom --disk $Disk --max-frames 360 `
    --mouse "10-12:24:6:1,22-24:90:154:1,38-40:377:37:1,200-202:410:110:1" `
    --dump-fb $BmpMb2 2>&1 | Out-Null
$rc3b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3a -ne 0 -or $rc3b -ne 0) { throw "Test 3 VM failed: rc3a=$rc3a rc3b=$rc3b" }

# Verify Mandelbrot has dark interior cardioid + multi-color escape bands, AND zoom changed the viewport!
$b1 = [System.Drawing.Bitmap]::FromFile($BmpMb1)
$b2 = [System.Drawing.Bitmap]::FromFile($BmpMb2)
$insideCnt = 0
$bandCols = New-Object System.Collections.Generic.HashSet[int]
$diffPx = 0
for ($x = 308; $x -le 600; $x += 2) {
    for ($y = 45; $y -le 198; $y += 2) {
        $p1 = $b1.GetPixel($x, $y)
        $p2 = $b2.GetPixel($x, $y)
        if ($p1.R -le 10 -and $p1.G -le 10 -and $p1.B -le 20) { $insideCnt++ }
        else { $null = $bandCols.Add(($p1.R -shl 16) -bor ($p1.G -shl 8) -bor $p1.B) }
        if ($p1.ToArgb() -ne $p2.ToArgb()) { $diffPx++ }
    }
}
$b1.Save("$Shots\02_fpu_mandelbrot.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Save("$Shots\03_fpu_mandelbrot_zoom.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
$b2.Dispose()
Remove-Item $BmpMb1, $BmpMb2 -Force

if ($insideCnt -lt 200 -or $bandCols.Count -lt 6 -or $diffPx -lt 400) {
    throw "FAIL: Mandelbrot verification failed! inside=$insideCnt bands=$($bandCols.Count) zoomDiff=$diffPx"
}
Write-Host "  [PASS] Mandelbrot Fractal & 2x Click-to-Zoom verified (cardioid=$insideCnt px, bands=$($bandCols.Count), zoomDiff=$diffPx px)!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 13.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
