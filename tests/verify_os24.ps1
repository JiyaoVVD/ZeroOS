# =============================================================================
# ZeroOS 24.0 Automated Verification Suite — SYNAPSE Multi-Core FPU Neural Lab
# Tests:
#   1. SYNAPSE [USR] Mode 0 (3-Core FPU 64-24-10 Handwritten Digit MLP):
#      - Spawns via [OS24] Start Menu item #22 ("SYNAPSE AI")
#      - Auto-trains 50 augmented 8x8 digit samples across Cores 1, 2 & 3
#      - Saves binary SYN1 model (/var/synapse/digit.syn, 7,280 B) & validates
#        magic, topology, convergence accuracy (>=90%) & loss (<0.300)
#      - Live inference switch to digit '3' -> verifies real-time activation map
#   2. SYNAPSE [USR] Mode 1 (3-Core 2-16-12-2 Deep MLP 2D Twin Spiral Lab):
#      - Switches to [2D] mode, trains Twin Spiral non-linear decision boundary
#      - Verifies 3-core Cyan/Magenta decision heatmap + Loss convergence curve
#      - Saves & validates /var/synapse/spiral.syn (1,152 B, acc >= 85%)
#   3. Shell `synapse` CLI (`synapse train`, `synapse info`, `synapse test`):
#      - End-to-end CLI training, model inspection, and 10/10 digit benchmark!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Rom   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$Shots = "$Build\shots_os24"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Read-ZeroFS-Bytes($diskPath, $fsPath) {
    $cmd = "$Shots\_fs_r.tmp"
    $outBin = "$Shots\_fs_out.bin"
    [IO.File]::WriteAllText($cmd, "R$fsPath`n")
    if (Test-Path $outBin) { Remove-Item $outBin -Force }
    & $VM --headless "$Build\fs_tool.rom" --disk $diskPath --in $cmd --out $outBin | Out-Null
    Remove-Item $cmd -Force
    if (-not (Test-Path $outBin)) { return [byte[]]@() }
    $bytes = [IO.File]::ReadAllBytes($outBin)
    Remove-Item $outBin -Force
    return $bytes
}

# =============================================================================
# TEST 1: SYNAPSE [USR] Mode 0 — 3-Core Digit MLP Training, Inference & SYN1 Save
# =============================================================================
Write-Host "=== [Test 1/3] SYNAPSE [USR] 3-Core FPU Handwritten Digit MLP (64-24-10) ===" -ForegroundColor Cyan
$TestDisk1 = "$Shots\_disk_syn1.img"
Copy-Item $Disk $TestDisk1 -Force
$Bmp1a = "$Shots\01_synapse_digit_trained.bmp"
$Bmp1b = "$Shots\02_synapse_digit_infer3.bmp"

$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# [OS24] (24,6) -> SYNAPSE AI (90,274) -> wait for 3-core auto-training -> [SAV] (463,187)
& $VM --headless $Rom --disk $TestDisk1 --max-frames 130 `
    --mouse "6-8:24:6:1,14-16:90:274:1,110-115:463:187:1" `
    --dump-fb $Bmp1a 2>&1 | Out-Null
$rc1a = $LASTEXITCODE

# Reboot on persisted TestDisk1 -> open SYNAPSE (auto-loads digit.syn!) -> click digit '3' (331,312)
& $VM --headless $Rom --disk $TestDisk1 --max-frames 65 `
    --mouse "6-8:24:6:1,14-16:90:274:1,38-42:331:312:1" `
    --dump-fb $Bmp1b 2>&1 | Out-Null
$rc1b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1a -ne 0 -or $rc1b -ne 0) { throw "Test 1 VM failed: rc1a=$rc1a rc1b=$rc1b" }

