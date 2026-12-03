# =============================================================================
# ZeroOS 15.0 Automated Verification Suite (ZS-32 v10.0 Hardware Spec Upgrade)
# Tests:
#   1. 640x400 Hi-Res Desktop + 4 MB ZeroFS 2.0 + Multi-Window Workspace
#      (PROCMON 232x132 + SHELL 256x140 + Hi-Res FPU RAY3D 296x172)
#   2. Hi-Res 640x400x24bpp ZeroVNC /screen.bmp (768,054 B) + /api/stats
#      (disp_w=640, disp_h=400, ram_mb=16, pmm_total=2048) + Remote Click +VMM
#   3. Hardware Dual-Mode Resolution Switch:
#      640x400 Desktop -> 320x200 Fullscreen sysmon.app -> 640x400 Return!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os15"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Send-RawHttpGetBytes($port, $path) {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $tcp.Connect("127.0.0.1", $port)
    $stream = $tcp.GetStream()
    $stream.ReadTimeout = 15000
    $req = "GET $path HTTP/1.0`r`nHost: 127.0.0.1:$port`r`nConnection: close`r`n`r`n"
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($req)
    $stream.Write($bytes, 0, $bytes.Length)
    $stream.Flush()
    $ms = New-Object System.IO.MemoryStream
    $buf = New-Object byte[] 8192
    while ($true) {
        $n = $stream.Read($buf, 0, $buf.Length)
        if ($n -le 0) { break }
        $ms.Write($buf, 0, $n)
    }
    $tcp.Close()
    return $ms.ToArray()
}

function Split-HttpResp($rawBytes) {
    $sep = -1
    for ($i = 0; $i -lt $rawBytes.Length - 3; $i++) {
        if ($rawBytes[$i] -eq 13 -and $rawBytes[$i+1] -eq 10 -and $rawBytes[$i+2] -eq 13 -and $rawBytes[$i+3] -eq 10) {
            $sep = $i
            break
        }
    }
    if ($sep -lt 0) { throw "Malformed HTTP response (no header terminator)" }
    $hdr = [System.Text.Encoding]::ASCII.GetString($rawBytes, 0, $sep)
    $bodyLen = $rawBytes.Length - ($sep + 4)
    $body = New-Object byte[] $bodyLen
    [Array]::Copy($rawBytes, $sep + 4, $body, 0, $bodyLen)
    return @{ Header = $hdr; Body = $body; Text = [System.Text.Encoding]::UTF8.GetString($body) }
}

Write-Host "=== [Test 1/3] 4 MB ZeroFS 2.0 + 640x400 Hi-Res Multi-Window Workspace (RAY3D + SHELL + PROCMON) ===" -ForegroundColor Cyan
$diskLen = (Get-Item $Disk).Length
if ($diskLen -ne 4194304) {
    throw "FAIL: Expected 4 MB (4,194,304 B) ZeroFS disk image, got $diskLen B!"
}
[IO.File]::WriteAllText("$Shots\_l.tmp", "L")
$fsList = (& $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Shots\_l.tmp") -join "`n"
Remove-Item "$Shots\_l.tmp" -Force
if ($fsList -notmatch "/ 4096 KB") {
    throw "FAIL: fs_tool did not report 4096 KB capacity!`n$fsList"
}
Write-Host "  [PASS] ZeroFS 2.0 disk verified: 4,194,304 B (4096 x 1 KB blocks)!" -ForegroundColor Green

$BmpWs = "$Shots\01_hires_640x400_workspace.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click +RAY (23,207) on Hi-Res dock, then +SHL (23,123), then run pmm + df inside Hi-Res 12-line shell!
& $VM --headless $Rom --disk $Disk --max-frames 150 `
    --mouse "10-12:23:207:1,30-32:23:123:1" `
    --type '45:pmm\n' `
    --type '62:df\n' `
    --dump-fb $BmpWs 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM exited with code $rc1" }

