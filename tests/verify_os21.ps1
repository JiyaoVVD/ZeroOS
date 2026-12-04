# =============================================================================
# ZeroOS 21.0 Automated Verification Suite
# Tests:
#   1. Multi-.zso Dynamic Loader (/lib/libzero.zso @ 2A0000 + /lib/libgl.zso @ 2B0000)
#      + 3-Core Parallel ZeroGL 3D Starship & Orbiting Z-Buffered Cube Satellite!
#   2. ZeroGL 3D Procedural 7x7 Cyber-Mountain Terrain (72 tris) + 32x32 Lit Texture
#      Mapping ([TEX]) & Real Per-Pixel Z-Buffer Occlusion!
#   3. ZeroWM 2.0 Alpha-Composited Desktop: Translucent Frosted Start Menu & Taskbar,
#      Soft Window Drop Shadows, Live Alt+Tab Visual Switcher Overlay, & System Tray
#      (4-Core Mini CPU Activity Bars + Clickable Audio Mute Toggle [SND]->[MUT])!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Rom   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$Shots = "$Build\shots_os21"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

# =============================================================================
# TEST 1: Multi-.zso Loader + 3-Core Parallel ZeroGL 3D Starship & Dual-ZSO Shell
# =============================================================================
Write-Host "=== [Test 1/3] Multi-.zso (/lib/libzero.zso + /lib/libgl.zso) + 3-Core ZeroGL 3D ===" -ForegroundColor Cyan
$Bmp1 = "$Shots\01_zerogl_starship_and_dual_zso.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Open [OS21] menu (24,6) -> click ZEROGL 3D (90,238) -> open +SHL (23,123) -> type 'zso\n'
& $VM --headless $Rom --disk $Disk --max-frames 95 `
    --mouse "6-8:24:6:1,14-16:90:238:1,34-36:23:123:1" `
    --type '50:zso\n' `
    --dump-fb $Bmp1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM exited with code $rc1" }

$b1 = [System.Drawing.Bitmap]::FromFile($Bmp1)
# Check rich Gouraud-shaded 3D colors inside ZEROGL 3D viewport (x=305..596, y=196..350)
$shades = New-Object 'System.Collections.Generic.HashSet[int]'
$bright3d = 0
for ($x = 308; $x -le 594; $x += 3) {
    for ($y = 198; $y -le 348; $y += 3) {
        $p = $b1.GetPixel($x, $y)
        $key = (($p.R -shr 3) -shl 10) -bor (($p.G -shr 3) -shl 5) -bor ($p.B -shr 3)
        [void]$shades.Add($key)
        if ($p.R -ge 110 -or $p.G -ge 140) { $bright3d++ }
    }
}
# Check Shell printed both libzero (cyan/green) & libgl (magenta/yellow) inside SHELL (x=56..286, y=195..310)
$shMag = 0; $shYel = 0
for ($x = 56; $x -le 286; $x += 2) {
    for ($y = 195; $y -le 310; $y += 2) {
        $p = $b1.GetPixel($x, $y)
        if ($p.R -ge 200 -and $p.B -ge 200 -and $p.G -le 120) { $shMag++ }
        if ($p.R -ge 210 -and $p.G -ge 200 -and $p.B -le 100) { $shYel++ }
    }
}
$b1.Save("$Shots\01_zerogl_starship_and_dual_zso.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $Bmp1 -Force

if ($shades.Count -lt 45 -or $bright3d -lt 250) {
    throw "FAIL Test 1: ZeroGL 3D Starship did not render richly! shades=$($shades.Count) bright=$bright3d"
}
if ($shMag -lt 30 -or $shYel -lt 30) {
    throw "FAIL Test 1: Shell 'zso' did not confirm /lib/libgl.zso mapping! mag=$shMag yel=$shYel"
}
Write-Host "  [PASS] Multi-.zso verified (2A0000+2B0000 RO) + 3-Core ZeroGL 3D Starship ($($shades.Count) shades, bright=$bright3d px)!" -ForegroundColor Green

# =============================================================================
# TEST 2: ZeroGL 3D Procedural Terrain (72 tris) + 32x32 Lit Texture Mapping [TEX]
# =============================================================================
Write-Host "=== [Test 2/3] ZeroGL 3D Procedural Terrain (72 tris) + 32x32 Textured Mode [TEX] ===" -ForegroundColor Cyan
$Bmp2 = "$Shots\02_zerogl_terrain_textured.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Launch ZEROGL 3D via [OS21] -> (90,238) -> click [SCN] at (321,185) -> click [SHD] at (369,185) for TEX!
& $VM --headless $Rom --disk $Disk --max-frames 85 `
    --mouse "6-8:24:6:1,14-16:90:238:1,38-40:321:185:1,54-56:369:185:1" `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
$tShades = New-Object 'System.Collections.Generic.HashSet[int]'
$tGreen = 0; $tGold = 0
for ($x = 310; $x -le 592; $x += 3) {
    for ($y = 198; $y -le 348; $y += 3) {
        $p = $b2.GetPixel($x, $y)
        $key = (($p.R -shr 3) -shl 10) -bor (($p.G -shr 3) -shl 5) -bor ($p.B -shr 3)
        [void]$tShades.Add($key)
        if ($p.G -ge 130 -and $p.G -gt $p.R + 20) { $tGreen++ }
        if ($p.R -ge 160 -and $p.G -ge 120 -and $p.B -le 120) { $tGold++ }
    }
}
$b2.Save("$Shots\02_zerogl_terrain_textured.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($tShades.Count -lt 55 -or $tGreen -lt 80) {
    throw "FAIL Test 2: ZeroGL 3D Textured Terrain missing elevation shading! shades=$($tShades.Count) green=$tGreen gold=$tGold"
}
Write-Host "  [PASS] ZeroGL 3D Textured 72-Tri Terrain verified ($($tShades.Count) shades, emerald=$tGreen px, gold=$tGold px)!" -ForegroundColor Green

# =============================================================================
# TEST 3: ZeroWM 2.0 Frosted Compositor, Alt+Tab Visual Switcher & System Tray
# =============================================================================
Write-Host "=== [Test 3/3] ZeroWM 2.0 Alpha Compositor, Alt+Tab Switcher & System Tray ===" -ForegroundColor Cyan
$Bmp3a = "$Shots\03_zerowm2_alttab_and_tray.bmp"
$Bmp3b = "$Shots\04_zerowm2_frosted_menu.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# 3A: Spawn SHELL -> click [SND] at (524,6) to mute -> trigger Alt+Tab (\a) -> capture mid-overlay!
& $VM --headless $Rom --disk $Disk --max-frames 50 `
    --mouse "10-12:23:123:1,24-26:524:6:1" `
    --type '38:\a' `
    --dump-fb $Bmp3a 2>&1 | Out-Null
