# =============================================================================
# ZeroOS 4.0 End-to-End Verification (Direction B: ZeroFS 2.0 Hierarchical Inode FS)
# =============================================================================
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$Shots = "$Build\shots_os4"
$VM    = "$Build\zsvm.exe"
$ROM   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$TmpDisk = "$Build\zeroos_test4.img"

New-Item -ItemType Directory -Path $Shots -Force | Out-Null
Add-Type -AssemblyName System.Drawing

function Convert-BmpToPng($bmpPath, $pngPath) {
    $img = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $img.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $img.Dispose()
    Remove-Item $bmpPath -Force
}

Write-Host "=== [Test 1/4] ZeroFS 2.0 Shell Root Listing + cd /home + cat readme.txt ===" -ForegroundColor Cyan
Copy-Item $Disk $TmpDisk -Force
& $VM --headless $ROM --disk $TmpDisk --max-frames 95 `
    --mouse "8-10:23:124:1" `
    --type "20:ls\n" `
    --type "40:cd /home\n" `
    --type "58:cat readme.txt\n" `
    --dump-fb "$Shots\01_zfs2_shell_tree.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 1 failed!" }
Convert-BmpToPng "$Shots\01_zfs2_shell_tree.bmp" "$Shots\01_zfs2_shell_tree.png"

Write-Host "=== [Test 2/4] ZeroFS 2.0 Live mkdir + cp + cd + pwd + stat + df ===" -ForegroundColor Cyan
Copy-Item $Disk $TmpDisk -Force
& $VM --headless $ROM --disk $TmpDisk --max-frames 130 `
    --mouse "8-10:23:124:1" `
    --type "20:mkdir /home/lab\n" `
    --type "40:cp /home/readme.txt /home/lab/n.txt\n" `
    --type "64:cd /home/lab\n" `
    --type "80:pwd\n" `
    --type "94:stat n.txt\n" `
    --type "108:df\n" `
    --dump-fb "$Shots\02_zfs2_mkdir_cp_stat.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 2 failed!" }
Convert-BmpToPng "$Shots\02_zfs2_mkdir_cp_stat.bmp" "$Shots\02_zfs2_mkdir_cp_stat.png"

Write-Host "=== [Test 3/4] SysMon 4.0 (8MB RAM + ZeroFS 2.0 2048-Block Bitmap & Inode Tree) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 35 `
    --mouse "12-14:23:92:1" `
    --dump-fb "$Shots\03_sysmon_zfs2.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 3 failed!" }
Convert-BmpToPng "$Shots\03_sysmon_zfs2.bmp" "$Shots\03_sysmon_zfs2.png"

Write-Host "=== [Test 4/4] Star Vanguard (.zexe + Indirect Blocks + /assets/*.zspr on ZeroFS 2.0) ===" -ForegroundColor Cyan
& $VM --headless $ROM --disk $Disk --max-frames 50 `
    --mouse "10-12:23:24:1" `
    --keys "24-26:32" `
    --dump-fb "$Shots\04_vanguard_zfs2.bmp"
if ($LASTEXITCODE -ne 0) { throw "Test 4 failed!" }
Convert-BmpToPng "$Shots\04_vanguard_zfs2.bmp" "$Shots\04_vanguard_zfs2.png"

Remove-Item $TmpDisk -Force -ErrorAction SilentlyContinue
Write-Host "`nALL 4 ZEROOS 4.0 ZEROFS 2.0 TESTS PASSED! Screenshots in $Shots" -ForegroundColor Green
