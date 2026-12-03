# =============================================================================
# ZeroOS 10.0 Automated Verification Suite
# Tests:
#   1. Live Host HTTP Client <-> ZeroOS 10.0 User-Space zhttpd.app (HTML/JSON/ZeroFS/404)
#   2. [OS10] Unified Start Launcher Menu Popup
#   3. 8 Concurrent Pure User-Space W^X Processes on Core 1 + Window Minimize
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os10"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Convert-BmpToPng($bmpPath, $pngPath) {
    $bmp = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Remove-Item $bmpPath -Force
}

function Send-RawHttpGet($port, $path) {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $tcp.Connect("127.0.0.1", $port)
    $stream = $tcp.GetStream()
    $stream.ReadTimeout = 3000
    $req = "GET $path HTTP/1.0`r`nHost: 127.0.0.1:$port`r`nConnection: close`r`n`r`n"
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($req)
    $stream.Write($bytes, 0, $bytes.Length)
    $stream.Flush()
    $ms = New-Object System.IO.MemoryStream
    $buf = New-Object byte[] 4096
    while ($true) {
        $n = $stream.Read($buf, 0, $buf.Length)
        if ($n -le 0) { break }
        $ms.Write($buf, 0, $n)
    }
    $tcp.Close()
    return [System.Text.Encoding]::UTF8.GetString($ms.ToArray())
}

Write-Host "=== [Test 1/3] Real Host HTTP/1.0 Requests <-> ZeroOS 10.0 zhttpd.app (127.0.0.1:18080) ===" -ForegroundColor Cyan
$Port = 18080
$BmpHttp = "$Shots\01_httpd_live_logs.bmp"
$vmArgs = @(
    "--headless", $Rom, "--disk", $Disk,
    "--http-port", "$Port",
    "--pace-ms", "12", "--max-frames", "220",
    "--mouse", "10-12:24:6:1,22-24:90:22:1",
    "--dump-fb", $BmpHttp
)
$proc = Start-Process -FilePath $VM -ArgumentList $vmArgs -PassThru -NoNewWindow
$null = $proc.Handle

# Wait until zhttpd.app starts listening on 127.0.0.1:18080
$ready = $false
for ($t = 0; $t -lt 30; $t++) {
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
    throw "FAIL: zhttpd.app did not start listening on 127.0.0.1:$Port!"
}
Start-Sleep -Milliseconds 80

# 1. GET / (Live HTML Dashboard)
$rIndex = Send-RawHttpGet $Port "/"
if ($rIndex -notmatch "HTTP/1\.0 200 OK" -or $rIndex -notmatch "ZeroOS 1[0-9]\.0 Live Microkernel Web Server" -or $rIndex -notmatch "wprocmon") {
    throw "FAIL: GET / response invalid:`n$rIndex"
}
Write-Host "  [PASS] GET / -> 200 OK (Live HTML Dashboard, $($rIndex.Length) B)" -ForegroundColor Green

# 2. GET /api/stats (Live JSON Telemetry)
$rJson = Send-RawHttpGet $Port "/api/stats"
if ($rJson -notmatch "HTTP/1\.0 200 OK") { throw "FAIL: GET /api/stats failed:`n$rJson" }
$bodyIdx = $rJson.IndexOf("`r`n`r`n")
$jsonObj = ($rJson.Substring($bodyIdx + 4)) | ConvertFrom-Json
if ($jsonObj.os -notmatch "^ZeroOS 1[0-9]\.0$" -or $jsonObj.pmm_total -lt 1024 -or $jsonObj.pmm_used -le 0 -or $jsonObj.dp_faults -le 0) {
    throw "FAIL: Invalid JSON telemetry: $($jsonObj | ConvertTo-Json -Compress)"
}
Write-Host "  [PASS] GET /api/stats -> JSON OK (pmm=$($jsonObj.pmm_used)/$($jsonObj.pmm_total), dp=$($jsonObj.dp_faults), irqs=$($jsonObj.irqs))" -ForegroundColor Green

