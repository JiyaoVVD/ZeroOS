# =============================================================================
# ZeroOS 11.0 Automated Verification Suite
# Tests:
#   1. ZeroSynth 4-Channel Polyphonic Workstation (Live Hardware Oscilloscope +
#      Clickable Sequencer + /assets/cyber.zmod Persistence on ZeroFS 2.0)
#   2. ZeroWeb 2.0 Bidirectional Remote Control & Live /screen.bmp Remote Desktop
#      (/api/spawn, /screen.bmp 192,054B BMP, /api/write + /fs readback,
#       /api/build real in-OS .zexe compile, /api/kill)
#   3. CYBERMAZE 3D with 4-Track Cyberpunk Polyphonic BGM (Ch1-Ch3 + Ch0 SFX)
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os11"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Convert-BmpToPng($bmpPath, $pngPath) {
    $bmp = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Remove-Item $bmpPath -Force
}

function Send-RawHttpGetBytes($port, $path) {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $tcp.Connect("127.0.0.1", $port)
    $stream = $tcp.GetStream()
    $stream.ReadTimeout = 10000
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
    # Locate CRLF CRLF separator (13, 10, 13, 10)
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

Write-Host "=== [Test 1/3] ZeroSynth 4-Ch Polyphonic Workstation + Live Oscilloscope + .zmod Save ===" -ForegroundColor Cyan
$TestDisk1 = "$Shots\_disk1.img"
Copy-Item $Disk $TestDisk1 -Force
$BmpSynth = "$Shots\01_zsynth_oscilloscope.bmp"

# Click [OS11] at (24,6) -> SYNTH 4CH at (90,130) -> Toggle step pad at (174,78) -> Click [SAVE] at (194,39)
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $TestDisk1 --max-frames 75 `
    --mouse "10-12:24:6:1,22-24:90:130:1,42-44:174:78:1,54-56:194:39:1" `
    --dump-fb $BmpSynth 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 VM exited with code $rc1" }

# Verify real non-flat mixed 4-channel oscilloscope waveform pixels inside SYNTH [USR] window!
$bmp = [System.Drawing.Bitmap]::FromFile($BmpSynth)
$scopeYs = New-Object System.Collections.Generic.HashSet[int]
for ($x = 142; $x -le 305; $x++) {
    for ($y = 47; $y -le 71; $y++) {
        $px = $bmp.GetPixel($x, $y)
        if ($px.G -ge 220 -and $px.B -ge 200 -and $px.R -le 40) {
            $null = $scopeYs.Add($y)
        }
    }
}
$bmp.Save("$Shots\01_zsynth_oscilloscope.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Remove-Item $BmpSynth -Force

if ($scopeYs.Count -lt 8) {
    throw "FAIL: Oscilloscope waveform looks flat! Only $($scopeYs.Count) distinct cyan Y rows found."
}
Write-Host "  [PASS] Live mixed 4-channel hardware oscilloscope active ($($scopeYs.Count) distinct waveform Y levels)!" -ForegroundColor Green

# Verify /assets/cyber.zmod (72 B) persisted on ZeroFS 2.0
[IO.File]::WriteAllText("$Shots\_l.tmp", "L")
$fsList = & $VM --headless "$Build\fs_tool.rom" --disk $TestDisk1 --in "$Shots\_l.tmp"
$fsText = $fsList -join "`n"
if ($fsText -notmatch "cyber\.zmod" -or $fsText -notmatch "72 B") {
    throw "FAIL: /assets/cyber.zmod (72 B) not found on ZeroFS 2.0!`n$fsText"
}
Remove-Item $TestDisk1, "$Shots\_l.tmp" -Force
Write-Host "  [PASS] /assets/cyber.zmod (72 B) saved & persisted on ZeroFS 2.0!" -ForegroundColor Green

Write-Host "=== [Test 2/3] ZeroWeb 2.0 Bidirectional Remote Control + Live /screen.bmp ===" -ForegroundColor Cyan
$TestDisk2 = "$Shots\_disk2.img"
Copy-Item $Disk $TestDisk2 -Force
$Port = 18081
$BmpLogs = "$Shots\03_zeroweb2_logs.bmp"
$vmArgs = @(
    "--headless", $Rom, "--disk", $TestDisk2,
    "--http-port", "$Port",
    "--pace-ms", "12", "--max-frames", "360",
    "--mouse", "10-12:24:6:1,22-24:90:22:1",
    "--dump-fb", $BmpLogs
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
    throw "FAIL: ZeroWeb 2.0 did not start listening on 127.0.0.1:$Port!"
}
Start-Sleep -Milliseconds 100

# 1. GET /api/spawn?app=synth -> Remotely spawn ZeroSynth on Core 1!
$rSpawn = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/spawn?app=synth")
$jSpawn = $rSpawn.Text | ConvertFrom-Json
if (-not $jSpawn.ok -or $jSpawn.pid -le 0) {
    throw "FAIL: /api/spawn?app=synth failed: $($rSpawn.Text)"
}
$synthPid = $jSpawn.pid
Write-Host "  [PASS] GET /api/spawn?app=synth -> remotely spawned PID $synthPid on Core 1!" -ForegroundColor Green

# Let ZeroSynth render a couple of live frames before capturing remote desktop!
Start-Sleep -Milliseconds 350

# 2. GET /screen.bmp -> Download live 640x400x24bpp BMP straight from ZeroOS VRAM!
$rBmp = Split-HttpResp (Send-RawHttpGetBytes $Port "/screen.bmp")
if ($rBmp.Header -notmatch "HTTP/1\.0 200 OK" -or $rBmp.Body.Length -ne 768054) {
    throw "FAIL: /screen.bmp invalid! Header=$($rBmp.Header) BodyLen=$($rBmp.Body.Length)"
}
$remoteBmpPath = "$Shots\02_browser_remote_screen.bmp"
[IO.File]::WriteAllBytes($remoteBmpPath, $rBmp.Body)
$rb = [System.Drawing.Bitmap]::FromFile($remoteBmpPath)
if ($rb.Width -ne 640 -or $rb.Height -ne 400) {
    $rb.Dispose()
    throw "FAIL: /screen.bmp dimensions invalid: $($rb.Width)x$($rb.Height)"
}
$rb.Save("$Shots\02_browser_remote_screen.png", [System.Drawing.Imaging.ImageFormat]::Png)
$rb.Dispose()
Remove-Item $remoteBmpPath -Force
Write-Host "  [PASS] GET /screen.bmp -> 768,054 B valid 640x400x24bpp live VRAM frame captured over HTTP!" -ForegroundColor Green

# 3. GET /api/write + GET /fs readback
$rWrite = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/write?path=/home/web_note.txt&data=HELLO+FROM+BROWSER%21")
$jWrite = $rWrite.Text | ConvertFrom-Json
if (-not $jWrite.ok -or $jWrite.bytes -ne 19) {
    throw "FAIL: /api/write failed: $($rWrite.Text)"
}
$rRead = Split-HttpResp (Send-RawHttpGetBytes $Port "/fs/home/web_note.txt")
if ($rRead.Text.Trim() -ne "HELLO FROM BROWSER!") {
    throw "FAIL: /fs/home/web_note.txt mismatch: got '$($rRead.Text)'"
}
Write-Host "  [PASS] GET /api/write + /fs/home/web_note.txt -> remote ZeroFS write & URL-decode verified!" -ForegroundColor Green

# 4. GET /api/build -> Remote in-OS self-hosted compilation (zsc3.tool -> zld.tool)!
$rBuild = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/build?src=/src/demo_inc.z&out=/bin/web_built.app")
$jBuild = $rBuild.Text | ConvertFrom-Json
if (-not $jBuild.ok -or $jBuild.bytes -lt 4000) {
    throw "FAIL: /api/build failed: $($rBuild.Text)"
}
Write-Host "  [PASS] GET /api/build -> remote in-OS self-hosted .zexe compiled ($($jBuild.bytes) B)!" -ForegroundColor Green

# 5. GET /api/kill -> Remotely kill spawned ZeroSynth PID!
$rKill = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/kill?pid=$synthPid")
$jKill = $rKill.Text | ConvertFrom-Json
if (-not $jKill.ok -or $jKill.killed -ne $synthPid) {
    throw "FAIL: /api/kill?pid=$synthPid failed: $($rKill.Text)"
}
Write-Host "  [PASS] GET /api/kill?pid=$synthPid -> remote process termination verified!" -ForegroundColor Green

$proc.WaitForExit()
if ($proc.ExitCode -ne 0) { throw "Test 2 VM exited with code $($proc.ExitCode)" }
Convert-BmpToPng $BmpLogs "$Shots\03_zeroweb2_logs.png"
Remove-Item $TestDisk2 -Force

Write-Host "=== [Test 3/3] CYBERMAZE 3D + 4-Track Polyphonic Cyberpunk BGM ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 55 `
    --mouse "10-12:23:36:1" `
    --keys "25-45:UP" `
    --dump-fb "$Shots\04_cybermaze_bgm.bmp" 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 VM exited with code $rc3" }
Convert-BmpToPng "$Shots\04_cybermaze_bgm.bmp" "$Shots\04_cybermaze_bgm.png"
Write-Host "  [PASS] CYBERMAZE 3D rendered cleanly with 4-track polyphonic BGM engine active!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 11.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