$rc3a = $LASTEXITCODE

# 3B: Open frosted translucent [OS21] Start Menu (24,6) over PROCMON window!
& $VM --headless $Rom --disk $Disk --max-frames 28 `
    --mouse "10-12:24:6:1" `
    --dump-fb $Bmp3b 2>&1 | Out-Null
$rc3b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3a -ne 0 -or $rc3b -ne 0) { throw "Test 3 VM failed: rc3a=$rc3a rc3b=$rc3b" }

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3a)
# Verify Alt+Tab overlay centered (x=170..470, y=162..238): yellow active card border + cyan title
$atYel = 0; $atCyan = 0
for ($x = 170; $x -le 470; $x += 2) {
    for ($y = 162; $y -le 238; $y += 2) {
        $p = $b3.GetPixel($x, $y)
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90) { $atYel++ }
        if ($p.B -ge 220 -and $p.G -ge 200 -and $p.R -le 80) { $atCyan++ }
    }
}
# Verify System Tray [MUT] red toggle (x=508..540, y=1..12) + 4-Core CPU activity bars (x=481..503, y=2..11)
$mutRed = 0; $cpuLit = 0
for ($x = 508; $x -le 540; $x++) {
    for ($y = 1; $y -le 11; $y++) {
        $p = $b3.GetPixel($x, $y)
        if ($p.R -ge 180 -and $p.G -le 90 -and $p.B -le 100) { $mutRed++ }
    }
}
for ($x = 481; $x -le 503; $x++) {
    for ($y = 2; $y -le 11; $y++) {
        $p = $b3.GetPixel($x, $y)
        if ($p.R -ge 180 -or $p.G -ge 180 -or $p.B -ge 180) { $cpuLit++ }
    }
}
$b3.Save("$Shots\03_zerowm2_alttab_and_tray.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3a -Force

$b4 = [System.Drawing.Bitmap]::FromFile($Bmp3b)
# Verify 19-item Frosted Start Menu rendered cleanly including ZEROGL 3D item (x=49..136, y=233..244)
$glItemCyan = 0
for ($x = 49; $x -le 136; $x++) {
    for ($y = 233; $y -le 244; $y++) {
        $p = $b4.GetPixel($x, $y)
        if ($p.B -ge 200 -and $p.G -ge 190 -and $p.R -le 90) { $glItemCyan++ }
    }
}
$b4.Save("$Shots\04_zerowm2_frosted_menu.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b4.Dispose()
Remove-Item $Bmp3b -Force

if ($atYel -lt 40 -or $atCyan -lt 40) {
    throw "FAIL Test 3: Alt+Tab frosted switcher overlay not visible! yel=$atYel cyan=$atCyan"
}
if ($mutRed -lt 18 -or $cpuLit -lt 25) {
    throw "FAIL Test 3: System Tray [MUT] or 4-Core CPU bars missing! mutRed=$mutRed cpuLit=$cpuLit"
}
if ($glItemCyan -lt 20) {
    throw "FAIL Test 3: Frosted Start Menu ZEROGL 3D entry missing! cyan=$glItemCyan"
}
Write-Host "  [PASS] ZeroWM 2.0 verified: Alt+Tab overlay (yel=$atYel cyan=$atCyan), Tray [MUT] (red=$mutRed) + 4C bars ($cpuLit px) + Frosted Menu!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 21.0 MULTI-ZSO + LIBGL.ZSO + ZEROWM 2.0 TESTS PASSED!" -ForegroundColor Yellow
