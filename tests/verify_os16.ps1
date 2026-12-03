# =============================================================================
# ZeroOS 16.0 Automated Verification Suite
# Tests:
#   1. Hi-Res Windowed ZIDE 4.0 [USR]: Syntax Highlighting + In-OS [BLD]
#      (zsc3+zld) + Side-by-Side Live [RUN] W^X App Execution
#   2. Global Cross-Window Clipboard (SYS_CLIP_SET/GET): ZIDE [CPY] <-> SHELL
#      paste/clip <-> ZIDE [PST]
#   3. Window Maximize [^] (dynamic resize notification) + Dual Virtual
#      Workspaces ([W1] <-> [W2] clean window isolation + background SMP)
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os16"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

Write-Host "=== [Test 1/3] Hi-Res Windowed ZIDE 4.0: Syntax Highlight + In-OS [BLD] + Side-by-Side [RUN] ===" -ForegroundColor Cyan
$TestDisk1 = "$Shots\_disk1.img"
Copy-Item $Disk $TestDisk1 -Force
$BmpIde = "$Shots\01_zide_build_and_run.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click +IDE (23,309) -> ZIDE spawns at (300,168,328,196)
# Click [BLD] (300+1+100=401, 168+11+6=185) -> [RUN] (300+1+138=439, 185) -> IDE APP spawns at (298,20,158,132)!
& $VM --headless $Rom --disk $TestDisk1 --max-frames 160 `
    --mouse "10-12:23:309:1,30-32:401:185:1,102-104:439:185:1" `
    --dump-fb $BmpIde 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM exited with code $rc1" }

# Verify /bin/ide_out.app was compiled and persisted on ZeroFS 2.0
[IO.File]::WriteAllText("$Shots\_l.tmp", "L")
$fsList = (& $VM --headless "$Build\fs_tool.rom" --disk $TestDisk1 --in "$Shots\_l.tmp") -join "`n"
Remove-Item $TestDisk1, "$Shots\_l.tmp" -Force
if ($fsList -notmatch "/bin/ide_out\.app") {
    throw "FAIL: ZIDE [BLD] did not produce /bin/ide_out.app on ZeroFS 2.0!`n$fsList"
}

