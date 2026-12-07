# =============================================================================
# ZeroStack + ZeroOS Full Self-Bootstrapping Build Pipeline
# Builds every layer from bare metal (vm/zsvm.c) -> bootstrap stages ->
# self-hosted ZLang 2.0 toolchain -> ZeroOS Kernel + ZeroFS + Apps!
# =============================================================================
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Build = "$Root\build"
New-Item -ItemType Directory -Path $Build -Force | Out-Null

Write-Host "=== [1/7] Building ZS-32 v14.0 HYPERION VM (16-Core MT+JIT, 512MB RAM, 128MB Disk, BLIT2D GPU) ===" -ForegroundColor Cyan
gcc -O3 -march=native -Wall -Wextra "$Root\vm\zsvm.c" -o "$Build\zsvm.exe" -lgdi32 -lwinmm -lws2_32 -lm
if ($LASTEXITCODE -ne 0) { throw "Failed to compile vm/zsvm.c" }
$VM = "$Build\zsvm.exe"

Write-Host "=== [2/7] Stage-0 Machine Code Bootstrap (hex0) ===" -ForegroundColor Cyan
& $VM --headless --load-hex "$Root\bootstrap\stage0_hex0\hex0.hex" --in "$Root\bootstrap\stage0_hex0\hex0.hex" --out "$Build\hex0.bin" --max-cycles 2000000
& $VM --headless "$Build\hex0.bin" --in "$Root\bootstrap\stage0_hex0\hex0.hex" --out "$Build\hex0_verify.bin" --max-cycles 2000000
if ((Get-FileHash "$Build\hex0.bin").Hash -ne (Get-FileHash "$Build\hex0_verify.bin").Hash) { throw "hex0 self-hosting mismatch!" }
Write-Host "  [PASS] hex0.bin ($((Get-Item "$Build\hex0.bin").Length) B) bit-identical self-host!" -ForegroundColor Green

Write-Host "=== [3/7] Stage-1 (asm0) & Stage-2 (zsasm) Assemblers + Hardware Tests ===" -ForegroundColor Cyan
& $VM --headless "$Build\hex0.bin" --in "$Root\bootstrap\stage1_asm0\asm0.hex" --out "$Build\asm0.bin" --max-cycles 5000000
& $VM --headless "$Build\asm0.bin" --in "$Root\tests\test_asm0.a0" --out "$Build\test_asm0.bin" --max-cycles 2000000
$t1 = & $VM --headless "$Build\test_asm0.bin" --max-cycles 2000000
if ($t1.Trim() -ne "ASM0 OK") { throw "asm0 test failed: $t1" }

& $VM --headless "$Build\asm0.bin" --in "$Root\bootstrap\stage2_zsasm\zsasm.a0" --out "$Build\zsasm.bin" --max-cycles 10000000
& $VM --headless "$Build\zsasm.bin" --in "$Root\tests\test_zsasm.s" --out "$Build\test_zsasm.bin" --max-cycles 5000000
$t2 = & $VM --headless "$Build\test_zsasm.bin" --max-cycles 5000000
if ($t2.Trim() -ne "ZSASM OK *") { throw "zsasm test failed: $t2" }

& $VM --headless "$Build\zsasm.bin" --in "$Root\tests\test_irq.s" --out "$Build\test_irq.bin"
$tirq = & $VM --headless "$Build\test_irq.bin" --max-cycles 200000
if ($tirq.Trim() -ne "PREEMPTIVE IRQ+ERET PASS!") { throw "IRQ test failed: $tirq" }

& $VM --headless "$Build\zsasm.bin" --in "$Root\tests\test_mmu.s" --out "$Build\test_mmu.bin"
$tmmu = & $VM --headless "$Build\test_mmu.bin" --max-cycles 200000
if ($tmmu.Trim() -ne "HARDWARE MMU + PAGE FAULT ISOLATION PASS!") { throw "MMU test failed: $tmmu" }

& $VM --headless "$Build\zsasm.bin" --in "$Root\tests\test_smp.s" --out "$Build\test_smp.bin"
$tsmp = & $VM --headless "$Build\test_smp.bin" --max-cycles 2000000
if ($tsmp.Trim() -ne "DUAL-CORE SMP + SPINLOCK PASS!") { throw "SMP test failed: $tsmp" }

