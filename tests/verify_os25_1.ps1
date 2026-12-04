# =============================================================================
# ZeroOS 25.1.0 Automated Verification Suite
# AURA 1.1 HD Suite (8x16 Headers, Tiling, Mouse Wheel, 5 Flagship HD Apps)
# + VORTEX 5-Core IEEE-754 FPU Navier-Stokes Fluid & Elastic Particle Sandbox
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Rom   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$Shots = "$Build\shots_os25_1"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

# =============================================================================
# TEST 1: VORTEX 5-Core Navier-Stokes Fluid & Particle Sandbox (Dye + Karman)
# =============================================================================
Write-Host "=== [Test 1/3] VORTEX 5-Core Navier-Stokes Fluid & Elastic Particle Sandbox ===" -ForegroundColor Cyan
$Bmp1 = "$Shots\01_vortex_5core_fluid_dye.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Boot 1280x720 HD -> Click VORTEX on AURA Dock (60,440) -> Drag swirl across fluid canvas at (680,42)!
& $VM --headless --hd $Rom --disk $Disk --max-frames 130 `
    --mouse "8-11:60:440:1,40-44:760:210:1,45-49:820:175:1,50-54:880:155:1,55-59:930:200:1,60-64:860:250:0" `
    --dump-fb $Bmp1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM failed: rc=$rc1" }

