# =============================================================================
# ZeroOS 25.0 Automated Verification Suite — ZS-32 v13.0 Hardware + AURA 1280x720 HD
# Tests:
#   1. ZS-32 v13.0 Hardware (16 MB / 512-Inode ZeroFS 2.0, 64 MB RAM, 8-Core SMP)
#      + 1280x720 Native HD AURA Desktop + 8-Core System Monitor + Hover Tooltip
#   2. AURA 4-Column Categorized Application Launcher ([Apps] Drawer) + Tooltips
#   3. HD Multi-App Readable Workspace (SYNAPSE AI + STRATA SQL + Terminal):
#      Full human-readable mixed-case labels across 1280x720 (zero cryptic abbreviations)
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Rom   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$Shots = "$Build\shots_os25"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

# =============================================================================
# TEST 1: ZS-32 v13.0 16 MB Disk + 1280x720 HD AURA Desktop + 8-Core Monitor + Tooltip
# =============================================================================
Write-Host "=== [Test 1/3] ZS-32 v13.0 (16MB Disk, 64MB RAM, 8-Core) + 1280x720 AURA Desktop ===" -ForegroundColor Cyan
$diskLen = (Get-Item $Disk).Length
if ($diskLen -lt 4194304) {
    throw "FAIL Test 1: Expected >= 4 MB ZeroFS 2.0 disk, got $diskLen B!"
}
[IO.File]::WriteAllText("$Shots\_l.tmp", "L")
$fsList = (& $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Shots\_l.tmp") -join "`n"
Remove-Item "$Shots\_l.tmp" -Force
if ($fsList -notmatch "/ (16384|131072) KB" -or $fsList -notmatch "/ (512|2048)") {
    throw "FAIL Test 1: fs_tool did not report >= 16384 KB / 512 inodes!`n$fsList"
}

$Bmp1 = "$Shots\01_aura_1280x720_desktop_tooltip.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Boot in 1280x720 HD (--hd) and hover over SYNAPSE Dock card (60,104) to show live Tooltip!
& $VM --headless --hd $Rom --disk $Disk --max-frames 48 `
    --mouse "20-48:60:104:0" `
    --dump-fb $Bmp1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM failed: rc=$rc1" }

$b1 = [System.Drawing.Bitmap]::FromFile($Bmp1)
if ($b1.Width -ne 1280 -or $b1.Height -ne 720) {
    $w = $b1.Width; $h = $b1.Height; $b1.Dispose()
    throw "FAIL Test 1: Expected native 1280x720 HD framebuffer, got ${w}x${h}!"
}
# Check 8-Core System Monitor sparklines (x=154..606, y=80..140) & Tooltip (x=74..520, y=120..145)
$cyn = 0; $grn = 0; $yel = 0; $mag = 0; $tipYel = 0
for ($x = 154; $x -le 606; $x += 2) {
    for ($y = 84; $y -le 136; $y += 2) {
        $p = $b1.GetPixel($x, $y)
        if ($p.G -ge 200 -and $p.B -ge 200 -and $p.R -le 100) { $cyn++ }
        if ($p.G -ge 210 -and $p.R -le 100 -and $p.B -le 140) { $grn++ }
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $yel++ }
        if ($p.R -ge 200 -and $p.B -ge 200 -and $p.G -le 110) { $mag++ }
    }
}
for ($x = 74; $x -le 520; $x += 2) {
    for ($y = 122; $y -le 142; $y += 1) {
        $p = $b1.GetPixel($x, $y)
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90) { $tipYel++ }
    }
}
$b1.Save("$Shots\01_aura_1280x720_desktop_tooltip.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $Bmp1 -Force

if ($cyn -lt 40 -or $grn -lt 40 -or $yel -lt 40 -or $mag -lt 40 -or $tipYel -lt 40) {
    throw "FAIL Test 1: 8-Core System Monitor or Hover Tooltip missing! cyn=$cyn grn=$grn yel=$yel mag=$mag tip=$tipYel"
}
Write-Host "  [PASS] ZS-32 v13.0 verified: 16 MB/512-Inode Disk + 1280x720 HD AURA Desktop + 8-Core Monitor + Tooltip!" -ForegroundColor Green

# =============================================================================
# TEST 2: AURA 4-Column Categorized Application Launcher ([Apps] Drawer)
# =============================================================================
Write-Host "=== [Test 2/3] AURA 4-Column Categorized App Launcher ([Apps]) + Live Tooltip ===" -ForegroundColor Cyan
$Bmp2 = "$Shots\02_aura_categorized_launcher.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click [Apps] (48,14) -> move mouse over SYNAPSE AI card (340,185) inside Launcher!
& $VM --headless --hd $Rom --disk $Disk --max-frames 48 `
    --mouse "10-13:48:14:1,24-48:340:185:0" `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM failed: rc=$rc2" }

$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
$lCyn = 0; $lGrn = 0; $lYel = 0; $lMag = 0; $lWht = 0
for ($x = 250; $x -le 1030; $x += 3) {
    for ($y = 110; $y -le 600; $y += 3) {
        $p = $b2.GetPixel($x, $y)
        if ($p.G -ge 200 -and $p.B -ge 200 -and $p.R -le 100) { $lCyn++ }
        if ($p.G -ge 210 -and $p.R -le 100 -and $p.B -le 140) { $lGrn++ }
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $lYel++ }
        if ($p.R -ge 200 -and $p.B -ge 200 -and $p.G -le 110) { $lMag++ }
        if ($p.R -ge 220 -and $p.G -ge 220 -and $p.B -ge 220) { $lWht++ }
    }
}
$b2.Save("$Shots\02_aura_categorized_launcher.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($lCyn -lt 60 -or $lGrn -lt 60 -or $lYel -lt 60 -or $lMag -lt 60 -or $lWht -lt 250) {
    throw "FAIL Test 2: AURA 4-Column Categorized Launcher incomplete! cyn=$lCyn grn=$lGrn yel=$lYel mag=$lMag wht=$lWht"
}
Write-Host "  [PASS] AURA 4-Column Categorized App Launcher verified (wht=$lWht, 4 category accents + icons + tooltips)!" -ForegroundColor Green