& $VM --headless "$Build\zsasm.bin" --in "$Root\tests\test_net.s" --out "$Build\test_net.bin"
$tnet = & $VM --headless "$Build\test_net.bin" --max-cycles 2000000
if ($tnet.Trim() -ne "VIRTUAL NIC LOOPBACK PASS!") { throw "NIC test failed: $tnet" }
Write-Host "  [PASS] asm0 + zsasm + IRQ + MMU + Dual-Core SMP + Virtual NIC ($tnet)" -ForegroundColor Green

Write-Host "=== [4/7] Self-Hosted ZLang 4.5 RegAlloc Optimizing Compiler (zsc3) & Assembler (zsasm2) ===" -ForegroundColor Cyan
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

& $VM --headless "$Build\zsc3.bin" --in "$Root\tests\test_zsc3.z" --out "$Build\test_zsc3.s"
& $VM --headless "$Build\zsasm.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\test_zsc3.s" --out "$Build\test_zsc3.rom"
$t3 = & $VM --headless "$Build\test_zsc3.rom"
if ($LASTEXITCODE -ne 0) { throw "test_zsc3 failed: $t3" }

& $VM --headless "$Build\zsc3.bin" --in "$Root\toolchain\assembler\zsasm2.z" --out "$Build\zsasm2.s"
& $VM --headless "$Build\zsasm.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zsasm2.s" --out "$Build\zsasm2.bin"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zsc3_g2.s" --out "$Build\zsc3_chk.bin"
if ((Get-FileHash "$Build\zsc3.bin").Hash -ne (Get-FileHash "$Build\zsc3_chk.bin").Hash) { throw "zsasm2 bit-exact mismatch!" }

& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\tool_crt0.s" --in "$Build\zsc3_g2.s" --out "$Build\zsc3.tool"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\tool_crt0.s" --in "$Build\zsasm2.s" --out "$Build\zsasm2.tool"

& $VM --headless "$Build\zsc3.bin" --in "$Root\toolchain\linker\zld.z" --out "$Build\zld.s"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\zld.s" --out "$Build\zld.bin"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\tool_crt0.s" --in "$Build\zld.s" --out "$Build\zld.tool"

& $VM --headless "$Build\zsc3.bin" --in "$Root\tests\test_fpu.z" --out "$Build\test_fpu.s"
& $VM --headless "$Build\zsasm2.bin" --in "$Root\sdk\crt\crt0.s" --in "$Build\test_fpu.s" --out "$Build\test_fpu.rom"
$tfpu = & $VM --headless "$Build\test_fpu.rom"
if ($LASTEXITCODE -ne 0 -or $tfpu.Trim() -notmatch "IEEE-754 HARDWARE FPU.*PASS!") { throw "test_fpu failed: $tfpu" }
Write-Host "  [PASS] zsc3 ($((Get-Item "$Build\zsc3.bin").Length) B fixed-point) + zsasm2 ($((Get-Item "$Build\zsasm2.bin").Length) B bit-exact) + zld ($((Get-Item "$Build\zld.bin").Length) B) + $t3 + $tfpu" -ForegroundColor Green

function Compile-ZRom($name, $zfiles, $crt, $outFile) {
    $sFile = "$Build\$name.s"
    $inArgs = @()
    foreach ($f in $zfiles) { $inArgs += "--in"; $inArgs += $f }
    & $VM --headless "$Build\zsc3.bin" @inArgs --out $sFile
    if ($LASTEXITCODE -ne 0) { throw "zsc3 failed on $name" }
    & $VM --headless "$Build\zsasm2.bin" --in $crt --in $sFile --out $outFile
    if ($LASTEXITCODE -ne 0) { throw "zsasm2 failed on $name" }
    Write-Host "  Built ROM $name -> $((Get-Item $outFile).Length) B"
}

