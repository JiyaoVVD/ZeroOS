# =============================================================================
# Host Coordinator Sync Tool: Export ZeroFS /src/ -> Host Repository (Git)
# Keeps the isolated subagent 100% sandboxed while archiving its work in Git!
# =============================================================================
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Disk  = "$Build\zeroos_iso.img"
$TmpD  = "$Build\_sync_tmp"
New-Item -ItemType Directory -Path $TmpD -Force | Out-Null

[IO.File]::WriteAllText("$TmpD\_ls.tmp", "L")
$lines = & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$TmpD\_ls.tmp"

function Map-HostPath($gPath) {
    if ($gPath -match "^/src/sdk/(aegis_sec|atlas_pkg|atlas_v2|chrono_vcs|cronos_svc|forge_ci|foundry_ci|helios_simd|kinetic_3d|ledger_sheet|lumen_prof|meridian_net|oracle_ai|prism_3d|spectrum_img|strata_db|symphony_dsp|titan_3d|valence_vm)\.z$") { return $null } # Archived to sdk/legacy/ in Release 101
    if ($gPath -match "^/src/sdk/(.+)$")       { return "$Root\sdk\$($Matches[1])" }
    if ($gPath -eq "/src/kernel/zeroos.z")     { return $null } # Archived to kernel/legacy/ in Release 101
    if ($gPath -match "^/src/kernel/(.+)$")    { return "$Root\kernel\$($Matches[1])" }
    if ($gPath -eq "/src/toolchain/zsc3.z")    { return "$Root\toolchain\compiler\zsc3.z" }
    if ($gPath -eq "/src/toolchain/zsasm2.z")  { return "$Root\toolchain\assembler\zsasm2.z" }
    if ($gPath -eq "/src/toolchain/zld.z")     { return "$Root\toolchain\linker\zld.z" }
    if ($gPath -match "^/src/toolchain/(.+)$") { return "$Root\toolchain\$($Matches[1])" }
    if ($gPath -match "^/src/apps/(apphub|zso_mon|forge|dbg|legacy|stdlib|rune|pack|orion|photon|borealis|lattice|helix|mirage|cipher|aether|conductor|solaris|vulcan|veritas|tessera|echo|foundry|nexus_bus|spectrum|epoch|nebula|sentinel|bridge|cronos|helios|atlas)/") { return $null } # Consolidated/archived in Release 35, 67 & 101
    if ($gPath -match "^/src/apps/(cortex/mod_rt|quorum/mod_raft|quorum/mod_crdt|relic/mod_vault)\.z$") { return $null } # Superseded old mods archived in Release 101
    if ($gPath -match "^/src/apps/([^/]+/.+)$") { return "$Root\apps\$($Matches[1])" }
    if ($gPath -match "^/src/apps/[^/]+$")     { return $null } # Skip legacy flat /src/apps/*.z after Release 34 refactor
    if ($gPath -match "^/src/crt/(.+)$")       { return "$Root\sdk\crt\$($Matches[1])" }
    if ($gPath -match "^/src/tools/(.+)$")     { return "$Root\tools\guest\$($Matches[1])" }
    if ($gPath -match "^/src/tests/(.+)$") {
        if (Test-Path "$Root\tests\isolated\legacy\$($Matches[1])") { return $null } # Archived in Release 101
        return "$Root\tests\isolated\$($Matches[1])"
    }
    return $null
}

$synced = 0
foreach ($ln in $lines) {
    if ($ln -match "\[FILE\]\s+(/src/\S+)") {
        $gPath = $Matches[1]
        $hPath = Map-HostPath $gPath
        if ($null -eq $hPath) { continue }
        # Skip generated runner/probe scratch files & deprecated zgit names
        if ($gPath -match "test_enum_probe\.z|test_zlang5_runner\.z|zgit") { continue }
        $dir = Split-Path -Parent $hPath
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [IO.File]::WriteAllText("$TmpD\_r.tmp", "R$gPath`n")
        & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$TmpD\_r.tmp" --out $hPath | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Failed exporting $gPath" }
        $synced++
    }
}
# Extra direct-path exports for directories exceeding 32 entries (fs_tool L block-0 limit)
$extraPaths = @(
    "/src/sdk/fmt.z",
    "/src/sdk/img_codec2.z",
    "/src/sdk/mp_pool.z",
    "/src/sdk/mathf.z",
    "/src/sdk/mf.z",
    "/src/sdk/draw2d.z",
    "/src/tools/zfsck.z",
    "/src/tests/test_r121.z",
    "/src/tests/test_r122.z",
    "/src/tests/test_r123.z",
    "/src/tests/test_r124.z",
    "/src/tests/test_r125.z",
    "/src/tests/test_r126.z",
    "/src/tests/test_r127.z",
    "/src/tests/test_r128.z",
    "/src/tests/test_r129.z",
    "/src/tests/test_r130.z",
    "/src/tests/test_r131.z",
    "/src/tests/test_r132.z",
    "/src/tests/test_r133.z",
    "/src/tests/test_r134.z",
    "/src/tests/test_r135.z",
    "/src/tests/test_r136.z",
    "/src/tests/test_r137.z",
    "/src/tests/test_r138.z",
    "/src/tests/test_r139.z",
    "/src/tests/test_r140.z",
    "/src/tests/test_r141.z",
    "/src/tests/test_r142.z",
    "/src/tests/test_r143.z",
    "/src/tests/test_r145.z",
    "/src/tests/test_r146.z",
    "/src/tests/test_r147.z",
    "/src/tests/test_r148.z",
    "/src/tests/test_r149.z",
    "/src/tests/test_r150.z",
    "/src/tests/test_r151.z",
    "/src/tests/test_r152.z",
    "/src/tests/test_r153.z"
)
foreach ($gPath in $extraPaths) {
    $hPath = Map-HostPath $gPath
    if ($null -eq $hPath) { continue }
    $dir = Split-Path -Parent $hPath
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    [IO.File]::WriteAllText("$TmpD\_r.tmp", "R$gPath`n")
    & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$TmpD\_r.tmp" --out $hPath | Out-Null
    if ($LASTEXITCODE -eq 0) { $synced++ }
}
Remove-Item $TmpD -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item $Disk "$Build\zeroos.img" -Force
Write-Host "[SYNC OK] Exported $synced guest /src/ files & mirrored zeroos_iso.img -> zeroos.img!" -ForegroundColor Green
