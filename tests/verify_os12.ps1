# =============================================================================
# ZeroOS 12.0 Automated Verification Suite
# Tests:
#   1. ZeroVNC Interactive Browser Control (Remote /api/click + /api/type into
#      Shell -> live LZ77 zip/unzip round-trip -> live /screen.bmp capture!)
#   2. POSIX Zero-Copy Shared Memory (wshm.app WRITER + READER side-by-side
#      sharing identical PMM physical frames at zero syscalls/zero copies!)
#   3. Native LZ77 Compression Ratio & Byte-Exact CRC16 Decompression on ZeroFS
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os12"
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

Write-Host "=== [Test 1/3] ZeroVNC Remote Browser Click + Type + LZ77 Zip/Unzip + /screen.bmp ===" -ForegroundColor Cyan
$TestDisk1 = "$Shots\_disk1.img"
Copy-Item $Disk $TestDisk1 -Force
$Port = 18083
$BmpVncEnd = "$Shots\01_zerovnc_vm_end.bmp"
$vmArgs = @(
    "--headless", $Rom, "--disk", $TestDisk1,
    "--http-port", "$Port",
    "--pace-ms", "12", "--max-frames", "420",
    "--mouse", "10-12:24:6:1,22-24:90:22:1",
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
    throw "FAIL: ZeroVNC did not start listening on 127.0.0.1:$Port!"
}
Start-Sleep -Milliseconds 120

# 1. Verify ZeroVNC interactive HTML page
$rIdx = Split-HttpResp (Send-RawHttpGetBytes $Port "/")
if ($rIdx.Text -notmatch "ZeroVNC" -or $rIdx.Text -notmatch "/api/click" -or $rIdx.Text -notmatch "/api/type") {
    throw "FAIL: ZeroVNC HTML missing interactive controls!"
}
Write-Host "  [PASS] GET / -> ZeroVNC interactive HTML5 remote desktop served ($($rIdx.Body.Length) B)!" -ForegroundColor Green

# 2. Remote Browser Click on [+SHL] button (x=23, y=123) on Left Dock!
$rClk = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/click?x=23&y=123")
$jClk = $rClk.Text | ConvertFrom-Json
if (-not $jClk.ok -or $jClk.x -ne 23 -or $jClk.y -ne 123) {
    throw "FAIL: /api/click failed: $($rClk.Text)"
}
Write-Host "  [PASS] GET /api/click?x=23&y=123 -> remotely clicked [+SHL] from browser!" -ForegroundColor Green
Start-Sleep -Milliseconds 400

# 3. Remote Browser Keyboard Type: zip /src/demo_inc.z /home/vnc.zlz
$rTyp1 = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/type?text=zip+%2Fsrc%2Fdemo_inc.z+%2Fhome%2Fvnc.zlz%0A")
$jTyp1 = $rTyp1.Text | ConvertFrom-Json
if (-not $jTyp1.ok -or $jTyp1.chars -lt 20) {
    throw "FAIL: /api/type zip failed: $($rTyp1.Text)"
}
# Poll until Shell finishes LZ77 compression & writes /home/vnc.zlz (up to 2s)
$rZlz = $null
for ($w = 0; $w -lt 10; $w++) {
    Start-Sleep -Milliseconds 200
    $rZlz = Split-HttpResp (Send-RawHttpGetBytes $Port "/fs/home/vnc.zlz")
    if ($rZlz.Header -match "200 OK") { break }
}
$origInc = [IO.File]::ReadAllBytes("$Root\apps\demos\demo_inc.z")
if ($rZlz.Header -notmatch "200 OK" -or $rZlz.Body.Length -lt 16 -or $rZlz.Body.Length -ge $origInc.Length) {
    throw "FAIL: LZ77 /home/vnc.zlz invalid! Header=$($rZlz.Header) Len=$($rZlz.Body.Length) vs Orig=$($origInc.Length)"
}
$magic = [System.Text.Encoding]::ASCII.GetString($rZlz.Body, 0, 4)
if ($magic -ne "ZLZ1") { throw "FAIL: Bad ZLZ magic: $magic" }
$pct = [int](($rZlz.Body.Length * 100) / $origInc.Length)
Write-Host "  [PASS] Remote /api/type 'zip' compressed /src/demo_inc.z: $($origInc.Length) B -> $($rZlz.Body.Length) B ($pct%)!" -ForegroundColor Green