function Compile-ZExe($name, $zfiles, $crt, $outFile) {
    $sFile = "$Build\$name.s"
    $inArgs = @()
    foreach ($f in $zfiles) { $inArgs += "--in"; $inArgs += $f }
    & $VM --headless "$Build\zsc3.bin" @inArgs --out $sFile
    if ($LASTEXITCODE -ne 0) { throw "zsc3 failed on $name" }
    $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    $ldLog = & $VM --headless "$Build\zld.bin" --in $crt --in $sFile --out $outFile 2>&1 | ForEach-Object { "$_" }
    $rc = $LASTEXITCODE; $ErrorActionPreference = $prevEap
    if ($rc -ne 0) { throw "zld failed on $name : $ldLog" }
    Write-Host "  Linked .zexe $name -> $((Get-Item $outFile).Length) B  ($($ldLog -join ' '))"
}

Write-Host "=== [5/7] Building ZeroOS 26.0 HYPERION 1280x720 HD + 16-Core SMP Microkernel ===" -ForegroundColor Cyan
Compile-ZRom "zeroos" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\fs.z", "$Root\sdk\ui.z", "$Root\sdk\aura_ui.z", "$Root\kernel\zeroos.z"
) "$Root\kernel\boot.s" "$Build\zeroos.rom"

Compile-ZRom "fs_tool" @(
    "$Root\sdk\sys.z", "$Root\sdk\fs.z", "$Root\tools\fs_tool.z"
) "$Root\sdk\crt\crt0.s" "$Build\fs_tool.rom"

Compile-ZRom "init_sprites" @(
    "$Root\sdk\sys.z", "$Root\sdk\fs.z", "$Root\tools\init_sprites.z"
) "$Root\sdk\crt\crt0.s" "$Build\init_sprites.rom"

Write-Host "=== [6/7] Building .zexe Applications & Isolated User-Space Window Apps (via zld + DCE) ===" -ForegroundColor Cyan
Compile-ZExe "vanguard" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\audio.z", "$Root\sdk\os_api.z", "$Root\apps\star_vanguard\star_vanguard_os.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\vanguard.app"

Compile-ZExe "spredit" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\ui.z", "$Root\apps\spredit\spredit.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\spredit.app"

Compile-ZExe "codeedit" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\ui.z", "$Root\apps\codeedit\codeedit.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\codeedit.app"

Compile-ZExe "sysmon" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\ui.z", "$Root\apps\sysmon\sysmon.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\sysmon.app"

Compile-ZExe "zdb" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\ui.z", "$Root\apps\zdb\zdb.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zdb.app"

Compile-ZExe "wprocmon" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_procmon.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wprocmon.app"

Compile-ZExe "wshell" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\sdk\lz77.z", "$Root\sdk\strata_db.z", "$Root\sdk\chrono_vcs.z", "$Root\sdk\synapse_nn.z", "$Root\apps\win_apps\win_shell.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wshell.app"

Compile-ZExe "wbounce" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_bounce.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wbounce.app"

Compile-ZExe "wwave" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_wave.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wwave.app"

Compile-ZExe "wplasma" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_plasma.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wplasma.app"

Compile-ZExe "wpaint" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_paint.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wpaint.app"

Compile-ZExe "wipc" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_ipc.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wipc.app"

Compile-ZExe "wfault" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_fault.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wfault.app"

Compile-ZExe "wwxfault" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_wxfault.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wwxfault.app"

Compile-ZExe "wnet" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_net.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wnet.app"

Compile-ZExe "w3d" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\sdk\gfx3d.z", "$Root\apps\win_apps\win_3d.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\w3d.app"

Compile-ZExe "wvmm" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_vmm.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wvmm.app"

Compile-ZExe "wfork" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_fork.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wfork.app"

