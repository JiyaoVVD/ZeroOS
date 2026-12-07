# =============================================================================
# ZeroOS 26.0.0 Minimal Isolated Self-Bootstrap Builder (exp/isolated-bootstrap)
# Strips non-essential demo/showcase apps and packs the COMPLETE guest source
# tree + read-only hardware contract into build/zeroos_iso.img!
# =============================================================================
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Build = "$Root\build"
New-Item -ItemType Directory -Path $Build -Force | Out-Null

Write-Host "=== [1/5] Building Baseline ZS-32 v14.0 HYPERION VM (ZeroOS 26.0.0) ===" -ForegroundColor Cyan
gcc -O3 -march=native -Wall -Wextra "$Root\vm\zsvm.c" -o "$Build\zsvm.exe" -lgdi32 -lwinmm -lws2_32 -lm
if ($LASTEXITCODE -ne 0) { throw "Failed to compile vm/zsvm.c" }
$VM = "$Build\zsvm.exe"

Write-Host "=== [2/5] Full Self-Hosting Bootstrap Chain (hex0 -> zsc3 Gen2==Gen3 -> zsasm2 -> zld) ===" -ForegroundColor Cyan
& $VM --headless --load-hex "$Root\bootstrap\stage0_hex0\hex0.hex" --in "$Root\bootstrap\stage0_hex0\hex0.hex" --out "$Build\hex0.bin" --max-cycles 2000000
& $VM --headless "$Build\hex0.bin" --in "$Root\bootstrap\stage1_asm0\asm0.hex" --out "$Build\asm0.bin" --max-cycles 5000000
& $VM --headless "$Build\asm0.bin" --in "$Root\bootstrap\stage2_zsasm\zsasm.a0" --out "$Build\zsasm.bin" --max-cycles 10000000
& $VM --headless "$Build\zsasm.bin" --in "$Root\bootstrap\stage3_zsc\zsc.s" --out "$Build\zsc.bin"
& $VM --headless "$Build\zsc.bin" --in "$Root\bootstrap\stage3_zsc\zsc2.z" --out "$Build\zsc2.s"
& $VM --headless "$Build\zsasm.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zsc2.s" --out "$Build\zsc2.bin"

& $VM --headless "$Build\zsc2.bin" --in "$Root\toolchain\compiler\zsc3.z" --out "$Build\zsc3_g1.s"
& $VM --headless "$Build\zsasm.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zsc3_g1.s" --out "$Build\zsc3_g1.bin"
& $VM --headless "$Build\zsc3_g1.bin" --in "$Root\toolchain\compiler\zsc3.z" --out "$Build\zsc3_g2.s"
& $VM --headless "$Build\zsasm.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zsc3_g2.s" --out "$Build\zsc3.bin"
& $VM --headless "$Build\zsc3.bin" --in "$Root\toolchain\compiler\zsc3.z" --out "$Build\zsc3_g3.s"
& $VM --headless "$Build\zsasm.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zsc3_g3.s" --out "$Build\zsc3_g3.bin"
if ((Get-FileHash "$Build\zsc3.bin").Hash -ne (Get-FileHash "$Build\zsc3_g3.bin").Hash) { throw "zsc3 fixed-point mismatch!" }

& $VM --headless "$Build\zsc3.bin" --in "$Root\toolchain\assembler\zsasm2.z" --out "$Build\zsasm2.s"
& $VM --headless "$Build\zsasm.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zsasm2.s" --out "$Build\zsasm2.bin"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\tool_crt0.s" --in "$Build\zsc3_g2.s" --out "$Build\zsc3.tool"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\tool_crt0.s" --in "$Build\zsasm2.s" --out "$Build\zsasm2.tool"

& $VM --headless "$Build\zsc3.bin" --in "$Root\toolchain\linker\zld.z" --out "$Build\zld.s"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zld.s" --out "$Build\zld.bin"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\tool_crt0.s" --in "$Build\zld.s" --out "$Build\zld.tool"
Write-Host "  [PASS] Self-hosted toolchain fixed-point verified!" -ForegroundColor Green

function Compile-ZRom($name, $zfiles, $crt, $outFile) {
    $sFile = "$Build\$name.s"
    $inArgs = @(); foreach ($f in $zfiles) { $inArgs += "--in"; $inArgs += $f }
    & $VM --headless "$Build\zsc3.bin" @inArgs --out $sFile
    if ($LASTEXITCODE -ne 0) { throw "zsc3 failed on $name" }
    & $VM --headless "$Build\zsasm2.bin" --in $crt --in $sFile --out $outFile
    if ($LASTEXITCODE -ne 0) { throw "zsasm2 failed on $name" }
}

