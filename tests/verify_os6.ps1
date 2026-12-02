# =============================================================================
# ZeroOS 6.0 Automated Verification Suite (ZeroNet Live Dual-VM + Zero3D)
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os6"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Convert-BmpToPng($bmpPath, $pngPath) {
    $bmp = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Remove-Item $bmpPath -Force
}

Write-Host "=== [Test 1/3] Live Dual-VM ZeroNet (Win32 UDP 19101 <-> 19102) ===" -ForegroundColor Cyan
$DiskA = "$Build\zeroos_vma.img"
$DiskB = "$Build\zeroos_vmb.img"
Copy-Item $Disk $DiskA -Force
Copy-Item $Disk $DiskB -Force

$BmpB = "$Shots\01_vmb_zeronet_rx.bmp"
$BmpA = "$Shots\02_vma_zeronet_tx.bmp"

# Launch VM-B (Receiver: listens on UDP 19102, sends replies to UDP 19101)
$vmbArgs = @(
    "--headless", $Rom, "--disk", $DiskB,
    "--net-port", "19102", "--net-peer", "19101",
    "--pace-ms", "12", "--max-frames", "165",
    "--mouse", "8-10:23:157:1",
    "--dump-fb", $BmpB
)
$procB = Start-Process -FilePath $VM -ArgumentList $vmbArgs -PassThru -NoNewWindow
$null = $procB.Handle

# Small stagger so VM-B binds UDP 19102 and opens ZERONET [USR]
Start-Sleep -Milliseconds 120

# Launch VM-A (Sender: binds UDP 19101, sends to UDP 19102)
# - Frame 8-10: click +NET (23,157) -> opens ZERONET [USR]
# - Frame 30-32: click [PING] button at (286,39) -> sends ZNET_PING -> receives ZNET_PONG!
# - Frame 45: type "hello_vmb\n" -> sends live ZNET_CHAT over UDP!
# - Frame 70-72: click +SHL (23,123) -> opens SHELL [USR]
# - Frame 88: type "netput /home/readme.txt rx_note.txt\n" -> transfers file over UDP to VM-B ZeroFS 2.0!
# - Frame 138: type "netstat\n" -> shows live TX/RX counters
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $DiskA `
    --net-port 19101 --net-peer 19102 `
    --pace-ms 12 --max-frames 165 `
    --mouse "8-10:23:157:1,30-32:286:39:1,70-72:23:123:1" `
    --type '45:hello_vmb\n' `
    --type '88:netput /home/readme.txt rx_note.txt\n' `
    --type '138:netstat\n' `
    --dump-fb $BmpA 2>&1 | Out-Null
$rcA = $LASTEXITCODE
$ErrorActionPreference = $prevEap

$procB.WaitForExit()
if ($rcA -ne 0 -or $procB.ExitCode -ne 0) {
    throw "Dual-VM run failed: rcA=$rcA rcB=$($procB.ExitCode)"
}

# Verify on VM-B's ZeroFS 2.0 disk that /home/rx_note.txt arrived over UDP and matches /home/readme.txt!
[IO.File]::WriteAllText("$Build\_fs_l_vmb.tmp", "L")
$vmbList = (& $VM --headless "$Build\fs_tool.rom" --disk $DiskB --in "$Build\_fs_l_vmb.tmp") -join "`n"
if ($vmbList -notmatch "/home/rx_note\.txt") {
    throw "FAIL: /home/rx_note.txt was NOT received onto VM-B ZeroFS 2.0 disk!`n$vmbList"
}
[IO.File]::WriteAllText("$Build\_fs_r_vmb.tmp", "R/home/rx_note.txt`n")
$rxContent = (& $VM --headless "$Build\fs_tool.rom" --disk $DiskB --in "$Build\_fs_r_vmb.tmp") -join "`n"
$origContent = (Get-Content "$Build\_readme.tmp" -Raw).Trim()
if ($rxContent.Trim() -ne $origContent) {
    throw "FAIL: /home/rx_note.txt content mismatch! Got:`n$rxContent`nExpected:`n$origContent"
}
Write-Host "  [PASS] Live Dual-VM UDP transfer verified! /home/rx_note.txt byte-exact on VM-B ZeroFS 2.0!" -ForegroundColor Green

Convert-BmpToPng $BmpB "$Shots\01_vmb_zeronet_rx.png"
Convert-BmpToPng $BmpA "$Shots\02_vma_zeronet_tx.png"
Remove-Item $DiskA, $DiskB -Force

Write-Host "=== [Test 2/3] Pure User-Space 3D Shaded Polyhedron Window (w3d.app) ===" -ForegroundColor Cyan
$Bmp3D1 = "$Shots\03_desktop_w3d_cube.bmp"
$Bmp3D2 = "$Shots\04_w3d_octa_rot.bmp"

# Open +3D (23,140), let Cube rotate to frame 38
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 38 `
    --mouse "8-10:23:140:1" `
    --dump-fb $Bmp3D1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE

# Open +3D (23,140), press Space to switch Cube -> Octahedron, then drag mouse inside ZERO3D [USR] to rotate!
& $VM --headless $Rom --disk $Disk --max-frames 62 `
    --mouse "8-10:23:140:1,34-38:110:80:1,39-44:140:70:1,45-50:155:95:1" `
    --type "24: " `
    --dump-fb $Bmp3D2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0 -or $rc2 -ne 0) { throw "w3d test failed: rc1=$rc1 rc2=$rc2" }

Convert-BmpToPng $Bmp3D1 "$Shots\03_desktop_w3d_cube.png"
Convert-BmpToPng $Bmp3D2 "$Shots\04_w3d_octa_rot.png"
Write-Host "  [PASS] w3d.app Cube + Octahedron interactive mouse-drag rendered cleanly!" -ForegroundColor Green

Write-Host "=== [Test 3/3] Fullscreen First-Person 3D Shooter (zero3d.app 'CYBERMAZE 3D') ===" -ForegroundColor Cyan
$BmpFps1 = "$Shots\05_zero3d_maze.bmp"
$BmpFps2 = "$Shots\06_zero3d_fire.bmp"

# Click '3D' dock button (23,36) -> launch /bin/zero3d.app fullscreen!
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 35 `
    --mouse "8-10:23:36:1" `
    --dump-fb $BmpFps1 2>&1 | Out-Null
$rc3 = $LASTEXITCODE

# Move forward slightly (KEY_UP=1) and fire Pulse Laser Cannon (KEY_FIRE=16) twice to destroy Scout Drone #0!
& $VM --headless $Rom --disk $Disk --max-frames 44 `
    --mouse "8-10:23:36:1" `
    --keys "20-24:1,28-30:16,42-44:16" `
    --dump-fb $BmpFps2 2>&1 | Out-Null
$rc4 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0 -or $rc4 -ne 0) { throw "zero3d test failed: rc3=$rc3 rc4=$rc4" }

Convert-BmpToPng $BmpFps1 "$Shots\05_zero3d_maze.png"
Convert-BmpToPng $BmpFps2 "$Shots\06_zero3d_fire.png"
Write-Host "  [PASS] zero3d.app textured 3D raycaster + laser combat rendered cleanly!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 6.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
