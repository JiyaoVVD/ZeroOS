# =============================================================================
# ZeroOS 19.0 Automated Verification Suite
# Tests:
#   1. ZLang 4.5 RegAlloc Optimizing Compiler: Gen2==Gen3 SHA-256 Fixed-Point,
#      R6..R10 Local Register Allocation, Single-Inst Loop Increments &
#      Register-Direct ALU/FPU Peephole Fusion!
#   2. ZS-32 v11.0 Quad-Core Symmetric SMP: 4-Core Live PROCMON Sparklines
#      (C0 Cyan | C1 Green | C2 Yellow | C3 Magenta) + 3-Core Parallel FPU
#      Ray3D (ZRAY + 2 Shared-PTBR Worker Threads across Cores 1, 2 & 3)!
#   3. ZLang 4.5 ZBENCH Live Speedup (4/4 OK) + 4-Core Parallel wthread.app!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os19"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

Write-Host "=== [Test 1/3] ZLang 4.5 RegAlloc (R6..R10) + Peephole Fusion + SHA-256 Fixed-Point ===" -ForegroundColor Cyan
$h2 = (Get-FileHash "$Build\zsc3.bin" -Algorithm SHA256).Hash
$h3 = (Get-FileHash "$Build\zsc3_g3.bin" -Algorithm SHA256).Hash
if ($h2 -ne $h3) { throw "FAIL: ZLang 4.5 Gen2 != Gen3 fixed-point! $h2 vs $h3" }

$benchAsm = [IO.File]::ReadAllText("$Build\zbench.s")
$rayAsm   = [IO.File]::ReadAllText("$Build\zray.s")
$regPush  = ([regex]::Matches($rayAsm, "  PUSH R(6|7|8|9|10)")).Count
$regInc   = ([regex]::Matches($benchAsm + $rayAsm, "  ADDI R(6|7|8|9|10), R(6|7|8|9|10), ")).Count
$regFuse  = ([regex]::Matches($benchAsm + $rayAsm, "  (ADD|SUB|MUL|XOR|AND|OR|FADD|FSUB|FMUL|FDIV|FLT) R1, R1, R(6|7|8|9|10)")).Count
if ($regPush -lt 20 -or $regInc -lt 15 -or $regFuse -lt 15) {
    throw "FAIL: ZLang 4.5 RegAlloc/Fusion counts too low! push=$regPush inc=$regInc fuse=$regFuse"
}
Write-Host "  [PASS] ZLang 4.5 Gen2==Gen3 ($($h2.Substring(0,12))...) | regPush=$regPush regInc=$regInc regFuse=$regFuse!" -ForegroundColor Green

Write-Host "=== [Test 2/3] Quad-Core SMP (4-Core PROCMON + 3-Core Parallel FPU Ray3D) ===" -ForegroundColor Cyan
$Bmp1 = "$Shots\01_quadcore_smp_ray3d_procmon.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Launch +RAY (23, 207) -> spawns ZRAY + 2 worker threads running in parallel across Cores 1, 2, 3!
& $VM --headless $Rom --disk $Disk --max-frames 75 `
    --mouse "8-10:23:207:1" `
    --dump-fb $Bmp1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 2 VM exited with code $rc1" }

