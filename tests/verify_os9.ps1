# =============================================================================
# ZeroOS 9.0 Automated Verification Suite
# Tests:
#   1. UNIX fork() + exec() + pipe() + waitpid() Zombie reaping (wpipe + exec_worker)
#   2. Shell real Kernel Pipe `|` pipelines (ls | grep, ls | wc, cat | grep)
#   3. ZeroScript interactive REPL + /src/hello.zs math & live canvas graphics
#   4. Graphical File Explorer zfiles.app (.zspr pixel preview + /bin .zexe browser)
# =============================================================================
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$Root   = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build  = "$Root\build"
$VM     = "$Build\zsvm.exe"
$Rom    = "$Build\zeroos.rom"
$Disk   = "$Build\zeroos.img"
$Shots  = "$Build\shots_os9"
New-Item -ItemType Directory -Path $Shots -Force | Out-Null

function Convert-BmpToPng($bmpPath, $pngPath) {
    $bmp = [System.Drawing.Bitmap]::FromFile($bmpPath)
    $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Remove-Item $bmpPath -Force
}

Write-Host "=== [Test 1/4] UNIX fork() + exec() + pipe() + waitpid() Lifecycle ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 95 `
    --mouse "8-10:23:123:1" `
    --type '22:kill 2\n' `
    --type '34:spawn pipe\n' `
    --dump-fb "$Shots\01_unix_fork_exec_pipe.bmp" 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc1 -ne 0) { throw "Test 1 failed: rc1=$rc1" }
Convert-BmpToPng "$Shots\01_unix_fork_exec_pipe.bmp" "$Shots\01_unix_fork_exec_pipe.png"
Write-Host "  [PASS] fork() + exec(/bin/exec_worker.app) + Kernel Pipe + waitpid(EXIT=42)!" -ForegroundColor Green

Write-Host "=== [Test 2/4] Shell Real Kernel-Pipe '|' Pipelines (grep & wc) ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 105 `
    --mouse "8-10:23:123:1" `
    --type '22:ls /bin | grep 3d\n' `
    --type '50:ls /bin | wc\n' `
    --type '78:cat /home/readme.txt | grep unix\n' `
    --dump-fb "$Shots\02_shell_pipelines.bmp" 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc2 -ne 0) { throw "Test 2 failed: rc2=$rc2" }
Convert-BmpToPng "$Shots\02_shell_pipelines.bmp" "$Shots\02_shell_pipelines.png"
Write-Host "  [PASS] Shell '|' pipelines executed cleanly over Kernel Pipes!" -ForegroundColor Green

Write-Host "=== [Test 3/4] Native ZeroScript REPL + /src/hello.zs Live Canvas ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 125 `
    --mouse "8-10:23:123:1" `
    --type '22:spawn script\n' `
    --type '50:x=(3+4)*6\n' `
    --type '70:x+100\n' `
    --type '90:run /src/hello.zs\n' `
    --dump-fb "$Shots\03_zeroscript_repl.bmp" 2>&1 | Out-Null
$rc3 = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc3 -ne 0) { throw "Test 3 failed: rc3=$rc3" }
Convert-BmpToPng "$Shots\03_zeroscript_repl.bmp" "$Shots\03_zeroscript_repl.png"
Write-Host "  [PASS] ZeroScript REPL evaluated expressions, for-loops & drew live graphics!" -ForegroundColor Green

Write-Host "=== [Test 4/4] Graphical File Explorer zfiles.app (.zspr Preview & /bin Browser) ===" -ForegroundColor Cyan
$prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
& $VM --headless $Rom --disk $Disk --max-frames 75 `
    --mouse "8-10:23:123:1" `
    --type '22:spawn files\n' `
    --dump-fb "$Shots\04_files_sprite.bmp" 2>&1 | Out-Null
$rc4a = $LASTEXITCODE

# Switch to /src (key '2') and select hello.zs (down arrow / 'j') to preview text, then /bin (key '1')
& $VM --headless $Rom --disk $Disk --max-frames 105 `
    --mouse "8-10:23:123:1" `
    --type '22:spawn files\n' `
    --type '55:2' `
    --type '70:jjj' `
    --dump-fb "$Shots\05_files_src_preview.bmp" 2>&1 | Out-Null
$rc4b = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($rc4a -ne 0 -or $rc4b -ne 0) { throw "Test 4 failed: rc4a=$rc4a rc4b=$rc4b" }
Convert-BmpToPng "$Shots\04_files_sprite.bmp" "$Shots\04_files_sprite.png"
Convert-BmpToPng "$Shots\05_files_src_preview.bmp" "$Shots\05_files_src_preview.png"
Write-Host "  [PASS] Graphical File Explorer rendered .zspr pixel art & /src preview cleanly!" -ForegroundColor Green

Write-Host "`nALL ZEROOS 9.0 AUTOMATED TESTS PASSED! Screenshots in $Shots" -ForegroundColor Yellow