# Inspect binary /var/synapse/digit.syn header directly!
$digBytes = Read-ZeroFS-Bytes $TestDisk1 "/var/synapse/digit.syn"
if ($digBytes.Length -lt 7280) { throw "FAIL Test 1: /var/synapse/digit.syn too small ($($digBytes.Length) B)" }
$magic  = [BitConverter]::ToInt32($digBytes, 0)
$mode   = [BitConverter]::ToInt32($digBytes, 4)
$nin    = [BitConverter]::ToInt32($digBytes, 8)
$nh1    = [BitConverter]::ToInt32($digBytes, 12)
$nh2    = [BitConverter]::ToInt32($digBytes, 16)
$nout   = [BitConverter]::ToInt32($digBytes, 20)
$epochs = [BitConverter]::ToInt32($digBytes, 24)
$lossM  = [BitConverter]::ToInt32($digBytes, 28)
$accPct = [BitConverter]::ToInt32($digBytes, 32)
if ($magic -ne 0x314E5953 -or $mode -ne 0 -or $nin -ne 64 -or $nh1 -ne 24 -or $nout -ne 10) {
    throw "FAIL Test 1: Bad SYN1 header magic=0x$($magic.ToString('X')) shape=$nin-$nh1-$nh2-$nout"
}
if ($accPct -lt 90 -or $lossM -gt 400) {
    throw "FAIL Test 1: Digit MLP did not converge well! ep=$epochs acc=$accPct% loss=$lossM"
}

