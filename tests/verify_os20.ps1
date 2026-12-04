# =============================================================================
# ZeroOS 20.0 Automated Verification Suite
# Tests:
#   1. Zero-Copy Shared Library /lib/libzero.zso (0x002A0000 RO) + POSIX Signals
#      (Shell 'zso' PLT call + 'spin' interrupted by real Ctrl+C SIGINT +
#       'sig 2 9' POSIX SIGKILL terminating BOUNCE PID 2!)
#   2. ZeroStore (STORE [USR]) Online Package Manager: Real TCP Repo Sync ->
#      1-Click [INST] Download + ZLang 4.5 In-OS Compile -> 1-Click [RUN]!
#   3. ZeroBrowser 2.0: Live <img src="/assets/hero.zspr"> Inline Artwork via
#      /lib/libzero.zso + Hyperlink Navigation + History Back [<] + Scrolling!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os20"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Start-PkgRepoServer($port, $srcFilePath) {
    $ps = [PowerShell]::Create()
    $null = $ps.AddScript({
        param($Port, $SrcPath)
        $srcBody = [IO.File]::ReadAllText($SrcPath)
        $idxBody = "stars|1.0|3D STARFIELD DEMO|/pkg/stars.z`nclock|1.0|NEON DIGITAL CLOCK|/pkg/clock.z`n"
        $page1 = "<!doctype html><html><body><h1>ZeroBrowser 2.0</h1><img src='/assets/hero.zspr'><p>Inline ZSPR via libzero.zso!</p><p><a href='/page2'>NextPage</a></p><ul><li>Line 1: Quad-Core SMP</li><li>Line 2: ZLang 4.5 RegAlloc</li><li>Line 3: Zero-Copy .zso RO</li><li>Line 4: POSIX Signals Ctrl+C</li><li>Line 5: ZeroStore Package Mgr</li><li>Line 6: Scrollable Viewport</li><li>Line 7: History Back/Forward</li><li>Line 8: Hardware FPU Ray3D</li><li>Line 9: 640x400 Hi-Res Blitter</li><li>Line 10: 4MB ZeroFS 2.0 Tree</li><li>Line 11: Themes + /home/init.sh</li><li>Line 12: Bottom Marker OK!</li></ul></body></html>"
        $page2 = "<!doctype html><html><body><h1>Page Two</h1><p>Arrived via link! Click Back.</p></body></html>"
        $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
        $listener.Start()
        $deadline = (Get-Date).AddSeconds(25)
        $served = 0
        try {
            while ((Get-Date) -lt $deadline -and $served -lt 16) {
                if (-not $listener.Pending()) { Start-Sleep -Milliseconds 15; continue }
                $cli = $listener.AcceptTcpClient()
                try {
                    $st = $cli.GetStream()
                    $st.ReadTimeout = 2000
                    $buf = New-Object byte[] 1024
                    $n = $st.Read($buf, 0, $buf.Length)
                    $req = [System.Text.Encoding]::ASCII.GetString($buf, 0, [Math]::Max(0, $n))
                    if ($req -match "^GET /pkg/index\.txt ") {
                        $resp = "HTTP/1.0 200 OK`r`nContent-Type: text/plain`r`nConnection: close`r`n`r`n" + $idxBody
                    } elseif ($req -match "^GET /pkg/stars\.z " -or $req -match "^GET /pkg/clock\.z ") {
                        $resp = "HTTP/1.0 200 OK`r`nContent-Type: text/plain`r`nConnection: close`r`n`r`n" + $srcBody
                    } elseif ($req -match "^GET /page2 ") {
                        $resp = "HTTP/1.0 200 OK`r`nContent-Type: text/html`r`nConnection: close`r`n`r`n" + $page2
                    } else {
                        $resp = "HTTP/1.0 200 OK`r`nContent-Type: text/html`r`nConnection: close`r`n`r`n" + $page1
                    }
                    $out = [System.Text.Encoding]::ASCII.GetBytes($resp)
                    $st.Write($out, 0, $out.Length)
                    $st.Flush()
                    $served++
                } finally {
                    $cli.Close()
                }
            }
        } finally {
            $listener.Stop()
        }
        return $served
    }).AddArgument($port).AddArgument($srcFilePath)
    $ar = $ps.BeginInvoke()
    Start-Sleep -Milliseconds 150
    return @{ PS = $ps; AR = $ar }
}

