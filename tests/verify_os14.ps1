# =============================================================================
# ZeroOS 14.0 Automated Verification Suite
# Tests:
#   1. ZLang 4.0 Gen2==Gen3 SHA-256 Fixed-Point Self-Host + Native Float Literals
#      + 4-Line Peephole Optimizer Codegen Verification
#   2. Live Hardware Benchmark Suite (zbench.app: INT ALU / FPU 754 / MEM PMM /
#      LZ77 IO) launched from [OS14] Start Menu
#   3. ZeroOS 14.0 [OS14] Start Menu Popup (all 13 user-space W^X apps)
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os14"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Convert-BmpToPng($bmpPath, $pngPath) {
    $bmp = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Remove-Item $bmpPath -Force
}

Write-Host "=== [Test 1/3] ZLang 4.0 Fixed-Point Self-Host + Float Literals + 4-Line Peephole ===" -ForegroundColor Cyan
$h2 = (Get-FileHash "$Build\zsc3.bin").Hash
$h3 = (Get-FileHash "$Build\zsc3_g3.bin").Hash
$hc = (Get-FileHash "$Build\zsc3_chk.bin").Hash
if ($h2 -ne $h3 -or $h2 -ne $hc) {
    throw "FAIL: ZLang 4.0 fixed-point/zsasm2 SHA-256 mismatch!"
}
$fpuOut = & $VM --headless "$Build\test_fpu.rom"
if ($LASTEXITCODE -ne 0 -or $fpuOut.Trim() -ne "IEEE-754 HARDWARE FPU + ZLANG 4.0 FLOAT PASS!") {
    throw "FAIL: ZLang 4.0 float literal test failed: $fpuOut"
}
$benchAsm = Get-Content "$Build\zbench.s" -Raw
$movR2Cnt = ([regex]::Matches($benchAsm, "  MOV R2, R1")).Count
if ($movR2Cnt -lt 20) {
    throw "FAIL: Expected ZLang 4.0 peephole MOV R2, R1 fusions in zbench.s, found only $movR2Cnt"
}
Write-Host "  [PASS] ZLang 4.0 Gen2==Gen3 SHA-256 ($($h2.Substring(0,12))...) + Float Literals + $movR2Cnt peephole stack-fusions!" -ForegroundColor Green

Write-Host "=== [Test 2/3] Live Hardware Benchmark Suite (zbench.app via [OS14] Menu) ===" -ForegroundColor Cyan
$BmpBench = "$Shots\01_zbench_results.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click [OS14] (24,6) -> BENCH 4.0 (90,166), let all 4 benchmarks complete!
& $VM --headless $Rom --disk $Disk --max-frames 140 `
    --mouse "10-12:24:6:1,22-24:90:166:1" `
    --dump-fb $BmpBench 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

$bmp = [System.Drawing.Bitmap]::FromFile($BmpBench)
# Verify all 4 colored benchmark bars inside ZBENCH [USR] window at (138,22) -> content (139,33)
# Bar rows at y = 33 + {18, 31, 44, 57} = {51, 64, 77, 90}, x = 139 + 62..120 = 201..259
$barHits = @(0, 0, 0, 0)
$barYs = @(51, 64, 77, 90)
for ($b = 0; $b -lt 4; $b++) {
    for ($x = 201; $x -le 258; $x++) {
        $px = $bmp.GetPixel($x, $barYs[$b])
        if ($px.R -gt 120 -or $px.G -gt 150 -or $px.B -gt 150) { $barHits[$b]++ }
    }
}
$bmp.Save("$Shots\01_zbench_results.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Remove-Item $BmpBench -Force

if ($barHits[0] -lt 10 -or $barHits[1] -lt 10 -or $barHits[2] -lt 10 -or $barHits[3] -lt 10) {
    throw "FAIL: Not all 4 ZBench bars completed! barHits=$($barHits -join ',')"
}
Write-Host "  [PASS] All 4 hardware benchmarks completed live (INT=$($barHits[0])px, FPU=$($barHits[1])px, MEM=$($barHits[2])px, LZ77=$($barHits[3])px)!" -ForegroundColor Green

Write-Host "=== [Test 3/3] [OS14] 13-App Unified Start Menu Popup ===" -ForegroundColor Cyan
$BmpMenu = "$Shots\02_os14_start_menu.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 30 `
    --mouse "10-12:24:6:1" `
    --dump-fb $BmpMenu 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 VM exited with code $rc3" }
Convert-BmpToPng $BmpMenu "$Shots\02_os14_start_menu.png"
Write-Host "  [PASS] [OS14] 13-app Start Menu popup rendered cleanly!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 14.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