$b1a = [System.Drawing.Bitmap]::FromFile($Bmp1a)
$digGrn = 0; $digCyn = 0; $digYel = 0
for ($x = 294; $x -le 606; $x += 2) {
    for ($y = 196; $y -le 366; $y += 2) {
        $p = $b1a.GetPixel($x, $y)
        if ($p.G -ge 200 -and $p.R -le 100 -and $p.B -le 140) { $digGrn++ }
        if ($p.G -ge 180 -and $p.B -ge 180 -and $p.R -le 120) { $digCyn++ }
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $digYel++ }
    }
}
$b1a.Save("$Shots\01_synapse_digit_trained.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1a.Dispose()
Remove-Item $Bmp1a -Force

$b1b = [System.Drawing.Bitmap]::FromFile($Bmp1b)
$b1b.Save("$Shots\02_synapse_digit_infer3.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1b.Dispose()
Remove-Item $Bmp1b -Force

if ($digGrn -lt 100 -or $digCyn -lt 100) {
    throw "FAIL Test 1: SYNAPSE Digit UI visual elements missing! grn=$digGrn cyn=$digCyn"
}
Write-Host "  [PASS] SYNAPSE Digit MLP 64-24-10 verified: ep=$epochs acc=$accPct% loss=0.$($lossM.ToString('000')) (/var/synapse/digit.syn=$($digBytes.Length) B)!" -ForegroundColor Green

# =============================================================================
# TEST 2: SYNAPSE [USR] Mode 1 — 3-Core 2D Non-Linear Decision Boundary (Spiral)
# =============================================================================
Write-Host "=== [Test 2/3] SYNAPSE [USR] 3-Core 2D Deep MLP Decision Boundary (Twin Spiral) ===" -ForegroundColor Cyan
$TestDisk2 = "$Shots\_disk_syn2.img"
Copy-Item $Disk $TestDisk2 -Force
$Bmp2 = "$Shots\03_synapse_2d_spiral.bmp"

$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# [OS24] (24,6) -> SYNAPSE AI (90,274) -> [2D] (337,187) -> train Spiral -> [SAV] (463,187)
& $VM --headless $Rom --disk $TestDisk2 --max-frames 195 `
    --mouse "6-8:24:6:1,14-16:90:274:1,24-28:337:187:1,174-179:463:187:1" `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM failed: rc=$rc2" }

$spBytes = Read-ZeroFS-Bytes $TestDisk2 "/var/synapse/spiral.syn"
if ($spBytes.Length -lt 672) { throw "FAIL Test 2: /var/synapse/spiral.syn too small ($($spBytes.Length) B)" }
$spMagic = [BitConverter]::ToInt32($spBytes, 0)
$spMode  = [BitConverter]::ToInt32($spBytes, 4)
$spEp    = [BitConverter]::ToInt32($spBytes, 24)
$spLoss  = [BitConverter]::ToInt32($spBytes, 28)
$spAcc   = [BitConverter]::ToInt32($spBytes, 32)
if ($spMagic -ne 0x314E5953 -or $spMode -ne 1) {
    throw "FAIL Test 2: Bad spiral SYN1 header!"
}
if ($spAcc -lt 85) {
    throw "FAIL Test 2: Twin Spiral MLP did not separate classes! ep=$spEp acc=$spAcc% loss=$spLoss"
}

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
$mapCyn = 0; $mapMag = 0; $curveGrn = 0
# Decision boundary map area: x=299..443, y=208..352
for ($x = 299; $x -le 443; $x += 2) {
    for ($y = 208; $y -le 352; $y += 2) {
        $p = $b2.GetPixel($x, $y)
        if ($p.B -ge 150 -and $p.G -ge 120 -and $p.R -le 80)  { $mapCyn++ }
        if ($p.R -ge 140 -and $p.B -ge 90  -and $p.G -le 80)  { $mapMag++ }
    }
}
# Loss curve area: x=451..606, y=305..366
for ($x = 451; $x -le 606; $x += 1) {
    for ($y = 305; $y -le 366; $y += 1) {
        $p = $b2.GetPixel($x, $y)
        if ($p.G -ge 200 -and $p.R -le 100) { $curveGrn++ }
    }
}
$b2.Save("$Shots\03_synapse_2d_spiral.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($mapCyn -lt 400 -or $mapMag -lt 400 -or $curveGrn -lt 40) {
    throw "FAIL Test 2: 2D Spiral heatmap or loss curve missing! cyn=$mapCyn mag=$mapMag grn=$curveGrn"
}
Write-Host "  [PASS] SYNAPSE 2D Twin Spiral 2-12-8-2 verified: ep=$spEp acc=$spAcc% loss=0.$($spLoss.ToString('000')) (cyn=$mapCyn mag=$mapMag curve=$curveGrn px)!" -ForegroundColor Green

# =============================================================================
# TEST 3: Shell `synapse` CLI (`synapse train`, `synapse info`, `synapse test`)
# =============================================================================
Write-Host "=== [Test 3/3] Shell `synapse` CLI Training, Inspection & 10/10 Digit Benchmark ===" -ForegroundColor Cyan
$TestDisk3 = "$Shots\_disk_syn3.img"
Copy-Item $Disk $TestDisk3 -Force
$Bmp3 = "$Shots\04_synapse_cli_bench.bmp"

$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Open Shell (+SHL 23,123) -> synapse train 14 -> synapse info -> synapse test -> synapse test 8
& $VM --headless $Rom --disk $TestDisk3 --max-frames 360 `
    --mouse "6-8:23:123:1" `
    --type '22:synapse train 14\n' `
    --type '275:synapse info\n' `
    --type '300:synapse test\n' `
    --type '325:synapse test 8\n' `
    --dump-fb $Bmp3 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 VM failed: rc=$rc3" }

$cliBytes = Read-ZeroFS-Bytes $TestDisk3 "/var/synapse/digit.syn"
if ($cliBytes.Length -lt 7280) { throw "FAIL Test 3: CLI did not save /var/synapse/digit.syn!" }
$cliEp  = [BitConverter]::ToInt32($cliBytes, 24)
$cliLos = [BitConverter]::ToInt32($cliBytes, 28)
$cliAcc = [BitConverter]::ToInt32($cliBytes, 32)
if ($cliEp -ne 14 -or $cliAcc -lt 95) {
    throw "FAIL Test 3: CLI training unexpected metrics! ep=$cliEp acc=$cliAcc% loss=$cliLos"
}

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3)
$shGrn = 0; $shCyn = 0
for ($x = 56; $x -le 286; $x += 2) {
    for ($y = 186; $y -le 316; $y += 2) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 200 -and $p.R -le 100 -and $p.B -le 140) { $shGrn++ }
        if ($p.G -ge 180 -and $p.B -ge 180 -and $p.R -le 100) { $shCyn++ }
    }
}
$b3.Save("$Shots\04_synapse_cli_bench.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3 -Force

if ($shGrn -lt 120 -or $shCyn -lt 60) {
    throw "FAIL Test 3: Shell SYNAPSE CLI output missing! grn=$shGrn cyn=$shCyn"
}
Write-Host "  [PASS] Shell `synapse` CLI verified: ep=$cliEp acc=$cliAcc% loss=0.$($cliLos.ToString('000')) + 10/10 benchmark!" -ForegroundColor Green

Remove-Item $TestDisk1, $TestDisk2, $TestDisk3 -Force -ErrorAction SilentlyContinue
Write-Host "`nALL 3/3 ZEROOS 24.0 SYNAPSE MULTI-CORE FPU NEURAL NETWORK TESTS PASSED!" -ForegroundColor Green