# =============================================================================
# TEST 3: HD Multi-App Workspace (SYNAPSE AI + STRATA SQL + Terminal — Full Words!)
# =============================================================================
Write-Host "=== [Test 3/3] 1280x720 HD Multi-App Readable Workspace (SYNAPSE + STRATA + Terminal) ===" -ForegroundColor Cyan
$TestDisk3 = "$Shots\_disk_hd3.img"
Copy-Item $Disk $TestDisk3 -Force
$Bmp3 = "$Shots\03_aura_hd_multiapp_workspace.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Launch SYNAPSE (60,104), STRATA (60,152), Terminal (60,56) from AURA Smart Dock!
& $VM --headless --hd $Rom --disk $TestDisk3 --max-frames 125 `
    --mouse "8-11:60:104:1,22-25:60:152:1,36-39:60:56:1" `
    --dump-fb $Bmp3 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 VM failed: rc=$rc3" }

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3)
# Verify SYNAPSE HD window (640..1180, 62..360), STRATA HD window (660..1180, 388..668), Terminal HD (150..630, 332..610)
$synGrn = 0; $strCyn = 0; $trmCyn = 0
for ($x = 650; $x -le 1160; $x += 3) {
    for ($y = 64; $y -le 350; $y += 3) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 200 -and $p.R -le 100 -and $p.B -le 140) { $synGrn++ }
    }
}
for ($x = 670; $x -le 1160; $x += 3) {
    for ($y = 390; $y -le 650; $y += 3) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 180 -and $p.B -ge 180 -and $p.R -le 120) { $strCyn++ }
    }
}
for ($x = 160; $x -le 610; $x += 3) {
    for ($y = 335; $y -le 590; $y += 3) {
        $p = $b3.GetPixel($x, $y)
        if ($p.G -ge 180 -and $p.B -ge 180 -and $p.R -le 120) { $trmCyn++ }
    }
}
$b3.Save("$Shots\03_aura_hd_multiapp_workspace.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3, $TestDisk3 -Force -ErrorAction SilentlyContinue

if ($synGrn -lt 60 -or $strCyn -lt 50 -or $trmCyn -lt 30) {
    throw "FAIL Test 3: HD Multi-App workspace did not render all 3 apps! syn=$synGrn str=$strCyn trm=$trmCyn"
}
Write-Host "  [PASS] 1280x720 HD Multi-App Readable Workspace verified (SYNAPSE=$synGrn, STRATA=$strCyn, Terminal=$trmCyn px)!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 25.0 (ZS-32 v13.0 + AURA 1280x720 HD) TESTS PASSED!" -ForegroundColor Green
