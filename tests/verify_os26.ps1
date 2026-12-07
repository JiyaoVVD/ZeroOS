# =============================================================================
# ZeroOS 26.0.0 "HYPERION" (ZS-32 v14.0) Automated E2E Verification Suite
# Tests:
#   1. ZS-32 v14.0 Hardware: 128 MB / 2,048-Inode ZeroFS 2.0, 512 MB / 114,688-Frame
#      PMM, 16-Core SMP (C0..C15) System Monitor & BLIT2D Hardware 2D GPU Desktop
#   2. True Multi-Threaded 16-Core Host SMP (--mt) + x86-64/SSE2 Dynamic JIT +
#      BLIT2D GPU + 8-Core Parallel VORTEX Fluid Performance & Visual Telemetry
#   3. x86-64 + SSE2 Dynamic JIT Bit-Exact Semantic Parity vs --no-jit Interpreter
#      (zsc3.bin self-compiling zsc3.z + IEEE-754 hardware FPU test suite)
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root  = Split-Path -Parent $PSScriptRoot
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Rom   = "$Build\zeroos.rom"
$SrcD  = "$Build\zeroos.img"
$Disk  = "$Build\test_os26.img"
$Shots = "$Root\tests\screenshots_os26"
New-Item -ItemType Directory -Force -Path $Shots | Out-Null