function Compile-ZExe($name, $zfiles, $crt, $outFile) {
    $sFile = "$Build\$name.s"
    $inArgs = @(); foreach ($f in $zfiles) { $inArgs += "--in"; $inArgs += $f }
    & $VM --headless "$Build\zsc3.bin" @inArgs --out $sFile
    if ($LASTEXITCODE -ne 0) { throw "zsc3 failed on $name" }
    & $VM --headless "$Build\zld.bin" --in $crt --in $sFile --out $outFile | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "zld failed on $name" }
}

Write-Host "=== [3/5] Building Lean Kernel + Essential System Apps Only ===" -ForegroundColor Cyan
Compile-ZRom "zeroos" @("$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\fs.z", "$Root\sdk\ui.z", "$Root\sdk\aura_ui.z", "$Root\kernel\zeroos.z") "$Root\kernel\boot.s" "$Build\zeroos.rom"
Copy-Item "$Build\zeroos.rom" "$Build\zeroos_good.rom" -Force
Compile-ZRom "fs_tool" @("$Root\sdk\sys.z", "$Root\sdk\fs.z", "$Root\tools\fs_tool.z") "$Root\sdk\crt\crt0.s" "$Build\fs_tool.rom"
Compile-ZRom "libzero" @("$Root\sdk\libzero_so.z") "$Root\sdk\crt\zso_crt0.s" "$Build\libzero.zso"
Compile-ZRom "libgl"   @("$Root\sdk\libgl_so.z")   "$Root\sdk\crt\gl_crt0.s"  "$Build\libgl.zso"

Compile-ZExe "wshell"    @("$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\sdk\lz77.z", "$Root\sdk\chrono_vcs.z", "$Root\sdk\strata_db.z", "$Root\sdk\synapse_nn.z", "$Root\apps\win_apps\win_shell.z") "$Root\sdk\crt\app_crt0.s" "$Build\wshell.app"
Compile-ZExe "wprocmon"  @("$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_procmon.z") "$Root\sdk\crt\app_crt0.s" "$Build\wprocmon.app"
Compile-ZExe "zfiles"    @("$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_files.z") "$Root\sdk\crt\app_crt0.s" "$Build\zfiles.app"
Compile-ZExe "zide"      @("$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_ide.z") "$Root\sdk\crt\app_crt0.s" "$Build\zide.app"
Compile-ZExe "zsettings" @("$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_settings.z") "$Root\sdk\crt\app_crt0.s" "$Build\zsettings.app"
Compile-ZExe "zdbg"      @("$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_dbg.z") "$Root\sdk\crt\app_crt0.s" "$Build\zdbg.app"

Write-Host "=== [4/5] Packing Isolated ZeroFS Image (build/zeroos_iso.img) with FULL /src/ + Contracts ===" -ForegroundColor Cyan
$Disk = "$Build\zeroos_iso.img"
if (Test-Path $Disk) { Remove-Item $Disk -Force }

function Mkdir-Iso($p) {
    [IO.File]::WriteAllText("$Build\_m.tmp", "M$p`n")
    & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Build\_m.tmp" | Out-Null
}
function Import-Iso($fsPath, $flg, $hostPath) {
    [IO.File]::WriteAllText("$Build\_h.tmp", "W$fsPath`n$flg")
    $o = & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Build\_h.tmp" --in $hostPath
    if ($LASTEXITCODE -ne 0) { throw "Import failed for $fsPath : $o" }
}

[IO.File]::WriteAllText("$Build\_f.tmp", "F")
& $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Build\_f.tmp" | Out-Null

foreach ($d in @("/bin","/lib","/etc","/docs","/var","/var/chrono","/sys","/home","/src","/src/sdk","/src/kernel","/src/toolchain","/src/apps","/src/crt","/src/tests")) {
    Mkdir-Iso $d
}

# Essential System Binaries & Shared Libs
Import-Iso "/bin/wshell.app"    "2" "$Build\wshell.app"
Import-Iso "/bin/wprocmon.app"  "2" "$Build\wprocmon.app"
Import-Iso "/bin/zfiles.app"    "2" "$Build\zfiles.app"
Import-Iso "/bin/zide.app"      "2" "$Build\zide.app"
Import-Iso "/bin/zsettings.app" "2" "$Build\zsettings.app"
Import-Iso "/bin/zdbg.app"      "2" "$Build\zdbg.app"
Import-Iso "/lib/libzero.zso"   "1" "$Build\libzero.zso"
Import-Iso "/lib/libgl.zso"     "1" "$Build\libgl.zso"

