# =============================================================================
# ZeroOS 3.0 End-to-End Hardware MMU, Multi-User VA Isolation & Fault Survival Test
# =============================================================================
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$Shots = "$Build\shots_os3"
$VM    = "$Build\zsvm.exe"
$ROM   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"

New-Item -ItemType Directory -Path $Shots -Force | Out-Null
Add-Type -AssemblyName System.Drawing

function Convert-BmpToPng($bmpPath, $pngPath) {
    $img = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $img.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $img.Dispose()
    Remove-Item $bmpPath -Force
}

Write-Host "=== [Test 1/6] ZeroOS 3.0 Desktop (PROCMON KRN + WBOUNCE USR MMU) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 35 --dump-fb "$Shots\01_desktop_mmu.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 1 failed!" }
Convert-BmpToPng "$Shots\01_desktop_mmu.bmp" "$Shots\01_desktop_mmu.png"

Write-Host "=== [Test 2/6] Dual Same-VA User Processes (2x WBOUNCE @ VA 0x080000) + SHELL ps ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 75 `
    --mouse "10-12:23:141:1,22-24:23:124:1" `
    --type "36:ps\n" `
    --dump-fb "$Shots\02_multi_user_va.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 2 failed!" }
Convert-BmpToPng "$Shots\02_multi_user_va.bmp" "$Shots\02_multi_user_va.png"

Write-Host "=== [Test 3/6] Hardware Page Fault Isolation Survival (WFAULT attacks 0x00000000!) ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$faultLog = & $VM --headless $ROM --disk $Disk --max-frames 80 `
    --mouse "8-10:23:158:1,18-20:23:175:1" `
    --dump-fb "$Shots\03_fault_survival.bmp" 2>&1 | ForEach-Object { "$_" }
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 failed (exit=$rc3): $faultLog" }
Write-Host "  Kernel Fault Log: $($faultLog -join ' ')" -ForegroundColor Yellow
if (($faultLog -join "`n") -notmatch "MMU ISOLATION: FAULT PID \d+ @0x000000 KILLED!") {
    throw "Expected hardware page fault isolation log, got: $faultLog"
}
Convert-BmpToPng "$Shots\03_fault_survival.bmp" "$Shots\03_fault_survival.png"
Write-Host "  [PASS] Hardware Page Fault trapped & isolated — Kernel + other User Apps survived!" -ForegroundColor Green

Write-Host "=== [Test 4/6] ZDB 3.0 Hardware 4KB Page Table Inspector ([MMU] View on PID 2 USR) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 45 `
    --mouse "15-17:23:75:1,28-30:150:23:1" `
    --dump-fb "$Shots\04_zdb_mmu.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 4 failed!" }
Convert-BmpToPng "$Shots\04_zdb_mmu.bmp" "$Shots\04_zdb_mmu.png"

Write-Host "=== [Test 5/6] ZDB 3.0 Live User Process PCB & 16-Register Inspector ([PROCS] View) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 45 `
    --mouse "15-17:23:75:1,28-30:110:23:1" `
    --dump-fb "$Shots\05_zdb_procs.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 5 failed!" }
Convert-BmpToPng "$Shots\05_zdb_procs.bmp" "$Shots\05_zdb_procs.png"

Write-Host "=== [Test 6/6] SysMon 3.0 (8MB RAM + 4x1MB User Arenas + ZeroFS) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 35 `
    --mouse "12-14:23:92:1" `
    --dump-fb "$Shots\06_sysmon_8mb.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 6 failed!" }
Convert-BmpToPng "$Shots\06_sysmon_8mb.bmp" "$Shots\06_sysmon_8mb.png"

Write-Host "`nALL 6 ZEROOS 3.0 MMU VERIFICATION TESTS PASSED! Screenshots in $Shots" -ForegroundColor Green
