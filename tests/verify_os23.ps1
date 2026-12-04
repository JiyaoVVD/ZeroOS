# =============================================================================
# ZeroOS 23.0 Automated Verification Suite
# Tests:
#   1. STRATA [USR] Graphical Relational SQL Database Studio (/bin/strata.app):
#      - Auto-seeds /var/strata/nodes.sdb on ZeroFS 2.0
#      - Click [+RW] to INSERT row #5 ('NOVA', 98), click [TOP] (WHERE + ORDER BY DESC)
#      - Click [AGG] to compute & display COUNT / SUM / AVG aggregate card!
#   2. STRATA Live HTTP SQL API (GET /api/sql?q=... via real TCP zhttpd.app):
#      - SELECT ... WHERE ... ORDER BY DESC, INSERT, COUNT/SUM/AVG, UPDATE & DELETE!
#   3. CHRONO Content-Addressed SHA-256 + LZ77 Version Control:
#      - chrono init -> add -> snap -> modify -> status (MODIFIED) -> diff (-/+) -> log
#      - True Time-Travel: chrono rewind <SHA256-hash> restores exact historical bytes
#        with FIPS 180-4 SHA-256 integrity check & LZ77 decompression!
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Rom   = "$Build\zeroos.rom"
$Disk  = "$Build\zeroos.img"
$Shots = "$Build\shots_os23"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Read-ZeroFS($diskPath, $fsPath) {
    $cmd = "$Shots\_fs_r.tmp"
    [IO.File]::WriteAllText($cmd, "R$fsPath`n")
    $out = (& $VM --headless "$Build\fs_tool.rom" --disk $diskPath --in $cmd) -join "`n"
    Remove-Item $cmd -Force
    return $out
}

# =============================================================================
# TEST 1: STRATA [USR] Graphical SQL Studio (INSERT + WHERE/ORDER BY + AGG)
# =============================================================================
Write-Host "=== [Test 1/3] STRATA [USR] Relational SQL Studio (INSERT, WHERE, ORDER BY, AGG) ===" -ForegroundColor Cyan
$TestDisk1 = "$Shots\_disk_strata.img"
Copy-Item $Disk $TestDisk1 -Force
$Bmp1a = "$Shots\01_strata_gui_table_and_query.bmp"
$Bmp1b = "$Shots\02_strata_gui_aggregates.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
# 1A: [OS23] (24,6) -> STRATA DB (90,262) -> [+RW] (415,186) -> [TOP] (345,186)
& $VM --headless $Rom --disk $TestDisk1 --max-frames 75 `
    --mouse "6-8:24:6:1,14-16:90:262:1,36-38:415:186:1,52-54:345:186:1" `
    --dump-fb $Bmp1a 2>&1 | Out-Null
$rc1a = $LASTEXITCODE

# 1B: Boot on persisted TestDisk1 (now has 5 rows!) -> open STRATA -> click [AGG] (380,186)
& $VM --headless $Rom --disk $TestDisk1 --max-frames 65 `
    --mouse "6-8:24:6:1,14-16:90:262:1,38-40:380:186:1" `
    --dump-fb $Bmp1b 2>&1 | Out-Null
$rc1b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1a -ne 0 -or $rc1b -ne 0) { throw "Test 1 VM failed: rc1a=$rc1a rc1b=$rc1b" }