$b1 = [System.Drawing.Bitmap]::FromFile($Bmp1)
# Check all 4 core sparklines inside PROCMON (window at 52,20 -> client origin 53,31):
# C0 Cyan (x=58..122), C1 Green (x=128..176), C2 Yellow (x=181..229), C3 Magenta (x=234..282), y=44..64
$c0Px = 0; $c1Px = 0; $c2Px = 0; $c3Px = 0
for ($y = 44; $y -le 64; $y++) {
    for ($x = 58; $x -le 122; $x += 2) { $p = $b1.GetPixel($x, $y); if ($p.B -ge 220 -and $p.G -ge 200 -and $p.R -le 80) { $c0Px++ } }
    for ($x = 128; $x -le 176; $x += 2) { $p = $b1.GetPixel($x, $y); if ($p.G -ge 220 -and $p.R -le 80 -and $p.B -le 130) { $c1Px++ } }
    for ($x = 181; $x -le 229; $x += 2) { $p = $b1.GetPixel($x, $y); if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90) { $c2Px++ } }
    for ($x = 234; $x -le 282; $x += 2) { $p = $b1.GetPixel($x, $y); if ($p.R -ge 210 -and $p.B -ge 220 -and $p.G -le 100) { $c3Px++ } }
}
# Check 3-Core Parallel FPU Ray3D (306,20,296,172) Phong shades + green "3C SMP FPU#" badge
$rayCols = New-Object System.Collections.Generic.HashSet[int]
for ($x = 310; $x -le 596; $x += 2) {
    for ($y = 48; $y -le 198; $y += 2) {
        $p = $b1.GetPixel($x, $y)
        $null = $rayCols.Add(($p.R -shl 16) -bor ($p.G -shl 8) -bor $p.B)
    }
}
$badge3c = 0
for ($x = 480; $x -le 575; $x++) {
    for ($y = 32; $y -le 42; $y++) {
        $p = $b1.GetPixel($x, $y)
        if ($p.G -ge 220 -and $p.R -le 80 -and $p.B -le 130) { $badge3c++ }
    }
}
$b1.Save("$Shots\01_quadcore_smp_ray3d_procmon.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $Bmp1 -Force

if ($c0Px -lt 100 -or $c1Px -lt 40 -or $c2Px -lt 40 -or $c3Px -lt 40) {
    throw "FAIL: 4-Core PROCMON sparklines not all active! C0=$c0Px C1=$c1Px C2=$c2Px C3=$c3Px"
}
if ($rayCols.Count -lt 140 -or $badge3c -lt 40) {
    throw "FAIL: 3-Core Parallel FPU Ray3D render/badge check failed! shades=$($rayCols.Count) badge3c=$badge3c"
}
Write-Host "  [PASS] 4-Core SMP verified (C0=$c0Px C1=$c1Px C2=$c2Px C3=$c3Px px) + 3-Core Parallel RAY3D ($($rayCols.Count) shades, 3C badge=$badge3c px)!" -ForegroundColor Green

Write-Host "=== [Test 3/3] ZLang 4.5 ZBENCH Live Speedup + Quad-Core Parallel wthread.app ===" -ForegroundColor Cyan
$Bmp2 = "$Shots\02_zlang45_zbench_speedup.bmp"
$Bmp3 = "$Shots\03_quadcore_threads_parallel.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 80 `
    --mouse "8-10:23:275:1" `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE

& $VM --headless $Rom --disk $Disk --max-frames 90 `
    --mouse "8-10:23:343:1" `
    --dump-fb $Bmp3 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0 -or $rc3 -ne 0) { throw "Test 3 VM failed: rc2=$rc2 rc3=$rc3" }

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
# Verify ZBENCH (138,22,172,94 -> client 139,33) green "4/4 OK" at x=255..305, y=102..112
$okPx = 0
for ($x = 255; $x -le 305; $x++) {
    for ($y = 102; $y -le 112; $y++) {
        $p = $b2.GetPixel($x, $y)
        if ($p.G -ge 220 -and $p.R -le 80 -and $p.B -le 130) { $okPx++ }
    }
}
$b2.Save("$Shots\02_zlang45_zbench_speedup.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3)
$mtxOk = 0
for ($x = 470; $x -le 552; $x++) {
    for ($y = 310; $y -le 322; $y++) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 220 -and $p.R -le 80 -and $p.B -le 130) { $mtxOk++ }
    }
}
$b3.Save("$Shots\03_quadcore_threads_parallel.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3 -Force

if ($okPx -lt 30) { throw "FAIL: ZBENCH 4/4 OK not completed in 80 frames! okPx=$okPx" }
if ($mtxOk -lt 30) { throw "FAIL: Quad-core wthread.app MUTEX OK! not completed in 90 frames! mtxOk=$mtxOk" }
Write-Host "  [PASS] ZLang 4.5 ZBENCH (4/4 OK=$okPx px) & Quad-Core wthread.app (MUTEX OK=$mtxOk px) passed!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 19.0 QUAD-CORE SMP + ZLANG 4.5 TESTS PASSED!" -ForegroundColor Yellow
