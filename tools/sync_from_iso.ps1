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

# Recursive multi-block directory enumeration via fs_tool 2.0 (zero 32-entry limit, zero hardcoded $extraPaths!)
$allFiles = New-Object System.Collections.Generic.List[string]
function Walk-GuestDir($gDir) {
    [IO.File]::WriteAllText("$TmpD\_ls.tmp", "L$gDir`n")
    $out = & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$TmpD\_ls.tmp"
    foreach ($ln in $out) {
        if ($ln -match "\[DIR\]\s+(/src/\S+)") {
            $sub = $Matches[1]
            if ($sub -match "\.z$") { continue } # Skip legacy stale .z dir entries
            if ($sub -match "^/src/apps/(apphub|zso_mon|forge|dbg|legacy|stdlib|rune|pack|orion|photon|borealis|lattice|helix|mirage|cipher|aether|conductor|solaris|vulcan|veritas|tessera|echo|foundry|nexus_bus|spectrum|epoch|nebula|sentinel|bridge|cronos|helios|atlas)$") { continue }
            Walk-GuestDir $sub
        } elseif ($ln -match "\[FILE\]\s+(/src/\S+)") {
            $allFiles.Add($Matches[1])
        }
    }
}
Walk-GuestDir "/src"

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
foreach ($gPath in $allFiles) {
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
Remove-Item $TmpD -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item $Disk "$Build\zeroos.img" -Force
Write-Host "[SYNC OK] Exported $synced guest /src/ files & mirrored zeroos_iso.img -> zeroos.img!" -ForegroundColor Green