Compile-ZExe "exec_worker" @(
    "$Root\sdk\sys.z", "$Root\sdk\os_api.z", "$Root\apps\win_apps\exec_worker.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\exec_worker.app"

Compile-ZExe "wpipe" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_pipe.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wpipe.app"

Compile-ZExe "zscript" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_script.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zscript.app"

Compile-ZExe "zfiles" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_files.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zfiles.app"

Compile-ZExe "zhttpd" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\sdk\strata_db.z", "$Root\apps\win_apps\win_httpd.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zhttpd.app"

Compile-ZExe "zsynth" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_synth.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zsynth.app"

Compile-ZExe "wshm" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_shm.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wshm.app"

Compile-ZExe "zray" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_ray.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zray.app"

Compile-ZExe "zbench" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\sdk\lz77.z", "$Root\apps\win_apps\win_bench.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zbench.app"

Compile-ZExe "zide" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_ide.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zide.app"

Compile-ZExe "zbrowser" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_browser.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zbrowser.app"

Compile-ZExe "wthread" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_thread.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\wthread.app"

Compile-ZExe "zsettings" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_settings.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zsettings.app"

Compile-ZExe "zstore" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_store.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zstore.app"

Compile-ZExe "zgl3d" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_zgl3d.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zgl3d.app"

Compile-ZExe "zdbg" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_dbg.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zdbg.app"

Compile-ZExe "strata" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\sdk\strata_db.z", "$Root\apps\win_apps\win_strata.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\strata.app"

Compile-ZExe "synapse" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\sdk\synapse_nn.z", "$Root\apps\win_apps\win_synapse.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\synapse.app"

Compile-ZExe "vortex" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\os_api.z", "$Root\sdk\win_gfx.z", "$Root\apps\win_apps\win_vortex.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\vortex.app"

# Build Multi-Library Zero-Copy System Shared Libraries (/lib/libzero.zso @ 0x2A0000, /lib/libgl.zso @ 0x2B0000)
Compile-ZRom "libzero" @(
    "$Root\sdk\libzero_so.z"
) "$Root\sdk\crt\zso_crt0.s" "$Build\libzero.zso"

Compile-ZRom "libgl" @(
    "$Root\sdk\libgl_so.z"
) "$Root\sdk\crt\gl_crt0.s" "$Build\libgl.zso"

Compile-ZExe "zero3d" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\audio.z", "$Root\sdk\os_api.z", "$Root\sdk\gfx3d.z", "$Root\apps\zero3d\zero3d.z"
) "$Root\sdk\crt\app_crt0.s" "$Build\zero3d.app"

Compile-ZRom "star_vanguard" @(
    "$Root\sdk\sys.z", "$Root\sdk\gfx.z", "$Root\sdk\audio.z", "$Root\apps\star_vanguard\star_vanguard.z"
) "$Root\sdk\crt\crt0.s" "$Build\star_vanguard.rom"

Write-Host "=== [7/7] Formatting & Packing ZeroFS 2.0 Hierarchical Disk Image (build/zeroos.img) ===" -ForegroundColor Cyan
$Disk = "$Build\zeroos.img"
if (Test-Path $Disk) { Remove-Item $Disk -Force }

$SdkBundle = "$Build\sdk.z"
$sdkText = (Get-Content "$Root\sdk\sys.z" -Raw) + "`n" + (Get-Content "$Root\sdk\gfx.z" -Raw) + "`n" + (Get-Content "$Root\sdk\os_api.z" -Raw) + "`n" + (Get-Content "$Root\sdk\win_gfx.z" -Raw) + "`n" + (Get-Content "$Root\sdk\gfx3d.z" -Raw)
[IO.File]::WriteAllText($SdkBundle, $sdkText)

$ReadmeTmp = "$Build\_readme.tmp"
[IO.File]::WriteAllText($ReadmeTmp, "ZeroOS 26.0 HYPERION (1280x720 HD)`nZS-32 v14.0: 16-Core MT+JIT, 512MB RAM, 128MB Disk, BLIT2D GPU`n8-Core VORTEX Fluid | SYNAPSE AI | STRATA SQL | CHRONO VCS`nClick [Apps] to explore all 29 tools!`n")

$sha = [System.Security.Cryptography.SHA256]::Create()
$hRoot = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes("zs22:root"))) -replace '-','').ToLower()
$hZero = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes("zs22:zero"))) -replace '-','').ToLower()
$PasswdTmp = "$Build\_passwd.tmp"
[IO.File]::WriteAllText($PasswdTmp, "root:0:$hRoot`nzero:1000:$hZero`n")
$SecretTmp = "$Build\_secret.tmp"
[IO.File]::WriteAllText($SecretTmp, "TOP SECRET: ZEROOS 22.0`nROOT VAULT MODE 0600`n")