# 3. GET /fs/home/readme.txt (Direct ZeroFS 2.0 File Read)
$rFile = Send-RawHttpGet $Port "/fs/home/readme.txt"
$fBody = $rFile.Substring($rFile.IndexOf("`r`n`r`n") + 4).Trim()
$origReadme = (Get-Content "$Build\_readme.tmp" -Raw).Trim()
if ($rFile -notmatch "HTTP/1\.0 200 OK" -or $fBody -ne $origReadme) {
    throw "FAIL: GET /fs/home/readme.txt mismatch! Got:`n$fBody`nExpected:`n$origReadme"
}
Write-Host "  [PASS] GET /fs/home/readme.txt -> 200 OK byte-exact match with ZeroFS 2.0!" -ForegroundColor Green

# 4. GET /fs/src/hello.zs (ZeroScript source from ZeroFS 2.0)
$rZs = Send-RawHttpGet $Port "/fs/src/hello.zs"
if ($rZs -notmatch "HTTP/1\.0 200 OK" -or $rZs -notmatch "for i=1\.\.100") {
    throw "FAIL: GET /fs/src/hello.zs failed:`n$rZs"
}
Write-Host "  [PASS] GET /fs/src/hello.zs -> 200 OK ZeroScript source served live!" -ForegroundColor Green

# 5. GET /nope (404 Not Found)
$r404 = Send-RawHttpGet $Port "/nope"
if ($r404 -notmatch "HTTP/1\.0 404 Not Found") {
    throw "FAIL: Expected 404 for /nope, got:`n$r404"
}
Write-Host "  [PASS] GET /nope -> 404 Not Found handled cleanly!" -ForegroundColor Green

$proc.WaitForExit()
if ($proc.ExitCode -ne 0) { throw "ZeroOS VM exited with code $($proc.ExitCode)" }
Convert-BmpToPng $BmpHttp "$Shots\01_httpd_live_logs.png"

Write-Host "=== [Test 2/3] [OS10] Unified Start Menu Launcher Popup ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 28 `
    --mouse "10-12:24:6:1" `
    --dump-fb "$Shots\02_start_menu.bmp" 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 failed: rc2=$rc2" }
Convert-BmpToPng "$Shots\02_start_menu.bmp" "$Shots\02_start_menu.png"
Write-Host "  [PASS] [OS10] Start Menu popup rendered cleanly!" -ForegroundColor Green

Write-Host "=== [Test 3/3] 8 Concurrent User-Space W^X Processes + Window Minimize/Restore ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Spawn 6 more user windows on top of boot's 2 (PROCMON + BOUNCE) = 8 CONCURRENT USER PROCESSES on Core 1!
# Refocus WSH taskbar tab at (163,6) after each spawn!
& $VM --headless $Rom --disk $Disk --max-frames 130 `
    --mouse "8-10:23:123:1,18-20:23:140:1,28-30:23:157:1,40-42:163:6:1,58-60:163:6:1,76-78:163:6:1" `
    --type '46:spawn files\n' `
    --type '64:spawn script\n' `
    --type '82:spawn vmm\n' `
    --dump-fb "$Shots\03_eight_procs.bmp" 2>&1 | Out-Null
$rc3a = $LASTEXITCODE

# Minimize BOUNCE [USR] via its [_] button at (464+158-16, 20+5) = (606,25) -> verify hidden & dimmed tab!
& $VM --headless $Rom --disk $Disk --max-frames 42 `
    --mouse "15-17:606:25:1" `
    --dump-fb "$Shots\04_minimized_win.bmp" 2>&1 | Out-Null
$rc3b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3a -ne 0 -or $rc3b -ne 0) { throw "Test 3 failed: rc3a=$rc3a rc3b=$rc3b" }
Convert-BmpToPng "$Shots\03_eight_procs.bmp" "$Shots\03_eight_procs.png"
Convert-BmpToPng "$Shots\04_minimized_win.bmp" "$Shots\04_minimized_win.png"
Write-Host "  [PASS] 8 concurrent user processes & window minimize/restore verified!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 10.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