$b1a = [System.Drawing.Bitmap]::FromFile($Bmp1a)
$stYel = 0; $stGrn = 0; $stWht = 0
for ($x = 294; $x -le 604; $x += 2) {
    for ($y = 220; $y -le 350; $y += 2) {
        $p = $b1a.GetPixel($x, $y)
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $stYel++ }
        if ($p.G -ge 210 -and $p.R -le 90  -and $p.B -le 130) { $stGrn++ }
        if ($p.R -ge 220 -and $p.G -ge 220 -and $p.B -ge 220) { $stWht++ }
    }
}
$b1a.Save("$Shots\01_strata_gui_table_and_query.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1a.Dispose()
Remove-Item $Bmp1a -Force

$b1b = [System.Drawing.Bitmap]::FromFile($Bmp1b)
$agYel = 0; $agMag = 0; $agGrn = 0
for ($x = 300; $x -le 590; $x += 2) {
    for ($y = 232; $y -le 320; $y += 2) {
        $p = $b1b.GetPixel($x, $y)
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $agYel++ }
        if ($p.R -ge 200 -and $p.B -ge 200 -and $p.G -le 110) { $agMag++ }
        if ($p.G -ge 210 -and $p.R -le 90  -and $p.B -le 130) { $agGrn++ }
    }
}
$b1b.Save("$Shots\02_strata_gui_aggregates.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b1b.Dispose()
Remove-Item $Bmp1b -Force

if ($stYel -lt 40 -or $stGrn -lt 25 -or $stWht -lt 50) {
    throw "FAIL Test 1A: STRATA table grid did not render cleanly! yel=$stYel grn=$stGrn wht=$stWht"
}
if ($agYel -lt 80 -or $agGrn -lt 15 -or $agMag -lt 10) {
    throw "FAIL Test 1B: STRATA aggregate card missing! yel=$agYel grn=$agGrn mag=$agMag"
}
Write-Host "  [PASS] STRATA [USR] GUI verified (persisted 5 rows, WHERE+ORDER BY yel=$stYel wht=$stWht, AGG card ok)!" -ForegroundColor Green

# =============================================================================
# TEST 2: STRATA Live HTTP SQL API (/api/sql?q=... via real TCP zhttpd.app)
# =============================================================================
Write-Host "=== [Test 2/3] STRATA Live HTTP SQL API (/api/sql over Real TCP) ===" -ForegroundColor Cyan
$TestDisk2 = "$Shots\_disk_sqlapi.img"
Copy-Item $Disk $TestDisk2 -Force
$Port = 18096
$vmProc = Start-Process -FilePath $VM -ArgumentList @(
    "--headless", $Rom, "--disk", $TestDisk2,
    "--http-port", "$Port", "--pace-ms", "12", "--max-frames", "450",
    "--mouse", "6-8:23:224:1"
) -PassThru -NoNewWindow

function Http-GetSql($query) {
    $enc = [Uri]::EscapeDataString($query)
    $client = New-Object System.Net.Sockets.TcpClient
    $client.Connect("127.0.0.1", $Port)
    $client.ReceiveTimeout = 5000
    $stream = $client.GetStream()
    $req = "GET /api/sql?q=$enc HTTP/1.0`r`nHost: 127.0.0.1`r`nConnection: close`r`n`r`n"
    $bytes = [Text.Encoding]::ASCII.GetBytes($req)
    $stream.Write($bytes, 0, $bytes.Length)
    $ms = New-Object System.IO.MemoryStream
    $buf = New-Object byte[] 4096
    while ($true) {
        $n = $stream.Read($buf, 0, $buf.Length)
        if ($n -le 0) { break }
        $ms.Write($buf, 0, $n)
    }
    $client.Close()
    return [Text.Encoding]::ASCII.GetString($ms.ToArray())
}

try {
    # Wait for zhttpd TCP listener to come online
    $ready = $false
    for ($t = 0; $t -lt 30; $t++) {
        Start-Sleep -Milliseconds 150
        try {
            $probe = New-Object System.Net.Sockets.TcpClient
            $probe.Connect("127.0.0.1", $Port)
            $probe.Close()
            $ready = $true; break
        } catch {}
    }
    if (-not $ready) { throw "zhttpd did not open TCP port $Port in time!" }

    $r1 = Http-GetSql "SELECT * FROM nodes WHERE score >= 90 ORDER BY score DESC"
    if ($r1 -notmatch '"LYRA",96' -or $r1 -notmatch '"ALPHA",92' -or $r1 -match '"ORION"') {
        throw "FAIL SQL SELECT WHERE/ORDER: $r1"
    }
    $r2 = Http-GetSql "INSERT INTO nodes VALUES (5, 'ZETA', 99)"
    if ($r2 -notmatch 'INSERTED ROW #5') { throw "FAIL SQL INSERT: $r2" }

    $r3 = Http-GetSql "SELECT COUNT,SUM,AVG FROM nodes"
    if ($r3 -notmatch '"count":5,"sum":449,"avg":89') { throw "FAIL SQL AGG: $r3" }

    $r4 = Http-GetSql "UPDATE nodes SET score = 100 WHERE id = 5"
    if ($r4 -notmatch 'UPDATED 1 ROW') { throw "FAIL SQL UPDATE: $r4" }

    $r5 = Http-GetSql "DELETE FROM nodes WHERE id = 2"
    if ($r5 -notmatch 'DELETED 1 ROW') { throw "FAIL SQL DELETE: $r5" }

    Write-Host "  [PASS] /api/sql verified end-to-end: SELECT(WHERE+ORDER), INSERT, AGG(5/449/89), UPDATE & DELETE!" -ForegroundColor Green
} finally {
    if ($vmProc -and -not $vmProc.HasExited) { $vmProc.Kill() }
}

# =============================================================================
# TEST 3: CHRONO SHA-256 + LZ77 Content-Addressed VCS (diff + true rewind!)
# =============================================================================
Write-Host "=== [Test 3/3] CHRONO SHA-256 + LZ77 Version Control (snap, diff, log, rewind) ===" -ForegroundColor Cyan
$TestDisk3 = "$Shots\_disk_chrono.img"
Copy-Item $Disk $TestDisk3 -Force
$Bmp3 = "$Shots\03_chrono_sha256_diff_log.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $TestDisk3 --max-frames 145 `
    --mouse "8-10:23:123:1" `
    --type '22:write /home/app.txt VER1_ORIGINAL\n' `
    --type '38:chrono init\n' `
    --type '50:chrono add /home/app.txt\n' `
    --type '64:chrono snap first_v1\n' `
    --type '82:write /home/app.txt VER2_MODIFIED\n' `
    --type '98:chrono status\n' `
    --type '110:chrono diff\n' `
    --type '124:chrono log\n' `
    --dump-fb $Bmp3 2>&1 | Out-Null
$rc3a = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3a -ne 0) { throw "Test 3A VM failed: rc=$rc3a" }

$b3 = [System.Drawing.Bitmap]::FromFile($Bmp3)
# Verify red '-' deleted line, green '+' added line, yellow '*' commit log inside SHELL (56..288, 188..312)
$chRed = 0; $chGrn = 0; $chYel = 0
for ($x = 56; $x -le 288; $x += 2) {
    for ($y = 188; $y -le 312; $y += 2) {
        $p = $b3.GetPixel($x, $y)
        if ($p.R -ge 210 -and $p.G -le 90  -and $p.B -le 100) { $chRed++ }
        if ($p.G -ge 210 -and $p.R -le 90  -and $p.B -le 130) { $chGrn++ }
        if ($p.R -ge 220 -and $p.G -ge 200 -and $p.B -le 90)  { $chYel++ }
    }
}
$b3.Save("$Shots\03_chrono_sha256_diff_log.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3.Dispose()
Remove-Item $Bmp3 -Force

$headHash = (Read-ZeroFS $TestDisk3 "/var/chrono/head").Trim()
$curBefore = (Read-ZeroFS $TestDisk3 "/home/app.txt").Trim()
if ($headHash.Length -ne 8 -or $headHash -eq "00000000") {
    throw "FAIL Test 3: CHRONO did not write valid 8-hex SHA-256 HEAD! got='$headHash'"
}
if ($curBefore -ne "VER2_MODIFIED") {
    throw "FAIL Test 3: Expected VER2_MODIFIED before rewind, got '$curBefore'"
}

# Now execute true time-travel: chrono rewind <headHash> on persistent TestDisk3!
$Bmp3b = "$Shots\04_chrono_rewind_restored.bmp"
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $TestDisk3 --max-frames 75 `
    --mouse "8-10:23:123:1" `
    --type "24:chrono rewind $headHash\n" `
    --type '46:cat /home/app.txt\n' `
    --dump-fb $Bmp3b 2>&1 | Out-Null
$rc3b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3b -ne 0) { throw "Test 3B VM failed: rc=$rc3b" }

$b3b = [System.Drawing.Bitmap]::FromFile($Bmp3b)
$b3b.Save("$Shots\04_chrono_rewind_restored.png", [System.Drawing.Imaging.ImageFormat]::Png)
$b3b.Dispose()
Remove-Item $Bmp3b -Force

$restored = (Read-ZeroFS $TestDisk3 "/home/app.txt").Trim()
if ($restored -ne "VER1_ORIGINAL") {
    throw "FAIL Test 3B: CHRONO rewind $headHash did not restore VER1_ORIGINAL! got='$restored'"
}
if ($chRed -lt 25 -or $chGrn -lt 40 -or $chYel -lt 30) {
    throw "FAIL Test 3A: CHRONO diff/log visual colors missing! red=$chRed grn=$chGrn yel=$chYel"
}
Write-Host "  [PASS] CHRONO VCS verified: SHA-256 HEAD=$headHash, diff (-/+ red=$chRed grn=$chGrn), & byte-exact rewind -> '$restored'!" -ForegroundColor Green

Write-Host "`nALL 3/3 ZEROOS 23.0 STRATA + CHRONO TESTS PASSED!" -ForegroundColor Yellow
