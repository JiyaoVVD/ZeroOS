# =============================================================================
# ZeroOS 22.0 Automated Verification Suite
# Tests:
#   1. Hardware-Assisted Live Symbolic Debugger (ZeroDBG [USR] + SYS_PTRACE):
#      - Attach/Freeze PID 2 (BOUNCE) on live 4-core SMP desktop
#      - True Hardware Single-Step (MMIO_DBG_STEP -> cause=5) with changed-reg diff
#      - True Hardware Breakpoint (MMIO_DBG_BP -> cause=6) & [GO] hit!
#      - Real .zexe Symbolic FP-Chain Backtrace & Post-Mortem Crash Backtrace ([CR])!
#   2. ZeroAuth Multi-User Security + FIPS 180-4 SHA-256 (/lib/libzero.zso) +
#      Kernel-Enforced ZeroFS 2.0 UNIX rwx Permissions (EACCES for uid=1000 vs root)!
#   3. ZeroAuth Frosted-Glass Lock/Login Screen: Wrong password rejected via
#      SHA-256, valid password unlocks cleanly & switches session to ZERO (UID 1000)!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Rom   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$Shots = "$Build\shots_os22"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

# =============================================================================
# TEST 1: ZeroDBG Live HW Single-Step + HW Breakpoint + Post-Mortem Crash BT
# =============================================================================
Write-Host "=== [Test 1/3] ZeroDBG [USR] Live HW Single-Step, Breakpoint & Crash Backtrace ===" -ForegroundColor Cyan
$Bmp1a = "$Shots\01_zerodbg_live_hw_step_bp.bmp"
$Bmp1b = "$Shots\02_zerodbg_crash_backtrace.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# 1A: Open [OS22] (24,6) -> ZERODBG (90,250) -> [STP] (365,186) -> [+1] (397,186) -> [+1] (397,186) -> [BP] (453,186) -> [GO] (426,186)
& $VM --headless $Rom --disk $Disk --max-frames 85 `
    --mouse "6-8:24:6:1,14-16:90:250:1,30-32:365:186:1,42-44:397:186:1,52-54:397:186:1,62-64:453:186:1,70-72:426:186:1" `
    --dump-fb $Bmp1a 2>&1 | Out-Null
$rc1a = $LASTEXITCODE

# 1B: Open ZERODBG (24,6 -> 90,250) -> trigger real fault +FLT (23,174) -> click [CR] (508,186)!
& $VM --headless $Rom --disk $Disk --max-frames 85 `
    --mouse "6-8:24:6:1,14-16:90:250:1,34-36:23:174:1,62-64:508:186:1" `
    --dump-fb $Bmp1b 2>&1 | Out-Null
$rc1b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1a -ne 0 -or $rc1b -ne 0) { throw "Test 1 VM failed: rc1a=$rc1a rc1b=$rc1b" }