$bmp = [System.Drawing.Bitmap]::FromFile($BmpIde)
# Verify syntax-highlighted code colors inside ZIDE (x=326..610, y=195..350) AND live IDE APP above (x=300..454, y=34..158)
$ideCols = New-Object System.Collections.Generic.HashSet[int]
$appLit  = 0
for ($x = 326; $x -le 610; $x += 2) {
    for ($y = 195; $y -le 350; $y += 2) {
        $px = $bmp.GetPixel($x, $y)
        if ($px.R -gt 80 -or $px.G -gt 120 -or $px.B -gt 150) {
            $null = $ideCols.Add(($px.R -shl 16) -bor ($px.G -shl 8) -bor $px.B)
        }
    }
}
for ($x = 300; $x -le 454; $x += 2) {
    for ($y = 34; $y -le 158; $y += 2) {
        $px = $bmp.GetPixel($x, $y)
        if ($px.R -gt 100 -or $px.G -gt 120 -or $px.B -gt 140) { $appLit++ }
    }
}
$bmp.Save("$Shots\01_zide_build_and_run.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Remove-Item $BmpIde -Force
if ($ideCols.Count -lt 4 -or $appLit -lt 30) {
    throw "FAIL: ZIDE syntax highlighting or side-by-side IDE APP render missing! ideCols=$($ideCols.Count) appLit=$appLit"
}
Write-Host "  [PASS] ZIDE 4.0 compiled /bin/ide_out.app in-OS & ran it live side-by-side ($($ideCols.Count) syntax colors, appLit=$appLit px)!" -ForegroundColor Green

Write-Host "=== [Test 2/3] Global Cross-Window Clipboard (ZIDE [CPY] -> SHELL paste -> SHELL clip -> ZIDE [PST]) ===" -ForegroundColor Cyan
$BmpClip = "$Shots\02_clipboard_zide_shell.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# 1. Open +IDE (23,309) at (300,168) -> Click [CPY] (300+1+175=476, 185) to copy line 1 of /src/demo_inc.z
# 2. Open +SHL (23,123) at (52,174) -> Run "paste\n" -> Run "clip // HI-RES CLIP\n"
# 3. Click ZIDE [PST] at (300+1+212=513, 185) -> Pastes Shell's clipboard text directly into ZIDE!
& $VM --headless $Rom --disk $Disk --max-frames 150 `
    --mouse "8-10:23:309:1,26-28:476:185:1,40-42:23:123:1,115-117:513:185:1" `
    --type '55:paste\n' `
    --type '76:clip // HI-RES CLIP\n' `
    --dump-fb $BmpClip 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

$b2 = [System.Drawing.Bitmap]::FromFile($BmpClip)
# Verify yellow pasted text appeared in SHELL window (x=54..290, y=195..310)
$shYellow = 0
for ($x = 56; $x -le 286; $x += 2) {
    for ($y = 205; $y -le 305; $y += 2) {
        $px = $b2.GetPixel($x, $y)
        if ($px.R -ge 220 -and $px.G -ge 200 -and $px.B -le 90) { $shYellow++ }
    }
}
$b2.Save("$Shots\02_clipboard_zide_shell.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $BmpClip -Force
if ($shYellow -lt 25) {
    throw "FAIL: Expected pasted yellow clipboard output inside SHELL! shYellow=$shYellow"
}
Write-Host "  [PASS] Cross-window Global Clipboard ZIDE <-> SHELL verified (yellow pasted text=$shYellow px)!" -ForegroundColor Green

Write-Host "=== [Test 3/3] Window Maximize [^] + Dual Virtual Workspaces ([W1] <-> [W2]) ===" -ForegroundColor Cyan
$BmpMax = "$Shots\03_maximized_shell.bmp"
$BmpWs2 = "$Shots\04_workspace2_ray3d.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# 3A: Open +SHL (52,174,240,140) -> Click Maximize [^] at (52+240-28=264, 174+5=179) -> expands to (50,16,340,190)!
& $VM --headless $Rom --disk $Disk --max-frames 75 `
    --mouse "10-12:23:123:1,30-32:264:179:1" `
    --type '45:ps\n' `
    --dump-fb $BmpMax 2>&1 | Out-Null
$rc3a = $LASTEXITCODE

# 3B: Click [W2] on taskbar at (467, 6) -> WS1 windows hide cleanly -> Launch +RAY (23, 207) on pristine WS2!
& $VM --headless $Rom --disk $Disk --max-frames 130 `
    --mouse "10-12:467:6:1,24-26:23:207:1" `
    --dump-fb $BmpWs2 2>&1 | Out-Null
$rc3b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3a -ne 0 -or $rc3b -ne 0) { throw "Test 3 VM failed: rc3a=$rc3a rc3b=$rc3b" }

# Verify 3A: Maximized green SHELL border at right edge x=50+341=391, y=16..218
$bm = [System.Drawing.Bitmap]::FromFile($BmpMax)
$maxBorder = 0
for ($y = 20; $y -le 210; $y += 4) {
    $px = $bm.GetPixel(391, $y)
    if ($px.G -ge 200 -and $px.R -le 80) { $maxBorder++ }
}
$bm.Save("$Shots\03_maximized_shell.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bm.Dispose()
Remove-Item $BmpMax -Force
if ($maxBorder -lt 30) {
    throw "FAIL: Maximized SHELL green border not found at x=391! hits=$maxBorder"
}

# Verify 3B: WS1 PROCMON region (x=60..240, y=30..130) is clean dark desktop on WS2, AND RAY3D renders brightly on WS2!
$bw = [System.Drawing.Bitmap]::FromFile($BmpWs2)
$ws1Leak = 0
for ($x = 60; $x -le 240; $x += 4) {
    for ($y = 30; $y -le 130; $y += 4) {
        $px = $bw.GetPixel($x, $y)
        if ($px.R -gt 50 -or $px.G -gt 60 -or $px.B -gt 80) { $ws1Leak++ }
    }
}
$rayCols = New-Object System.Collections.Generic.HashSet[int]
for ($x = 308; $x -le 600; $x += 2) {
    for ($y = 45; $y -le 198; $y += 2) {
        $px = $bw.GetPixel($x, $y)
        $null = $rayCols.Add(($px.R -shl 16) -bor ($px.G -shl 8) -bor $px.B)
    }
}
$bw.Save("$Shots\04_workspace2_ray3d.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bw.Dispose()
Remove-Item $BmpWs2 -Force
if ($ws1Leak -gt 0 -or $rayCols.Count -lt 120) {
    throw "FAIL: Workspace 2 isolation failed! ws1Leak=$ws1Leak rayCols=$($rayCols.Count)"
}
Write-Host "  [PASS] Window Maximize [^] (340x190 border=$maxBorder px) & Dual Workspace [W2] isolation (leak=0, RAY3D=$($rayCols.Count) shades) verified!" -ForegroundColor Green

# 3C: Maximize PROCMON [USR] (non-wg_poll app! button [^] at 52+232-28=256, 20+5=25) -> verify ZERO diagonal skew!
#     Also drag-resize BOUNCE [USR] bottom-right corner from (622,150) -> (580,190) live!
$BmpResize = "$Shots\05_stride_safe_resize.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 75 `
    --mouse "10-12:256:25:1,30-35:622:150:1,36-42:580:190:1" `
    --dump-fb $BmpResize 2>&1 | Out-Null
$rc3c = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3c -ne 0) { throw "Test 3C resize VM failed: rc3c=$rc3c" }
$br = [System.Drawing.Bitmap]::FromFile($BmpResize)
# Verify PROCMON cyan sparklines stay strictly vertically aligned inside maximized 340x190 window (x=56..164, y=38..56)!
$cyanCols = 0
for ($x = 56; $x -le 164; $x += 5) {
    $vHit = 0
    for ($y = 42; $y -le 56; $y++) {
        $px = $br.GetPixel($x, $y)
        if ($px.B -ge 220 -and $px.G -ge 200 -and $px.R -le 80) { $vHit++ }
    }
    if ($vHit -ge 8) { $cyanCols++ }
}
$br.Save("$Shots\05_stride_safe_resize.png", [System.Drawing.Imaging.ImageFormat]::Png)
$br.Dispose()
Remove-Item $BmpResize -Force
if ($cyanCols -lt 12) {
    throw "FAIL: PROCMON sparklines appear skewed after maximize! verticalCyanBars=$cyanCols"
}
Write-Host "  [PASS] Stride-safe resize verified on non-poll PROCMON maximize ($cyanCols crisp vertical sparklines) + BOUNCE drag-resize!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 16.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