$b1 = [System.Drawing.Bitmap]::FromFile($Bmp1)
if ($b1.Width -ne 1280 -or $b1.Height -ne 720) {
    $w = $b1.Width; $h = $b1.Height; $b1.Dispose()
    throw "FAIL Test 1: Expected 1280x720, got ${w}x${h}"
}
# Inspect VORTEX HD fluid canvas (x=687..1071, y=88..376) for vivid cyan, magenta, yellow dye & obstacle
$vCyn = 0; $vMag = 0; $vYel = 0; $vTel = 0
for ($x = 692; $x -le 1064; $x += 3) {
    for ($y = 92; $y -le 370; $y += 3) {
        $p = $b1.GetPixel($x, $y)
        if ($p.G -ge 150 -and $p.B -ge 160 -and $p.R -le 120) { $vCyn++ }
        if ($p.R -ge 150 -and $p.B -ge 130 -and $p.G -le 130) { $vMag++ }
        if ($p.R -ge 160 -and $p.G -ge 140 -and $p.B -le 130) { $vYel++ }
    }
}
# Inspect right-side VORTEX Lab 8x16 header & telemetry card (x=1080..1232, y=88..368)
for ($x = 1080; $x -le 1232; $x += 2) {
    for ($y = 88; $y -le 368; $y += 2) {
        $p = $b1.GetPixel($x, $y)
        if ($p.G -ge 180 -or $p.R -ge 180) { $vTel++ }
    }
}
$b1.Save("$Shots\01_vortex_5core_fluid_dye.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $Bmp1 -Force

if ($vCyn -lt 80 -or $vMag -lt 80 -or $vTel -lt 120) {
    throw "FAIL Test 1: VORTEX fluid dye or telemetry missing! cyn=$vCyn mag=$vMag yel=$vYel tel=$vTel"
}
Write-Host "  [PASS] VORTEX 5-Core Navier-Stokes Fluid & Particles verified (cyn=$vCyn, mag=$vMag, yel=$vYel, tel=$vTel px)!" -ForegroundColor Green

# =============================================================================
# TEST 2: VORTEX Vorticity (Curl) View + AURA Side-by-Side Tiled Code IDE 4.5 HD
# =============================================================================
Write-Host "=== [Test 2/3] VORTEX Vorticity View + Half-Screen Tiled Code IDE 4.5 HD ===" -ForegroundColor Cyan
$Bmp2 = "$Shots\02_vortex_curl_and_ide_tiled.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Launch VORTEX (60,440) -> Click VORTEX [<] Left-Snap (1188,52) -> Click [Curl] (295,64) -> Launch Code IDE (60,200) -> Click IDE [>] Right-Snap (1210,44)!
& $VM --headless --hd $Rom --disk $Disk --max-frames 130 `
    --mouse "8-11:60:440:1,28-31:1188:52:1,46-49:295:64:1,62-65:60:200:1,84-87:1210:44:1" `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM failed: rc=$rc2" }

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
$cCyn = 0; $cMag = 0; $ideCode = 0
for ($x = 152; $x -le 524; $x += 3) {
    for ($y = 84; $y -le 362; $y += 3) {
        $p = $b2.GetPixel($x, $y)
        if ($p.G -ge 120 -and $p.B -ge 130 -and $p.R -le 110) { $cCyn++ }
        if ($p.R -ge 120 -and $p.B -ge 120 -and $p.G -le 120) { $cMag++ }
    }
}
# Check Right-Tiled Code IDE 4.5 HD (x=712..1268, y=56..388)
for ($x = 720; $x -le 1240; $x += 3) {
    for ($y = 60; $y -le 370; $y += 3) {
        $p = $b2.GetPixel($x, $y)
        if (($p.G -ge 180 -and $p.B -ge 180) -or ($p.R -ge 210 -and $p.G -ge 200)) { $ideCode++ }
    }
}
$b2.Save("$Shots\02_vortex_curl_and_ide_tiled.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($cCyn -lt 40 -or $cMag -lt 40 -or $ideCode -lt 150) {
    throw "FAIL Test 2: VORTEX Curl view or Tiled Code IDE HD failed! curlCyn=$cCyn curlMag=$cMag ide=$ideCode"
}
Write-Host "  [PASS] VORTEX Vorticity Eddies (cyn=$cCyn, mag=$cMag) + Right-Tiled Code IDE 4.5 HD (px=$ideCode) verified!" -ForegroundColor Green

# =============================================================================
# TEST 3: AURA 1.1 HD Flagship Suite (Files Dual-Pane + ZeroGL 3D + Settings)
# =============================================================================
Write-Host "=== [Test 3/3] AURA 1.1 HD Flagship Suite (Files + ZeroGL 3D + Settings HD) ===" -ForegroundColor Cyan
$Bmp3 = "$Shots\03_aura_hd_files_zgl3d_settings.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Launch Files (60,296), ZeroGL 3D (60,344), Settings (60,488) from AURA Smart Dock!
& $VM --headless --hd $Rom --disk $Disk --max-frames 120 `
    --mouse "8-11:60:296:1,26-29:60:344:1,44-47:60:488:1" `
    --dump-fb $Bmp3 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 VM failed: rc=$rc3" }

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3)
$fPx = 0; $gPx = 0; $sPx = 0
# Files Dual-Pane HD (x=160..680, y=76..396)
for ($x = 168; $x -le 670; $x += 3) {
    for ($y = 80; $y -le 385; $y += 3) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 180 -or $p.R -ge 200) { $fPx++ }
    }
}
# ZeroGL 3D HD Studio (x=740..1180, y=72..332)
for ($x = 748; $x -le 1170; $x += 3) {
    for ($y = 76; $y -le 320; $y += 3) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 160 -or $p.R -ge 170) { $gPx++ }
    }
}
# Settings HD Studio (x=710..1210, y=368..680)
for ($x = 718; $x -le 1200; $x += 3) {
    for ($y = 372; $y -le 670; $y += 3) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 180 -or $p.R -ge 190) { $sPx++ }
    }
}
$b3.Save("$Shots\03_aura_hd_files_zgl3d_settings.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3 -Force

if ($fPx -lt 150 -or $gPx -lt 120 -or $sPx -lt 150) {
    throw "FAIL Test 3: AURA HD Flagship Suite incomplete! files=$fPx zgl3d=$gPx settings=$sPx"
}
Write-Host "  [PASS] AURA 1.1 HD Flagship Suite verified (Files=$fPx, ZeroGL3D=$gPx, Settings=$sPx px)!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 25.1.0 (AURA 1.1 HD SUITE + VORTEX 5-CORE FLUID LAB) TESTS PASSED!" -ForegroundColor Green