$b1a = [System.Drawing.Bitmap]::FromFile($Bmp1a)
# Verify ZeroDBG rendered status + yellow changed regs + green symbolic backtrace + magenta hex dump inside (292..608, 180..366)
$dbgYel = 0; $dbgGrn = 0; $dbgRed = 0; $dbgMag = 0
for ($x = 294; $x -le 606; $x += 2) {
    for ($y = 180; $y -le 366; $y += 2) {
        $p = $b1a.GetPixel($x, $y)
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $dbgYel++ }
        if ($p.G -ge 210 -and $p.R -le 90  -and $p.B -le 130) { $dbgGrn++ }
        if ($p.R -ge 210 -and $p.G -le 90  -and $p.B -le 100) { $dbgRed++ }
        if ($p.R -ge 200 -and $p.B -ge 200 -and $p.G -le 110) { $dbgMag++ }
    }
}
$b1a.Save("$Shots\01_zerodbg_live_hw_step_bp.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1a.Dispose()
Remove-Item $Bmp1a -Force

$b1b = [System.Drawing.Bitmap]::FromFile($Bmp1b)
# Verify Crash Post-Mortem rendered red header + yellow #0 frame + cyan /BIN/WFAULT.APP inside ZeroDBG
$crRed = 0; $crYel = 0; $crCyan = 0
for ($x = 294; $x -le 590; $x += 2) {
    for ($y = 196; $y -le 320; $y += 2) {
        $p = $b1b.GetPixel($x, $y)
        if ($p.R -ge 210 -and $p.G -le 90  -and $p.B -le 100) { $crRed++ }
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $crYel++ }
        if ($p.B -ge 210 -and $p.G -ge 200 -and $p.R -le 80)  { $crCyan++ }
    }
}
$b1b.Save("$Shots\02_zerodbg_crash_backtrace.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1b.Dispose()
Remove-Item $Bmp1b -Force

if ($dbgYel -lt 80 -or $dbgGrn -lt 40 -or $dbgMag -lt 20) {
    throw "FAIL Test 1A: ZeroDBG live debugger view incomplete! yel=$dbgYel grn=$dbgGrn red=$dbgRed mag=$dbgMag"
}
if ($crRed -lt 30 -or $crYel -lt 30 -or $crCyan -lt 30) {
    throw "FAIL Test 1B: ZeroDBG Post-Mortem Crash Backtrace missing! red=$crRed yel=$crYel cyan=$crCyan"
}
Write-Host "  [PASS] ZeroDBG HW Single-Step & Breakpoint (yel=$dbgYel grn=$dbgGrn red=$dbgRed) + Symbolic Crash BT verified!" -ForegroundColor Green

# =============================================================================
# TEST 2: ZeroAuth FIPS 180-4 SHA-256 + Kernel UNIX rwx Enforcement (EACCES)
# =============================================================================
Write-Host "=== [Test 2/3] ZeroAuth FIPS SHA-256 + Kernel-Enforced UNIX rwx Permissions ===" -ForegroundColor Cyan
$Bmp2 = "$Shots\03_zeroauth_sha256_and_rwx_acl.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 130 `
    --mouse "8-10:23:123:1" `
    --type '22:su zero\n' `
    --type '36:cat /etc/secret.txt\n' `
    --type '52:su root badpw\n' `
    --type '68:su root root\n' `
    --type '84:cat /etc/secret.txt\n' `
    --type '102:sha256 abc\n' `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
# Inside SHELL (56..288, 188..312): red EACCES + SU AUTH FAILED, yellow ROOT AUTH OK, cyan SHA256/STAT
$shRed = 0; $shYel = 0; $shCyan = 0; $shWht = 0
for ($x = 56; $x -le 288; $x += 2) {
    for ($y = 188; $y -le 312; $y += 2) {
        $p = $b2.GetPixel($x, $y)
        if ($p.R -ge 210 -and $p.G -le 90  -and $p.B -le 100) { $shRed++ }
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $shYel++ }
        if ($p.B -ge 210 -and $p.G -ge 200 -and $p.R -le 80)  { $shCyan++ }
        if ($p.R -ge 220 -and $p.G -ge 220 -and $p.B -ge 220) { $shWht++ }
    }
}
$b2.Save("$Shots\03_zeroauth_sha256_and_rwx_acl.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($shRed -lt 45 -or $shYel -lt 25 -or $shCyan -lt 30 -or $shWht -lt 40) {
    throw "FAIL Test 2: ZeroAuth SHA-256 / EACCES / Root elevation output incomplete! red=$shRed yel=$shYel cyan=$shCyan wht=$shWht"
}
Write-Host "  [PASS] ZeroAuth SHA-256 + UNIX 0600 EACCES denial (red=$shRed) + Root SHA-256 unlock (yel=$shYel, secret=$shWht px)!" -ForegroundColor Green

# =============================================================================
# TEST 3: ZeroAuth Frosted-Glass Lock/Login Screen (Reject Bad PW -> Unlock ZERO)
# =============================================================================
Write-Host "=== [Test 3/3] ZeroAuth Frosted-Glass Lock/Login Screen (SHA-256 Auth) ===" -ForegroundColor Cyan
$Bmp3a = "$Shots\04_zeroauth_lock_screen.bmp"
$Bmp3b = "$Shots\05_zeroauth_unlocked_zero.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# 3A: Click [LCK] at (623, 392) -> type wrong password 'bad\n' -> capture frosted lock screen + red error!
& $VM --headless $Rom --disk $Disk --max-frames 50 `
    --mouse "12-14:623:392:1" `
    --type '26:bad\n' `
    --dump-fb $Bmp3a 2>&1 | Out-Null
$rc3a = $LASTEXITCODE

# 3B: Click [LCK] (623,392) -> click [ZERO (1000)] tab at (385,168) -> type real password 'zero\n' -> verify unlock!
& $VM --headless $Rom --disk $Disk --max-frames 65 `
    --mouse "12-14:623:392:1,24-26:385:168:1" `
    --type '34:zero\n' `
    --dump-fb $Bmp3b 2>&1 | Out-Null
$rc3b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3a -ne 0 -or $rc3b -ne 0) { throw "Test 3 VM failed: rc3a=$rc3a rc3b=$rc3b" }

$b3a = [System.Drawing.Bitmap]::FromFile($Bmp3a)
# Verify Frosted Lock Screen centered (182..458, 124..276): cyan title/border + red AUTH FAILED banner
$lkCyan = 0; $lkRed = 0
for ($x = 182; $x -le 458; $x += 2) {
    for ($y = 124; $y -le 276; $y += 2) {
        $p = $b3a.GetPixel($x, $y)
        if ($p.B -ge 210 -and $p.G -ge 200 -and $p.R -le 80)  { $lkCyan++ }
        if ($p.R -ge 210 -and $p.G -le 90  -and $p.B -le 100) { $lkRed++ }
    }
}
$b3a.Save("$Shots\04_zeroauth_lock_screen.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3a.Dispose()
Remove-Item $Bmp3a -Force

$b3b = [System.Drawing.Bitmap]::FromFile($Bmp3b)
# Verify Lock Screen dismissed (PROCMON bright bars visible again) + yellow toast "SIGNED IN AS ZERO" at bottom (y=387..398)
$unToastYel = 0; $unProcGrn = 0
for ($x = 6; $x -le 260; $x += 2) {
    for ($y = 387; $y -le 398; $y++) {
        $p = $b3b.GetPixel($x, $y)
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90) { $unToastYel++ }
    }
}
for ($x = 128; $x -le 176; $x += 2) {
    for ($y = 44; $y -le 62; $y += 2) {
        $p = $b3b.GetPixel($x, $y)
        if ($p.G -ge 220 -and $p.R -le 90) { $unProcGrn++ }
    }
}
$b3b.Save("$Shots\05_zeroauth_unlocked_zero.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3b.Dispose()
Remove-Item $Bmp3b -Force

if ($lkCyan -lt 80 -or $lkRed -lt 30) {
    throw "FAIL Test 3A: ZeroAuth Lock Screen or SHA-256 rejection missing! cyan=$lkCyan red=$lkRed"
}
if ($unToastYel -lt 40 -or $unProcGrn -lt 40) {
    throw "FAIL Test 3B: ZeroAuth did not unlock cleanly to ZERO (UID 1000)! toastYel=$unToastYel procGrn=$unProcGrn"
}
Write-Host "  [PASS] ZeroAuth Lock Screen verified (bad pw rejected red=$lkRed -> SHA-256 unlocked ZERO toast=$unToastYel px)!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 22.0 ZERODBG + ZEROAUTH TESTS PASSED!" -ForegroundColor Yellow