$SysCfgTmp = "$Build\_syscfg.tmp"
[IO.File]::WriteAllText($SysCfgTmp, "theme=0`ngrid=0`nws=0`n")

$InitShTmp = "$Build\_initsh.tmp"
[IO.File]::WriteAllText($InitShTmp, "# ZeroOS 18.0 Boot Autostart Script`nws 1`nspawn procmon`nspawn bounce`n")

function Mkdir-ZeroFS($dirPath) {
    $cmd = "$Build\_fs_m.tmp"
    [IO.File]::WriteAllText($cmd, "M$dirPath`n")
    $out = & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in $cmd
    if ($LASTEXITCODE -ne 0) { throw "fs_tool mkdir failed for $dirPath : $out" }
    Write-Host "  $out"
}

function Import-ZeroFS($fsName, $flagChar, $hostPath) {
    $hdr = "$Build\_fs_hdr.tmp"
    [IO.File]::WriteAllText($hdr, "W$fsName`n$flagChar")
    $out = & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in $hdr --in $hostPath
    if ($LASTEXITCODE -ne 0) { throw "fs_tool import failed for $fsName : $out" }
    Write-Host "  $out"
}

function Chmod-ZeroFS($fsPath, $uid, $octMode) {
    $cmd = "$Build\_fs_p.tmp"
    [IO.File]::WriteAllText($cmd, "P$fsPath`n$uid $octMode`n")
    $out = & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in $cmd
    if ($LASTEXITCODE -ne 0) { throw "fs_tool chmod failed for $fsPath : $out" }
    Write-Host "  $out"
}

[IO.File]::WriteAllText("$Build\_fs_f.tmp", "F")
& $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Build\_fs_f.tmp" | Out-Null
Mkdir-ZeroFS "/bin"
Mkdir-ZeroFS "/lib"
Mkdir-ZeroFS "/etc"
Mkdir-ZeroFS "/var"
Mkdir-ZeroFS "/var/strata"
Mkdir-ZeroFS "/var/chrono"
Mkdir-ZeroFS "/var/synapse"
Mkdir-ZeroFS "/sys"
Mkdir-ZeroFS "/src"
Mkdir-ZeroFS "/home"
& $VM --headless "$Build\init_sprites.rom" --disk $Disk