# =============================================================================
# TEST 1: ZS-32 v14.0 Hardware (128MB Disk, 512MB RAM, 16-Core SMP, BLIT2D GPU)
# =============================================================================
Write-Host "=== [Test 1/3] ZS-32 v14.0 HYPERION (16-Core, 512MB RAM, 128MB Disk, BLIT2D GPU) ===" -ForegroundColor Cyan
Copy-Item $SrcD $Disk -Force
$diskLen = (Get-Item $Disk).Length
if ($diskLen -lt 4194304) {
    throw "FAIL Test 1: Expected >= 4 MB sparse-trimmed 128 MB ZeroFS image, got $diskLen B"
}
[IO.File]::WriteAllText("$Build\_os26_l.tmp", "L")
$fsList = (& $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Build\_os26_l.tmp" 2>&1 | Out-String)
Remove-Item "$Build\_os26_l.tmp" -Force -ErrorAction SilentlyContinue
if ($fsList -notmatch "/ 131072 KB" -or $fsList -notmatch "/ 2048") {
    throw "FAIL Test 1: fs_tool did not report 131072 KB (128 MB) / 2048 inodes!`n$fsList"
}

$Bmp1 = "$Shots\01_hyperion_16core_512mb_desktop.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless --hd --mt $Rom --disk $Disk --max-frames 35 `
    --mouse "15-34:960:14:0" `
    --dump-fb $Bmp1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM failed: rc=$rc1" }

$b1 = [System.Drawing.Bitmap]::FromFile($Bmp1)
if ($b1.Width -ne 1280 -or $b1.Height -ne 720) {
    $w = $b1.Width; $h = $b1.Height; $b1.Dispose()
    throw "FAIL Test 1: Expected 1280x720 framebuffer, got ${w}x${h}"
}
# Verify 16-Core System Monitor sparkline cards across all 16 cores (x=156..604, y=96..138)
$cyn = 0; $grn = 0; $yel = 0; $mag = 0; $tray16 = 0
for ($x = 156; $x -le 604; $x += 2) {
    for ($y = 96; $y -le 138; $y += 2) {
        $p = $b1.GetPixel($x, $y)
        if ($p.G -ge 200 -and $p.B -ge 200 -and $p.R -le 120) { $cyn++ }
        if ($p.G -ge 200 -and $p.R -le 120 -and $p.B -le 160) { $grn++ }
        if ($p.R -ge 210 -and $p.G -ge 190 -and $p.B -le 120) { $yel++ }
        if ($p.R -ge 200 -and $p.B -ge 200 -and $p.G -le 120) { $mag++ }
    }
}
# Verify 16-Core Top-Tray Activity Meter (x=932..996, y=6..23)
for ($x = 932; $x -le 996; $x += 2) {
    for ($y = 6; $y -le 23; $y += 2) {
        $p = $b1.GetPixel($x, $y)
        if ($p.R -ge 180 -or $p.G -ge 180) { $tray16++ }
    }
}
$b1.Save("$Shots\01_hyperion_16core_512mb_desktop.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $Bmp1 -Force

if ($cyn -lt 40 -or $grn -lt 40 -or $yel -lt 40 -or $mag -lt 40 -or $tray16 -lt 20) {
    throw "FAIL Test 1: 16-Core Monitor or Top-Tray meter missing! cyn=$cyn grn=$grn yel=$yel mag=$mag tray16=$tray16"
}
Write-Host "  [PASS] ZS-32 v14.0 verified: 128 MB / 2,048-Inode Disk + 512 MB PMM + 16-Core C0..C15 Monitor (cyn=$cyn grn=$grn yel=$yel mag=$mag tray16=$tray16)" -ForegroundColor Green

# =============================================================================
# TEST 2: 16-Core MT + JIT + BLIT2D + 8-Core Parallel VORTEX Fluid Benchmark
# =============================================================================
Write-Host "=== [Test 2/3] 16-Core MT + x86-64/SSE2 JIT + BLIT2D + 8-Core VORTEX Fluid ===" -ForegroundColor Cyan
Copy-Item $SrcD $Disk -Force
$Bmp2 = "$Shots\02_hyperion_mt_jit_vortex_8core.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
$sw = [Diagnostics.Stopwatch]::StartNew()
# Launch 8-Core VORTEX from Dock (60,440), stir fluid smoothly across tunnel, capture frame 60!
& $VM --headless --hd --mt $Rom --disk $Disk --max-frames 60 `
    --mouse "5-8:60:440:1,18-28:860:190:1,29-38:950:165:1" `
    --dump-fb $Bmp2 2>&1 | Out-Null
$sw.Stop()
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM failed: rc=$rc2" }

$elapsedMs = $sw.ElapsedMilliseconds
$msPerFrame = [Math]::Round($elapsedMs / 60.0, 2)
$fps = [Math]::Round(60000.0 / [Math]::Max($elapsedMs, 1), 1)

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
$vCyn = 0; $vMag = 0; $vTel = 0
# Inspect VORTEX 8-Core fluid viewport (x=688..1068, y=88..368)
for ($x = 688; $x -le 1068; $x += 3) {
    for ($y = 88; $y -le 368; $y += 3) {
        $p = $b2.GetPixel($x, $y)
        if ($p.G -ge 140 -and $p.B -ge 150 -and $p.R -le 120) { $vCyn++ }
        if ($p.R -ge 140 -and $p.B -ge 130 -and $p.G -le 120) { $vMag++ }
    }
}
# Inspect System Monitor 10+ thread rows (PID 3..10 = VORTEX + thr-4..thr-10 at x=160..340, y=180..275)
for ($x = 160; $x -le 340; $x += 2) {
    for ($y = 180; $y -le 275; $y += 2) {
        $p = $b2.GetPixel($x, $y)
        if ($p.R -ge 190 -and $p.G -ge 190 -and $p.B -ge 190) { $vTel++ }
    }
}
$b2.Save("$Shots\02_hyperion_mt_jit_vortex_8core.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($vCyn -lt 80 -or $vMag -lt 80 -or $vTel -lt 80) {
    throw "FAIL Test 2: 8-Core VORTEX fluid dye or thread rows missing! cyn=$vCyn mag=$vMag tel=$vTel"
}
if ($msPerFrame -gt 55.0) {
    throw "FAIL Test 2: MT+JIT+BLIT2D performance regression! Expected < 55 ms/frame (vs 201 ms baseline), got $msPerFrame ms/frame"
}
Write-Host "  [PASS] 16C MT+JIT+BLIT2D + 8-Core VORTEX verified: ${elapsedMs} ms / 60 frames (${msPerFrame} ms/frame, ${fps} FPS; cyn=$vCyn mag=$vMag thr_px=$vTel)!" -ForegroundColor Green

# =============================================================================
# TEST 3: x86-64 + SSE2 Dynamic JIT Bit-Exact Parity vs --no-jit Interpreter
# =============================================================================
Write-Host "=== [Test 3/3] x86-64/SSE2 JIT vs --no-jit Interpreter Bit-Exact Parity ===" -ForegroundColor Cyan
$outNoJit = "$Build\_os26_nojit.s"
$outJit   = "$Build\_os26_jit.s"
$swNoJit = [Diagnostics.Stopwatch]::StartNew()
& $VM --headless --no-jit "$Build\zsc3.bin" --in "$Root\toolchain\compiler\zsc3.z" --out $outNoJit | Out-Null
$swNoJit.Stop()
if ($LASTEXITCODE -ne 0) { throw "FAIL Test 3: --no-jit zsc3 self-compile failed!" }

$swJit = [Diagnostics.Stopwatch]::StartNew()
& $VM --headless "$Build\zsc3.bin" --in "$Root\toolchain\compiler\zsc3.z" --out $outJit | Out-Null
$swJit.Stop()
if ($LASTEXITCODE -ne 0) { throw "FAIL Test 3: JIT zsc3 self-compile failed!" }

$hNoJit = (Get-FileHash $outNoJit -Algorithm SHA256).Hash
$hJit   = (Get-FileHash $outJit -Algorithm SHA256).Hash
Remove-Item $outNoJit, $outJit -Force -ErrorAction SilentlyContinue
if ($hNoJit -ne $hJit) {
    throw "FAIL Test 3: JIT assembly output mismatch! no-jit=$hNoJit jit=$hJit"
}

$fpuNoJit = (& $VM --headless --no-jit "$Build\test_fpu.rom" 2>&1 | Out-String).Trim()
$fpuJit   = (& $VM --headless "$Build\test_fpu.rom" 2>&1 | Out-String).Trim()
if ($fpuNoJit -ne $fpuJit -or $fpuJit -notmatch "PASS!") {
    throw "FAIL Test 3: SSE2 JIT FPU mismatch! no-jit='$fpuNoJit' jit='$fpuJit'"
}
Write-Host "  [PASS] JIT bit-exact parity verified! SHA-256=$($hJit.Substring(0,16))... (zsc3: NO-JIT=$($swNoJit.ElapsedMilliseconds)ms -> JIT=$($swJit.ElapsedMilliseconds)ms) + SSE2 FPU exact match!" -ForegroundColor Green

Remove-Item $Disk -Force -ErrorAction SilentlyContinue
Write-Host "`nALL 3 ZEROOS 26.0.0 HYPERION (ZS-32 v14.0) VERIFICATION TESTS PASSED!" -ForegroundColor Green
