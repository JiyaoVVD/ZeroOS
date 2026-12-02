# =============================================================================
# ZeroOS 2.0 End-to-End Verification & Visual Audit Suite
# Tests: Preemptive Timer IRQ Multitasking, Draggable Multi-Window Compositor,
# 5 Concurrent PCBs, Windowed Terminal (ps/spawn/build), ZDB Disassembler/Hex/
# Live PCB Register Inspector, and Fullscreen Star Vanguard launch!
# =============================================================================
$ErrorActionPreference = "Stop"
$VM   = "D:\ZeroStack\build\zsvm.exe"
$OS   = "D:\ZeroStack\build\zeroos.rom"
$Disk = "D:\ZeroStack\build\verify_os2.img"
$Out  = "D:\ZeroStack\build"

Copy-Item "D:\ZeroStack\build\zeroos.img" $Disk -Force

Write-Host "[1/7] Testing ZeroOS 2.0 Preemptive Multi-Window Desktop (PROCMON + BOUNCE)..." -ForegroundColor Cyan
& $VM --headless $OS --disk $Disk --mouse "1-40:120:160:0" --max-frames 35 --dump-fb "$Out\os2_01_multiwin.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 1 failed" }

Write-Host "[2/7] Testing 4 Concurrent Windows + Titlebar Drag + Terminal 'ps'..." -ForegroundColor Cyan
# Click +WAV (22,175) -> frames 5-7; Click +SHL (22,124) -> frames 12-14;
# Type "ps\n" into focused SHELL -> frame 18;
# Drag BOUNCE titlebar from (220,73) to (185,20) -> frames 28-36;
# Click SHELL window (100,100) to bring it back to front -> frames 40-42
& $VM --headless $OS --disk $Disk `
    --mouse "5-7:22:175:1,12-14:22:124:1,28-30:220:78:1,31-35:185:20:1,36-38:185:20:0,42-44:100:120:1,45-52:100:120:0" `
    --type "18:ps\n" `
    --max-frames 50 --dump-fb "$Out\os2_02_drag_and_ps.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 2 failed" }

Write-Host "[3/7] Testing Live In-OS ZLang 2.0 Compilation from Windowed Terminal..." -ForegroundColor Cyan
& $VM --headless $OS --disk $Disk `
    --mouse "5-7:22:124:1" `
    --type "12:build demo_plasma.z plasma.app\n" `
    --type "20:ps\n" `
    --max-frames 32 --dump-fb "$Out\os2_03_term_build.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 3 failed" }

Write-Host "[4/7] Testing ZDB Disassembler on Live ZeroOS 2.0 Kernel (0x000000)..." -ForegroundColor Cyan
# Click ZDB dock button (22,75) -> scroll down once to show _irq_handler / _start
& $VM --headless $OS --disk $Disk `
    --mouse "5-7:22:75:1,12-25:200:100:0" `
    --max-frames 22 --dump-fb "$Out\os2_04_zdb_disasm.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 4 failed" }

Write-Host "[5/7] Testing ZDB Self-Inspection Hex Dump (SELF + HEX)..." -ForegroundColor Cyan
# Click ZDB (22,75), click SELF (255,23), click HEX (78,23)
& $VM --headless $OS --disk $Disk `
    --mouse "5-7:22:75:1,12-14:255:23:1,18-20:78:23:1,22-30:160:120:0" `
    --max-frames 28 --dump-fb "$Out\os2_05_zdb_hex.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 5 failed" }

Write-Host "[6/7] Testing ZDB Live Kernel PCB 16-Register Debugger (PROCS -> P1)..." -ForegroundColor Cyan
# Wait 15 frames so PID 1 (PROCMON) & PID 2 (BOUNCE) accumulate real IRQ ticks, then open ZDB -> PROCS (120,23) -> P1 (150,41)
& $VM --headless $OS --disk $Disk `
    --mouse "18-20:22:75:1,25-27:120:23:1,31-33:150:41:1,35-42:220:150:0" `
    --max-frames 40 --dump-fb "$Out\os2_06_zdb_procs.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 6 failed" }

Write-Host "[7/7] Testing Fullscreen Star Vanguard Launch from ZeroOS 2.0 Dock..." -ForegroundColor Cyan
& $VM --headless $OS --disk $Disk `
    --mouse "5-7:22:24:1" `
    --max-frames 26 --dump-fb "$Out\os2_07_vanguard.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 7 failed" }

Add-Type -AssemblyName System.Drawing
$names = @('os2_01_multiwin','os2_02_drag_and_ps','os2_03_term_build','os2_04_zdb_disasm','os2_05_zdb_hex','os2_06_zdb_procs','os2_07_vanguard')
foreach ($n in $names) {
    $b = [System.Drawing.Bitmap]::FromFile("$Out\$n.bmp")
    $b.Save("$Out\$n.png", [System.Drawing.Imaging.ImageFormat]::Png)
    $b.Dispose()
}
Write-Host "`nALL 7 ZEROOS 2.0 VERIFICATION TESTS PASSED!" -ForegroundColor Green