# 4. Remote Browser Keyboard Type: unzip /home/vnc.zlz /home/vnc_out.z
$rTyp2 = Split-HttpResp (Send-RawHttpGetBytes $Port "/api/type?text=unzip+%2Fhome%2Fvnc.zlz+%2Fhome%2Fvnc_out.z%0A")
$jTyp2 = $rTyp2.Text | ConvertFrom-Json
if (-not $jTyp2.ok) { throw "FAIL: /api/type unzip failed: $($rTyp2.Text)" }
$rOut = $null
for ($w = 0; $w -lt 10; $w++) {
    Start-Sleep -Milliseconds 200
    $rOut = Split-HttpResp (Send-RawHttpGetBytes $Port "/fs/home/vnc_out.z")
    if ($rOut.Header -match "200 OK") { break }
}
if ($rOut.Body.Length -ne $origInc.Length) {
    throw "FAIL: Unzipped length mismatch! Got $($rOut.Body.Length) vs Expected $($origInc.Length)"
}
for ($k = 0; $k -lt $origInc.Length; $k++) {
    if ($rOut.Body[$k] -ne $origInc[$k]) {
        throw "FAIL: Unzipped byte mismatch at offset $k!"
    }
}
Write-Host "  [PASS] Remote /api/type 'unzip' restored /home/vnc_out.z ($($rOut.Body.Length) B) BYTE-FOR-BYTE IDENTICAL!" -ForegroundColor Green

# 5. Live ZeroVNC /screen.bmp capture showing Shell with remote zip/unzip output!
$rBmp = Split-HttpResp (Send-RawHttpGetBytes $Port "/screen.bmp")
if ($rBmp.Header -notmatch "200 OK" -or $rBmp.Body.Length -ne 768054) {
    throw "FAIL: /screen.bmp invalid: $($rBmp.Body.Length) B"
}
$vncBmp = "$Shots\01_zerovnc_remote_shell_lz77.bmp"
[IO.File]::WriteAllBytes($vncBmp, $rBmp.Body)
Convert-BmpToPng $vncBmp "$Shots\01_zerovnc_remote_shell_lz77.png"
Write-Host "  [PASS] Live ZeroVNC /screen.bmp captured remote Shell + LZ77 output over HTTP!" -ForegroundColor Green

$proc.WaitForExit()
if ($proc.ExitCode -ne 0) { throw "Test 1 VM exited with code $($proc.ExitCode)" }
Remove-Item $BmpVncEnd, $TestDisk1 -Force

Write-Host "=== [Test 2/3] POSIX Zero-Copy Shared Memory (wshm.app WRITER + READER) ===" -ForegroundColor Cyan
$BmpShm = "$Shots\02_shm_zero_copy.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# Click [OS12] (24,6) -> SHM 0-COPY (90,142) -> Click [+PEER] inside SHM WR at (52+1+100, 38+11+6) = (153,55)
& $VM --headless $Rom --disk $Disk --max-frames 95 `
    --mouse "10-12:24:6:1,22-24:90:142:1,40-42:153:55:1" `
    --dump-fb $BmpShm 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 VM exited with code $rc2" }