# In-OS Self-Hosting Toolchain
Import-Iso "/sys/zsc3.tool"     "1" "$Build\zsc3.tool"
Import-Iso "/sys/zsasm2.tool"   "1" "$Build\zsasm2.tool"
Import-Iso "/sys/zld.tool"      "1" "$Build\zld.tool"
Import-Iso "/sys/app_crt0.s"    "1" "$Root\sdk\crt\app_crt0.s"

$SdkBundle = "$Build\sdk.z"
$sdkText = (Get-Content "$Root\sdk\sys.z" -Raw) + "`n" + (Get-Content "$Root\sdk\gfx.z" -Raw) + "`n" + (Get-Content "$Root\sdk\os_api.z" -Raw) + "`n" + (Get-Content "$Root\sdk\win_gfx.z" -Raw) + "`n" + (Get-Content "$Root\sdk\gfx3d.z" -Raw)
[IO.File]::WriteAllText($SdkBundle, $sdkText)
Import-Iso "/sys/sdk.z" "1" $SdkBundle

# Read-Only Isolation Contract & Hardware Spec
Import-Iso "/etc/AGENT_CONTRACT.md"    "4" "$Root\docs\isolation\AGENT_CONTRACT.md"
Import-Iso "/docs/VM_MMIO_MAP.md"      "4" "$Root\docs\isolation\VM_MMIO_MAP.md"
Import-Iso "/home/vm_hcr_template.md"  "4" "$Root\docs\isolation\vm_hcr_template.md"

# Clean /etc/passwd & minimal /home/init.sh
$sha = [System.Security.Cryptography.SHA256]::Create()
$hRoot = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes("zs22:root"))) -replace '-','').ToLower()
[IO.File]::WriteAllText("$Build\_pw.tmp", "root:0:$hRoot`n")
[IO.File]::WriteAllText("$Build\_cfg.tmp", "theme=0`ngrid=0`nws=0`n")
[IO.File]::WriteAllText("$Build\_init.tmp", "# ZeroOS Isolated Self-Bootstrap Workstation`nspawn procmon`nspawn shell`n")
Import-Iso "/etc/passwd"   "1" "$Build\_pw.tmp"
Import-Iso "/home/sys.cfg" "1" "$Build\_cfg.tmp"
Import-Iso "/home/init.sh" "1" "$Build\_init.tmp"

# Pack FULL Guest Source Tree into ZeroFS /src/!
foreach ($f in @("sys.z","gfx.z","fs.z","ui.z","aura_ui.z","os_api.z","win_gfx.z","audio.z","gfx3d.z","lz77.z","chrono_vcs.z","libzero_so.z","libgl_so.z")) {
    if (Test-Path "$Root\sdk\$f") { Import-Iso "/src/sdk/$f" "4" "$Root\sdk\$f" }
}
Import-Iso "/src/kernel/boot.s"     "4" "$Root\kernel\boot.s"
Import-Iso "/src/kernel/zeroos.z"   "4" "$Root\kernel\zeroos.z"
Import-Iso "/src/toolchain/zsc3.z"  "4" "$Root\toolchain\compiler\zsc3.z"
Import-Iso "/src/toolchain/zsasm2.z" "4" "$Root\toolchain\assembler\zsasm2.z"
Import-Iso "/src/toolchain/zld.z"   "4" "$Root\toolchain\linker\zld.z"
foreach ($f in @("win_shell.z","win_procmon.z","win_files.z","win_ide.z","win_settings.z","win_dbg.z")) {
    Import-Iso "/src/apps/$f" "4" "$Root\apps\win_apps\$f"
}
foreach ($f in @("crt0.s","app_crt0.s","tool_crt0.s","zso_crt0.s","gl_crt0.s")) {
    Import-Iso "/src/crt/$f" "4" "$Root\sdk\crt\$f"
}
foreach ($f in @("test_zsc3.z","test_fpu.z")) {
    if (Test-Path "$Root\tests\$f") { Import-Iso "/src/tests/$f" "4" "$Root\tests\$f" }
}

Remove-Item "$Build\_m.tmp","$Build\_h.tmp","$Build\_f.tmp","$Build\_pw.tmp","$Build\_cfg.tmp","$Build\_init.tmp" -Force -ErrorAction SilentlyContinue

Write-Host "=== [5/5] Verifying Isolated Sandbox Image ===" -ForegroundColor Cyan
[IO.File]::WriteAllText("$Build\_l.tmp", "L")
& $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Build\_l.tmp" | Select-Object -Last 12
Remove-Item "$Build\_l.tmp" -Force -ErrorAction SilentlyContinue
Write-Host "`n[READY] Isolated ZeroOS 26.0.0 Self-Bootstrap Sandbox -> build/zeroos_iso.img!" -ForegroundColor Green