Import-ZeroFS "/bin/vanguard.app"   "2" "$Build\vanguard.app"
Import-ZeroFS "/bin/spredit.app"    "2" "$Build\spredit.app"
Import-ZeroFS "/bin/codeedit.app"   "2" "$Build\codeedit.app"
Import-ZeroFS "/bin/zdb.app"        "2" "$Build\zdb.app"
Import-ZeroFS "/bin/sysmon.app"     "2" "$Build\sysmon.app"
Import-ZeroFS "/bin/wprocmon.app"   "2" "$Build\wprocmon.app"
Import-ZeroFS "/bin/wshell.app"     "2" "$Build\wshell.app"
Import-ZeroFS "/bin/wbounce.app"    "2" "$Build\wbounce.app"
Import-ZeroFS "/bin/wwave.app"      "2" "$Build\wwave.app"
Import-ZeroFS "/bin/wplasma.app"    "2" "$Build\wplasma.app"
Import-ZeroFS "/bin/wpaint.app"     "2" "$Build\wpaint.app"
Import-ZeroFS "/bin/wipc.app"       "2" "$Build\wipc.app"
Import-ZeroFS "/bin/wfault.app"     "2" "$Build\wfault.app"
Import-ZeroFS "/bin/wwxfault.app"   "2" "$Build\wwxfault.app"
Import-ZeroFS "/bin/wnet.app"       "2" "$Build\wnet.app"
Import-ZeroFS "/bin/w3d.app"        "2" "$Build\w3d.app"
Import-ZeroFS "/bin/wvmm.app"       "2" "$Build\wvmm.app"
Import-ZeroFS "/bin/wfork.app"       "2" "$Build\wfork.app"
Import-ZeroFS "/bin/exec_worker.app" "2" "$Build\exec_worker.app"
Import-ZeroFS "/bin/wpipe.app"       "2" "$Build\wpipe.app"
Import-ZeroFS "/bin/zscript.app"     "2" "$Build\zscript.app"
Import-ZeroFS "/bin/zfiles.app"      "2" "$Build\zfiles.app"
Import-ZeroFS "/bin/zhttpd.app"      "2" "$Build\zhttpd.app"
Import-ZeroFS "/bin/zsynth.app"      "2" "$Build\zsynth.app"
Import-ZeroFS "/bin/wshm.app"        "2" "$Build\wshm.app"
Import-ZeroFS "/bin/zray.app"        "2" "$Build\zray.app"
Import-ZeroFS "/bin/zbench.app"      "2" "$Build\zbench.app"
Import-ZeroFS "/bin/zide.app"        "2" "$Build\zide.app"
Import-ZeroFS "/bin/zbrowser.app"    "2" "$Build\zbrowser.app"
Import-ZeroFS "/bin/wthread.app"     "2" "$Build\wthread.app"
Import-ZeroFS "/bin/zsettings.app"   "2" "$Build\zsettings.app"
Import-ZeroFS "/bin/zstore.app"      "2" "$Build\zstore.app"
Import-ZeroFS "/bin/zgl3d.app"       "2" "$Build\zgl3d.app"
Import-ZeroFS "/bin/zdbg.app"        "2" "$Build\zdbg.app"
Import-ZeroFS "/bin/strata.app"      "2" "$Build\strata.app"
Import-ZeroFS "/bin/synapse.app"     "2" "$Build\synapse.app"
Import-ZeroFS "/bin/vortex.app"      "2" "$Build\vortex.app"
Import-ZeroFS "/lib/libzero.zso"     "1" "$Build\libzero.zso"
Import-ZeroFS "/lib/libgl.zso"       "1" "$Build\libgl.zso"
Import-ZeroFS "/bin/zero3d.app"      "2" "$Build\zero3d.app"
Import-ZeroFS "/sys/zsc3.tool"      "1" "$Build\zsc3.tool"
Import-ZeroFS "/sys/zsasm2.tool"    "1" "$Build\zsasm2.tool"
Import-ZeroFS "/sys/zld.tool"       "1" "$Build\zld.tool"
Import-ZeroFS "/sys/app_crt0.s"     "1" "$Root\sdk\crt\app_crt0.s"
Import-ZeroFS "/sys/sdk.z"          "1" "$SdkBundle"
Import-ZeroFS "/src/demo_plasma.z"  "4" "$Root\apps\demos\demo_plasma.z"
Import-ZeroFS "/src/demo_bounce.z"  "4" "$Root\apps\demos\demo_bounce.z"
Import-ZeroFS "/src/inc_math.z"     "4" "$Root\apps\demos\inc_math.z"
Import-ZeroFS "/src/demo_inc.z"     "4" "$Root\apps\demos\demo_inc.z"
Import-ZeroFS "/src/hello.zs"       "4" "$Root\apps\demos\hello.zs"
Import-ZeroFS "/etc/passwd"          "1" "$PasswdTmp"
Import-ZeroFS "/etc/secret.txt"      "1" "$SecretTmp"
Chmod-ZeroFS  "/etc/secret.txt"      0   "600"
Chmod-ZeroFS  "/home"                1000 "777"
Chmod-ZeroFS  "/var/strata"          1000 "777"
Chmod-ZeroFS  "/var/chrono"          1000 "777"
Chmod-ZeroFS  "/var/synapse"         1000 "777"
Import-ZeroFS "/home/readme.txt"    "1" "$ReadmeTmp"
Import-ZeroFS "/home/sys.cfg"       "1" "$SysCfgTmp"
Import-ZeroFS "/home/init.sh"       "1" "$InitShTmp"

[IO.File]::WriteAllText("$Build\_fs_l.tmp", "L")
& $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$Build\_fs_l.tmp"
Write-Host "`nZeroStack 26.0.0 HYPERION (ZS-32 v14.0: 16-Core MT+JIT, 512MB RAM, 128MB Disk, BLIT2D GPU + 8-Core VORTEX) build complete!" -ForegroundColor Yellow