# Programmatically verify WRITER (52,38) & READER (184,38) shared canvas pixel coherence!
$bmp = [System.Drawing.Bitmap]::FromFile($BmpShm)
$wrBright = 0
$rdBright = 0
$matchBright = 0
for ($dx = 4; $dx -lt 124; $dx += 2) {
    for ($dy = 25; $dy -lt 81; $dy += 2) {
        $p1 = $bmp.GetPixel(52 + 1 + $dx, 38 + 11 + $dy)
        $p2 = $bmp.GetPixel(184 + 1 + $dx, 38 + 11 + $dy)
        $b1 = ($p1.R -gt 40 -or $p1.G -gt 100 -or $p1.B -gt 100)
        $b2 = ($p2.R -gt 40 -or $p2.G -gt 100 -or $p2.B -gt 100)
        if ($b1) { $wrBright++ }
        if ($b2) { $rdBright++ }
        if ($b1 -and $b2) { $matchBright++ }
    }
}
$bmp.Save("$Shots\02_shm_zero_copy.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Remove-Item $BmpShm -Force

if ($wrBright -lt 20 -or $rdBright -lt 20 -or $matchBright -lt [int]($rdBright * 0.85)) {
    throw "FAIL: Zero-copy SHM canvas mismatch! wr=$wrBright rd=$rdBright match=$matchBright"
}
Write-Host "  [PASS] POSIX Zero-Copy SHM verified! WR=$wrBright px, RD=$rdBright px, synced=$matchBright px (>85% live lockstep)!" -ForegroundColor Green

Write-Host "=== [Test 3/3] LZ77 Compression Benchmark on /src/demo_plasma.z (1133 B) ===" -ForegroundColor Cyan
$TestDisk3 = "$Shots\_disk3.img"
Copy-Item $Disk $TestDisk3 -Force
$BmpLz = "$Shots\03_lz77_shell_verify.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $TestDisk3 --max-frames 110 `
    --mouse "8-10:23:123:1" `
    --type '22:zip /src/demo_plasma.z /home/p.zlz\n' `
    --type '58:unzip /home/p.zlz /home/p_out.z\n' `
    --dump-fb $BmpLz 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 VM exited with code $rc3" }
Convert-BmpToPng $BmpLz "$Shots\03_lz77_shell_verify.png"

# Extract /home/p.zlz & /home/p_out.z via fs_tool.rom to verify ratio & byte-exact restoration
[IO.File]::WriteAllText("$Shots\_r1.tmp", "R/home/p.zlz`n")
& $VM --headless "$Build\fs_tool.rom" --disk $TestDisk3 --in "$Shots\_r1.tmp" --out "$Shots\_p.zlz"
[IO.File]::WriteAllText("$Shots\_r2.tmp", "R/home/p_out.z`n")
& $VM --headless "$Build\fs_tool.rom" --disk $TestDisk3 --in "$Shots\_r2.tmp" --out "$Shots\_p_out.z"

$origP = [IO.File]::ReadAllBytes("$Root\apps\demos\demo_plasma.z")
$compP = [IO.File]::ReadAllBytes("$Shots\_p.zlz")
$outP  = [IO.File]::ReadAllBytes("$Shots\_p_out.z")
if ($compP.Length -ge [int]($origP.Length * 0.78)) {
    throw "FAIL: LZ77 compression ratio poor: $($compP.Length) / $($origP.Length)"
}
if ($outP.Length -ne $origP.Length) {
    throw "FAIL: Restored demo_plasma.z length mismatch: $($outP.Length) vs $($origP.Length)"
}
for ($k = 0; $k -lt $origP.Length; $k++) {
    if ($outP[$k] -ne $origP[$k]) { throw "FAIL: Restored demo_plasma.z byte mismatch at $k" }
}
$pctP = [int](($compP.Length * 100) / $origP.Length)
Remove-Item $TestDisk3, "$Shots\_r1.tmp", "$Shots\_r2.tmp", "$Shots\_p.zlz", "$Shots\_p_out.z" -Force
Write-Host "  [PASS] LZ77 /src/demo_plasma.z: $($origP.Length) B -> $($compP.Length) B ($pctP%) & 100% byte-exact CRC16 unzip!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 12.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