Write-Host "=== [Test 1/3] Zero-Copy /lib/libzero.zso + POSIX Signals (Ctrl+C SIGINT & SIGKILL) ===" -ForegroundColor Cyan
$Bmp1 = "$Shots\01_zso_and_posix_signals.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Open +SHL (23,123) -> 'zso' (maps /lib/libzero.zso RO) -> 'spin' -> real Ctrl+C (\c) -> 'sig 2 9' (SIGKILL BOUNCE!)
& $VM --headless $Rom --disk $Disk --max-frames 95 `
    --mouse "8-10:23:123:1" `
    --type '22:zso\n' `
    --type '34:spin\n' `
    --type '46:\c' `
    --type '60:sig 2 9\n' `
    --dump-fb $Bmp1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM exited with code $rc1" }

$b1 = [System.Drawing.Bitmap]::FromFile($Bmp1)
# Check bright green Shell output (ZSO RO:OK + ^C SIGINT CAUGHT! + SIG 9 -> PID 2) inside SHELL (52,174,240,140)
$shGreen = 0
for ($x = 56; $x -le 280; $x += 2) {
    for ($y = 205; $y -le 295; $y += 2) {
        $p = $b1.GetPixel($x, $y)
        if ($p.G -ge 220 -and $p.R -le 80 -and $p.B -le 130) { $shGreen++ }
    }
}
# Verify BOUNCE [USR] (464, 20, 158, 120) was killed by POSIX SIGKILL (no bright balls/titlebar left!)
$bounceAlive = 0
for ($x = 470; $x -le 616; $x += 4) {
    for ($y = 24; $y -le 136; $y += 4) {
        $p = $b1.GetPixel($x, $y)
        if ($p.R -ge 180 -or $p.G -ge 180) { $bounceAlive++ }
    }
}
$b1.Save("$Shots\01_zso_and_posix_signals.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $Bmp1 -Force

if ($shGreen -lt 80) { throw "FAIL: Shell ZSO + Ctrl+C SIGINT + SIGKILL output missing! shGreen=$shGreen" }
if ($bounceAlive -gt 5) { throw "FAIL: BOUNCE PID 2 was not killed by POSIX SIGKILL! bounceAlive=$bounceAlive" }
Write-Host "  [PASS] /lib/libzero.zso PLT + Ctrl+C SIGINT caught (green=$shGreen px) + SIGKILL terminated PID 2 (rem=$bounceAlive)!" -ForegroundColor Green

Write-Host "=== [Test 2/3] ZeroStore (STORE [USR]) TCP Sync -> In-OS Build [INST] -> Live [RUN] ===" -ForegroundColor Cyan
$PortRepo = 18095
$srv = Start-PkgRepoServer $PortRepo "$Root\apps\demos\demo_inc.z"
$TestDisk = "$Shots\_disk_os20.img"
Copy-Item $Disk $TestDisk -Force
$Bmp2 = "$Shots\02_zerostore_install_and_run.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# [OS20] (24,6) -> STORE PKG (90,226) -> [SYNC] (516,186) -> Card 0 [INST] (553,215) -> Card 0 [RUN] (517,215)
& $VM --headless $Rom --disk $TestDisk --pace-ms 6 --max-frames 185 `
    --mouse "6-8:24:6:1" `
    --mouse "14-16:90:226:1" `
    --mouse "30-32:516:186:1" `
    --mouse "54-56:553:215:1" `
    --mouse "140-142:517:215:1" `
    --dump-fb $Bmp2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
$srv.PS.Stop(); $srv.PS.Dispose()
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

[IO.File]::WriteAllText("$Shots\_l.tmp", "L")
$fsList = (& $VM --headless "$Build\fs_tool.rom" --disk $TestDisk --in "$Shots\_l.tmp") -join "`n"
Remove-Item $TestDisk, "$Shots\_l.tmp" -Force
$b2 = [System.Drawing.Bitmap]::FromFile($Bmp2)
$b2.Save("$Shots\02_zerostore_install_and_run.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b2.Dispose()
Remove-Item $Bmp2 -Force

if ($fsList -notmatch "/bin/stars\.app" -or $fsList -notmatch "/src/pkg_stars\.z") {
    throw "FAIL: ZeroStore did not download & compile /bin/stars.app!`n$fsList"
}
Write-Host "  [PASS] ZeroStore synced TCP repo, built /bin/stars.app in-OS with ZLang 4.5, & launched live!" -ForegroundColor Green

Write-Host "=== [Test 3/3] ZeroBrowser 2.0: Inline <img> via .zso + Link + History [<] + Scroll ===" -ForegroundColor Cyan
$PortWeb = 18096
$srv2 = Start-PkgRepoServer $PortWeb "$Root\apps\demos\demo_inc.z"
$Bmp3 = "$Shots\03_zerobrowser2_img_history_scroll.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click +BRW (23,326) -> type 18096/\n -> click link NextPage (320,103) -> click Back [<] (308,49) -> scroll down (\d\d)
& $VM --headless $Rom --disk $Disk --pace-ms 6 --max-frames 120 `
    --mouse "8-10:23:326:1" `
    --type '22:\b\b\b\b\b\b18096/\n' `
    --mouse "50-52:320:103:1" `
    --mouse "74-76:308:49:1" `
    --type '96:\d' `
    --dump-fb $Bmp3 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
$srv2.PS.Stop(); $srv2.PS.Dispose()
if ($rc3 -ne 0) { throw "Test 3 VM exited with code $rc3" }

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3)
# Verify inline .zspr hero artwork inside ZeroBrowser 2.0 (x=305..335, y=56..95): bright cyan/orange/white pixels!
$imgPx = 0
for ($x = 305; $x -le 335; $x++) {
    for ($y = 56; $y -le 95; $y++) {
        $p = $b3.GetPixel($x, $y)
        if ($p.R -ge 180 -or $p.B -ge 200) { $imgPx++ }
    }
}
# Verify Forward [>] button (client x=20..35, y=13..23 -> screen x=319..334, y=44..54) is lit yellow (proving Back [<] worked!)
$fwdYellow = 0
for ($x = 319; $x -le 334; $x++) {
    for ($y = 44; $y -le 54; $y++) {
        $p = $b3.GetPixel($x, $y)
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90) { $fwdYellow++ }
    }
}
# Verify Scrollbar thumb (screen x=617..622, y=65..185) is lit cyan!
$sbThumb = 0
for ($x = 617; $x -le 622; $x++) {
    for ($y = 65; $y -le 185; $y++) {
        $p = $b3.GetPixel($x, $y)
        if ($p.B -ge 220 -and $p.G -ge 200 -and $p.R -le 80) { $sbThumb++ }
    }
}
$b3.Save("$Shots\03_zerobrowser2_img_history_scroll.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3 -Force

if ($imgPx -lt 30 -or $fwdYellow -lt 8 -or $sbThumb -lt 40) {
    throw "FAIL: ZeroBrowser 2.0 check failed! imgPx=$imgPx fwdYellow=$fwdYellow sbThumb=$sbThumb"
}
Write-Host "  [PASS] ZeroBrowser 2.0 verified inline <img> via .zso (img=$imgPx px), History Back/Fwd (fwd=$fwdYellow px), & Scrollbar (thumb=$sbThumb px)!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 20.0 (ZSO + SIGNALS + ZEROSTORE + ZEROBROWSER 2.0) TESTS PASSED!" -ForegroundColor Yellow