$bmp = [System.Drawing.Bitmap]::FromFile($BmpWs)
if ($bmp.Width -ne 640 -or $bmp.Height -ne 400) {
    $bmp.Dispose()
    throw "FAIL: Expected 640x400 Hi-Res desktop, got $($bmp.Width)x$($bmp.Height)!"
}
$uniqCols = New-Object System.Collections.Generic.HashSet[int]
for ($x = 308; $x -le 600; $x += 2) {
    for ($y = 45; $y -le 198; $y += 2) {
        $px = $bmp.GetPixel($x, $y)
        $null = $uniqCols.Add(($px.R -shl 16) -bor ($px.G -shl 8) -bor $px.B)
    }
}
$bmp.Save("$Shots\01_hires_640x400_workspace.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Remove-Item $BmpWs -Force
if ($uniqCols.Count -lt 120) {
    throw "FAIL: Hi-Res 296x172 FPU RAY3D lacked color richness ($($uniqCols.Count) unique RGB shades)!"
}
Write-Host "  [PASS] 640x400 Hi-Res Workspace verified ($($uniqCols.Count) unique Phong shades in 296x172 RAY3D)!" -ForegroundColor Green

Write-Host "=== [Test 2/3] Hi-Res ZeroVNC 640x400x24bpp (768,054 B) + 16MB/2048-Frame PMM Telemetry ===" -ForegroundColor Cyan
$Port = 18085
$BmpVncEnd = "$Shots\_vnc_end.bmp"
$vmArgs = @(
    "--headless", $Rom, "--disk", $Disk,
    "--http-port", "$Port",
    "--pace-ms", "12", "--max-frames", "360",
    "--mouse", "10-12:23:224:1",
    "--dump-fb", $BmpVncEnd
)
$proc = Start-Process -FilePath $VM -ArgumentList $vmArgs -PassThru -NoNewWindow
$null = $proc.Handle

$ready = $false
for ($t = 0; $t -lt 40; $t++) {
    Start-Sleep -Milliseconds 100
    try {
        $probe = New-Object System.Net.Sockets.TcpClient
        $probe.Connect("127.0.0.1", $Port)
        $probe.Close()
        $ready = $true
        break
    } catch { }
}
if (-not $ready) {
    if (-not $proc.HasExited) { $proc.Kill() }
    throw "FAIL: Hi-Res ZeroVNC did not start listening on 127.0.0.1:$Port!"
}
Start-Sleep -Milliseconds 120

$rStats = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/stats")
$jStats = $rStats.Text | ConvertFrom-Json
if ($jStats.os -ne "ZeroOS 15.0" -or $jStats.disp_w -ne 640 -or $jStats.disp_h -ne 400 -or $jStats.ram_mb -ne 16 -or $jStats.pmm_total -ne 2048) {
    throw "FAIL: Unexpected /api/stats telemetry: $($rStats.Text)"
}
Write-Host "  [PASS] /api/stats -> ZeroOS 15.0 ($($jStats.disp_w)x$($jStats.disp_h), $($jStats.ram_mb)MB RAM, PMM $($jStats.pmm_used)/$($jStats.pmm_total))!" -ForegroundColor Green

# Remotely click [+VMM] at (23, 241) on Hi-Res dock via ZeroVNC /api/click!
$rClk = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/click?x=23&y=241")
$jClk = $rClk.Text | ConvertFrom-Json
if (-not $jClk.ok) { throw "FAIL: Remote /api/click failed: $($rClk.Text)" }
Start-Sleep -Milliseconds 450

# Stream live 640x400x24bpp BMP (768,054 B!) over TCP from ZeroOS 15.0 VRAM!
$rBmp = Split-HttpResp (Send-RawHttpGetBytes $Port "/screen.bmp")
if ($rBmp.Header -notmatch "HTTP/1\.0 200 OK" -or $rBmp.Body.Length -ne 768054) {
    throw "FAIL: Hi-Res /screen.bmp invalid! Header=$($rBmp.Header) Len=$($rBmp.Body.Length)"
}
$vncBmp = "$Shots\02_zerovnc_640x400_pmm8m.bmp"
[IO.File]::WriteAllBytes($vncBmp, $rBmp.Body)
$rb = [System.Drawing.Bitmap]::FromFile($vncBmp)
if ($rb.Width -ne 640 -or $rb.Height -ne 400) {
    $rb.Dispose()
    throw "FAIL: /screen.bmp dimensions $($rb.Width)x$($rb.Height) != 640x400"
}
$rb.Save("$Shots\02_zerovnc_640x400_pmm8m.png", [System.Drawing.Imaging.ImageFormat]::Png)
$rb.Dispose()
Remove-Item $vncBmp -Force
Write-Host "  [PASS] GET /screen.bmp -> 768,054 B valid 640x400x24bpp live remote desktop captured over TCP!" -ForegroundColor Green

$proc.WaitForExit()
if ($proc.ExitCode -ne 0) { throw "Test 2 VM exited with code $($proc.ExitCode)" }
if (Test-Path $BmpVncEnd) { Remove-Item $BmpVncEnd -Force }

Write-Host "=== [Test 3/3] Dual-Mode Display Switch (640x400 -> 320x200 Fullscreen sysmon -> 640x400 Return) ===" -ForegroundColor Cyan
$BmpMode0 = "$Shots\03_mode0_sysmon_320x200.bmp"
$BmpMode1 = "$Shots\04_mode1_return_640x400.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click DISK (23, 92) -> enters 320x200 fullscreen sysmon.app!
& $VM --headless $Rom --disk $Disk --max-frames 35 `
    --mouse "10-12:23:92:1" `
    --dump-fb $BmpMode0 2>&1 | Out-Null
$rc3a = $LASTEXITCODE

# Click DISK (23, 92) -> wait -> click [X] at (312, 6) in 320x200 sysmon.app -> returns cleanly to 640x400 Desktop!
& $VM --headless $Rom --disk $Disk --max-frames 65 `
    --mouse "10-12:23:92:1,30-32:312:6:1" `
    --dump-fb $BmpMode1 2>&1 | Out-Null
$rc3b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3a -ne 0 -or $rc3b -ne 0) { throw "Test 3 VM failed: rc3a=$rc3a rc3b=$rc3b" }

$b0 = [System.Drawing.Bitmap]::FromFile($BmpMode0)
$w0 = $b0.Width; $h0 = $b0.Height
$b0.Save("$Shots\03_mode0_sysmon_320x200.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b0.Dispose()
Remove-Item $BmpMode0 -Force

$b1 = [System.Drawing.Bitmap]::FromFile($BmpMode1)
$w1 = $b1.Width; $h1 = $b1.Height
$b1.Save("$Shots\04_mode1_return_640x400.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1.Dispose()
Remove-Item $BmpMode1 -Force

if ($w0 -ne 320 -or $h0 -ne 200 -or $w1 -ne 640 -or $h1 -ne 400) {
    throw "FAIL: Dual-mode resolution switch failed! Mode0=${w0}x${h0} Mode1=${w1}x${h1}"
}
Write-Host "  [PASS] Hardware Dual-Mode Switch verified: 640x400 -> 320x200 (sysmon.app) -> 640x400 (ZeroOS 15.0 Desktop)!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 15.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
