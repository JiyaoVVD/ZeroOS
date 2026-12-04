# =============================================================================
# ZeroOS 18.0 Automated Verification Suite
# Tests:
#   1. Graphical Settings Center (SETTINGS [USR]): Live Preview Matrix Green +
#      Retro Horizon + Autostart SHELL Checkbox -> [SAVE] persists /home/sys.cfg
#      and /home/init.sh to ZeroFS 2.0!
#   2. True Cold Reboot Persistence: Fresh VM boot on modified disk with ZERO
#      user input automatically loads Matrix Green + Horizon + spawns SHELL!
#   3. Shell 'theme 2 1' Live Switch: Switches & persists Synthwave Purple +
#      Matrix Dots wallpaper from User-Space Shell!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os18"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

$TestDisk = "$Shots\_disk_os18.img"
Copy-Item $Disk $TestDisk -Force

function Read-ZeroFS($diskPath, $fsPath) {
    $cmd = "$Shots\_fs_r.tmp"
    [IO.File]::WriteAllText($cmd, "R$fsPath`n")
    $out = (& $VM --headless "$Build\fs_tool.rom" --disk $diskPath --in $cmd) -join "`n"
    Remove-Item $cmd -Force
    return $out
}

Write-Host "=== [Test 1/3] Settings [USR] Live Theme + Horizon + /home/init.sh Persistence ===" -ForegroundColor Cyan
$Bmp1 = "$Shots\01_settings_matrix_horizon.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# [OS18] (24,6) -> SETTINGS (90,214) -> MATRIX GREEN (443,225) -> HORIZON (458,264) -> [x] SHELL (536,298) -> [SAVE] (552,186)
& $VM --headless $Rom --disk $TestDisk --max-frames 75 `
    --mouse "6-8:24:6:1" `
    --mouse "14-16:90:214:1" `
    --mouse "28-30:443:225:1" `
    --mouse "36-38:458:264:1" `
    --mouse "44-46:536:298:1" `
    --mouse "52-54:552:186:1" `
    --dump-fb $Bmp1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM exited with code $rc1" }

$b1 = [System.Drawing.Bitmap]::FromFile($Bmp1)
$greenBg = 0
for ($x = 310; $x -le 450; $x += 4) {
    for ($y = 24; $y -le 140; $y += 4) {
        $px = $b1.GetPixel($x, $y)
        if ($px.G -gt ($px.R + 12) -and $px.G -gt ($px.B + 6)) { $greenBg++ }
    }
}
$b1.Save("$Shots\01_settings_matrix_horizon.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $Bmp1 -Force

$cfgTxt  = Read-ZeroFS $TestDisk "/home/sys.cfg"
$initTxt = Read-ZeroFS $TestDisk "/home/init.sh"
if ($greenBg -lt 500) { throw "FAIL: Desktop did not switch to Matrix Green! greenBg=$greenBg" }
if ($cfgTxt -notmatch "theme=1" -or $cfgTxt -notmatch "grid=2") {
    throw "FAIL: /home/sys.cfg missing theme=1 / grid=2!`n$cfgTxt"
}
if ($initTxt -notmatch "spawn procmon" -or $initTxt -notmatch "spawn bounce" -or $initTxt -notmatch "spawn shell") {
    throw "FAIL: /home/init.sh missing expected autostart entries!`n$initTxt"
}
Write-Host "  [PASS] Settings live-previewed Matrix Green (greenBg=$greenBg) & persisted /home/sys.cfg + /home/init.sh!" -ForegroundColor Green

Write-Host "=== [Test 2/3] True Cold Reboot Persistence (Matrix Green + Horizon + Autostart SHELL) ===" -ForegroundColor Cyan
$Bmp2 = "$Shots\02_cold_reboot_matrix_autostart.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# ZERO mouse/keyboard input — pure cold boot from persistent ZeroFS 2.0!
& $VM --headless $Rom --disk $TestDisk --max-frames 35 `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
$greenBg2 = 0
for ($x = 310; $x -le 450; $x += 4) {
    for ($y = 24; $y -le 140; $y += 4) {
        $px = $b2.GetPixel($x, $y)
        if ($px.G -gt ($px.R + 12) -and $px.G -gt ($px.B + 6)) { $greenBg2++ }
    }
}
$horizLine = 0
for ($x = 320; $x -le 610; $x += 4) {
    $px = $b2.GetPixel($x, 204)
    if ($px.G -ge 150) { $horizLine++ }
}
# Verify SHELL [USR] auto-spawned at (52, 174, 240, 140): check its bright green titlebar accent & terminal text!
$shellTextPx = 0
for ($x = 56; $x -le 270; $x += 2) {
    for ($y = 188; $y -le 260; $y += 2) {
        $px = $b2.GetPixel($x, $y)
        if (($px.G -ge 200 -and $px.R -le 100) -or ($px.B -ge 200 -and $px.G -ge 200)) { $shellTextPx++ }
    }
}
$b2.Save("$Shots\02_cold_reboot_matrix_autostart.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($greenBg2 -lt 500) { throw "FAIL: Cold reboot did not restore Matrix Green! greenBg2=$greenBg2" }
if ($horizLine -lt 40) { throw "FAIL: Cold reboot did not draw Retro Horizon line! horizLine=$horizLine" }
if ($shellTextPx -lt 35) { throw "FAIL: /home/init.sh did not autostart SHELL [USR]! shellTextPx=$shellTextPx" }
Write-Host "  [PASS] Cold reboot restored Matrix Green (px=$greenBg2), Horizon (px=$horizLine), & autostarted SHELL (px=$shellTextPx)!" -ForegroundColor Green

Write-Host "=== [Test 3/3] Shell 'theme 2 1' Live Switch -> Synthwave Purple + Matrix Dots ===" -ForegroundColor Cyan
$Bmp3 = "$Shots\03_synthwave_purple_dots.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click auto-spawned SHELL [USR] (120, 220) -> type 'theme 2 1\n' -> instant Synthwave Purple + Dots!
& $VM --headless $Rom --disk $TestDisk --max-frames 58 `
    --mouse "14-16:120:220:1" `
    --type '24:theme 2 1\n' `
    --dump-fb $Bmp3 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 VM exited with code $rc3" }

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3)
$purpleBg = 0
for ($x = 310; $x -le 450; $x += 4) {
    for ($y = 24; $y -le 140; $y += 4) {
        $px = $b3.GetPixel($x, $y)
        if ($px.R -gt ($px.G + 15) -and $px.B -gt ($px.G + 20)) { $purpleBg++ }
    }
}
$b3.Save("$Shots\03_synthwave_purple_dots.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3 -Force

$cfgTxt3 = Read-ZeroFS $TestDisk "/home/sys.cfg"
Remove-Item $TestDisk -Force
if ($purpleBg -lt 500) { throw "FAIL: Shell 'theme 2 1' did not switch to Synthwave Purple! purpleBg=$purpleBg" }
if ($cfgTxt3 -notmatch "theme=2" -or $cfgTxt3 -notmatch "grid=1") {
    throw "FAIL: /home/sys.cfg did not persist theme=2 / grid=1!`n$cfgTxt3"
}
Write-Host "  [PASS] Shell 'theme 2 1' switched to Synthwave Purple + Dots (purpleBg=$purpleBg) & persisted /home/sys.cfg!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 18.0 CUSTOMIZABLE DESKTOP TESTS PASSED!" -ForegroundColor Yellow
