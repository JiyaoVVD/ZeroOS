# =============================================================================
# ZeroOS 3.5 End-to-End Verification:
#   - Direction C: zld Linker + .zexe + DCE + ZDB Symbolic Disassembly
#   - Direction A: Hardware W^X (.text RO PTE_W=0), User Window Events, Microkernel IPC
# =============================================================================
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$Shots = "$Build\shots_os35"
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

Write-Host "=== [Test 1/5] Interactive User-Space Paint + Cross-Process IPC Bus ===" -ForegroundColor Cyan
# Click +PNT (23,141 -> x=64,y=24 w=152,h=100; client y=35..134), click +IPC (23,158 -> x=156,y=72),
# then click Paint client area & drag neon strokes + switch color swatch!
& $VM --headless $ROM --disk $Disk --max-frames 80 `
    --mouse "8-10:23:141:1,18-20:23:158:1,30-31:86:40:1,36-38:85:60:1,39-41:105:75:1,42-44:125:95:1,45-47:140:110:1,54-56:102:40:1,60-62:140:60:1,63-65:120:85:1,66-68:95:105:1" `
    --dump-fb "$Shots\01_paint_and_ipc.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 1 failed!" }
Convert-BmpToPng "$Shots\01_paint_and_ipc.bmp" "$Shots\01_paint_and_ipc.png"

Write-Host "=== [Test 2/5] Hardware W^X Protection Fault (User writes own RO .text 0x080000!) ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$wxLog = & $VM --headless $ROM --disk $Disk --max-frames 95 `
    --mouse "8-10:23:124:1" `
    --type "18:spawn wx\n" `
    --dump-fb "$Shots\02_wx_fault_survival.bmp" 2>&1 | ForEach-Object { "$_" }
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 failed (exit=$rc2): $wxLog" }
Write-Host "  W^X Fault Log: $($wxLog -join ' ')" -ForegroundColor Yellow
if (($wxLog -join "`n") -notmatch "MMU ISOLATION: FAULT PID \d+ @0x080000 KILLED!") {
    throw "Expected W^X fault on 0x080000, got: $wxLog"
}
Convert-BmpToPng "$Shots\02_wx_fault_survival.bmp" "$Shots\02_wx_fault_survival.png"
Write-Host "  [PASS] Hardware W^X blocked write to own RO .text 0x080000 — OS & other windows survived!" -ForegroundColor Green

Write-Host "=== [Test 3/5] ZDB 3.5 Symbolic Disassembly (.zexe Function Symbols & CALL names) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 35 `
    --mouse "12-14:23:75:1" `
    --dump-fb "$Shots\03_zdb_sym_disasm.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 3 failed!" }
Convert-BmpToPng "$Shots\03_zdb_sym_disasm.bmp" "$Shots\03_zdb_sym_disasm.png"

Write-Host "=== [Test 4/5] ZDB 3.5 Hardware MMU W^X Page Table View ([V-U] TEXT vs [VWU] DATA) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 45 `
    --mouse "12-14:23:75:1,25-27:150:23:1" `
    --dump-fb "$Shots\04_zdb_mmu_wx.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 4 failed!" }
Convert-BmpToPng "$Shots\04_zdb_mmu_wx.bmp" "$Shots\04_zdb_mmu_wx.png"

Write-Host "=== [Test 5/5] Shell-to-User-Space IPC Messaging (send * hello_mmu) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 75 `
    --mouse "8-10:23:158:1,18-20:23:124:1" `
    --type "32:send * hello_mmu\n" `
    --dump-fb "$Shots\05_ipc_shell_send.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 5 failed!" }
Convert-BmpToPng "$Shots\05_ipc_shell_send.bmp" "$Shots\05_ipc_shell_send.png"

Write-Host "`nALL 5 ZEROOS 3.5 VERIFICATION TESTS PASSED! Screenshots in $Shots" -ForegroundColor Green
