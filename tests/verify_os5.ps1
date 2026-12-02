# =============================================================================
# ZeroOS 5.0 Dual-Core SMP Pure User-Space Microkernel Verification Suite
# Tests:
#   1. Dual-Core SMP boot: Core 0 Compositor + Core 1 Pure User-Space PROCMON & BOUNCE
#   2. Pure User-Space SHELL [USR] (PRIV_USER W^X on Core 1): ps + cd + stat
#   3. In-OS Self-Hosted .zexe Build Loop: /sys/zsc3.tool -> /sys/zld.tool inside ZeroOS!
#   4. Core 1 Hardware W^X Fault Isolation Survival (@0x080000) under Dual-Core SMP
#   5. Dual-Core SMP Interactive User-Space Paint + Cross-Process IPC Bus
# =============================================================================
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$Shots = "$Build\shots_os5"
$VM    = "$Build\zsvm.exe"
$ROM   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$TmpDisk = "$Build\zeroos_test5.img"

New-Item -ItemType Directory -Path $Shots -Force | Out-Null
Add-Type -AssemblyName System.Drawing

function Convert-BmpToPng($bmpPath, $pngPath) {
    $img = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $img.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $img.Dispose()
    Remove-Item $bmpPath -Force
}

Write-Host "=== [Test 1/5] ZeroOS 5.0 Dual-Core SMP Desktop (PROCMON [USR] C0+C1 + BOUNCE [USR]) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 45 --dump-fb "$Shots\01_smp_pure_userspace.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 1 failed!" }
Convert-BmpToPng "$Shots\01_smp_pure_userspace.bmp" "$Shots\01_smp_pure_userspace.png"

Write-Host "=== [Test 2/5] Pure User-Space SHELL [USR] on Core 1 (ps + cd /bin + stat wshell.app) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 95 `
    --mouse "8-10:23:124:1" `
    --type "22:ps\n" `
    --type "44:cd /bin\n" `
    --type "64:stat wshell.app\n" `
    --dump-fb "$Shots\02_usr_shell_ps_zfs2.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 2 failed!" }
Convert-BmpToPng "$Shots\02_usr_shell_ps_zfs2.bmp" "$Shots\02_usr_shell_ps_zfs2.png"

Write-Host "=== [Test 3/5] In-OS Self-Hosted .zexe Build (/sys/zsc3.tool -> /sys/zld.tool) from User-Space Shell! ===" -ForegroundColor Cyan
Copy-Item $Disk $TmpDisk -Force
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
$bldLog = & $VM --headless $ROM --disk $TmpDisk --max-frames 120 `
    --mouse "8-10:23:124:1" `
    --type "22:build /src/demo_bounce.z /bin/myb.app\n" `
    --type "85:stat /bin/myb.app\n" `
    --dump-fb "$Shots\03_inos_zld_selfbuild.bmp" 2>&1 | ForEach-Object { "$_" }
$rc3 = $LASTEXITCODE; $ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 failed (exit=$rc3): $bldLog" }
Write-Host "  In-OS zld.tool Log: $($bldLog -join ' ')" -ForegroundColor Yellow
if (($bldLog -join "`n") -notmatch "\[zld\] DCE \d+/\d+ funcs") {
    throw "Expected in-OS zld.tool DCE log, got: $bldLog"
}
Convert-BmpToPng "$Shots\03_inos_zld_selfbuild.bmp" "$Shots\03_inos_zld_selfbuild.png"
Write-Host "  [PASS] In-OS zsc3.tool + zld.tool compiled & DCE-linked a live .zexe inside ZeroOS 5.0!" -ForegroundColor Green

Write-Host "=== [Test 4/5] Dual-Core SMP W^X Fault Isolation (@0x080000 on Core 1) ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
$wxLog = & $VM --headless $ROM --disk $Disk --max-frames 95 `
    --mouse "8-10:23:124:1" `
    --type "22:spawn wx\n" `
    --dump-fb "$Shots\04_smp_wx_fault_survival.bmp" 2>&1 | ForEach-Object { "$_" }
$rc4 = $LASTEXITCODE; $ErrorActionPreference = $prevEap
if ($rc4 -ne 0) { throw "Test 4 failed (exit=$rc4): $wxLog" }
Write-Host "  SMP W^X Fault Log: $($wxLog -join ' ')" -ForegroundColor Yellow
if (($wxLog -join "`n") -notmatch "MMU ISOLATION: FAULT PID \d+ @0x080000 KILLED!") {
    throw "Expected SMP W^X fault on 0x080000, got: $wxLog"
}
Convert-BmpToPng "$Shots\04_smp_wx_fault_survival.bmp" "$Shots\04_smp_wx_fault_survival.png"
Write-Host "  [PASS] Core 1 trapped W^X fault on 0x080000 — Core 0 + all other User Apps survived!" -ForegroundColor Green

Write-Host "=== [Test 5/5] Dual-Core SMP User-Space Paint + Cross-Process IPC Bus ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 80 `
    --mouse "8-10:23:141:1,18-20:23:158:1,30-31:86:40:1,36-38:85:60:1,39-41:105:75:1,42-44:125:95:1,45-47:140:110:1,54-56:102:40:1,60-62:140:60:1,63-65:120:85:1,66-68:95:105:1" `
    --dump-fb "$Shots\05_smp_paint_ipc.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 5 failed!" }
Convert-BmpToPng "$Shots\05_smp_paint_ipc.bmp" "$Shots\05_smp_paint_ipc.png"

Remove-Item $TmpDisk -Force -ErrorAction SilentlyContinue
Write-Host "`nALL 5 ZEROOS 5.0 DUAL-CORE SMP VERIFICATION TESTS PASSED! Screenshots in $Shots" -ForegroundColor Green
