# =============================================================================
# ZeroOS Isolated Agent Bridge (tools/isolated_bridge.ps1)
# Exposes ONLY ZeroOS-internal primitives operating exclusively on build/zeroos_iso.img.
# Usage:
#   .\tools\isolated_bridge.ps1 ls
#   .\tools\isolated_bridge.ps1 read /etc/AGENT_CONTRACT.md [startLine] [endLine]
#   .\tools\isolated_bridge.ps1 write /src/apps/zgrep.z <localTempFile>
#   .\tools\isolated_bridge.ps1 mkdir /src/mymod
#   .\tools\isolated_bridge.ps1 compile-app /bin/zgrep.app /src/sdk/sys.z /src/apps/zgrep.z
#   .\tools\isolated_bridge.ps1 compile-rom /home/test.rom /src/crt/crt0.s /src/tests/test_fpu.z
#   .\tools\isolated_bridge.ps1 run-rom /home/test.rom
#   .\tools\isolated_bridge.ps1 boot-shot [frames] [out_png]
#   .\tools\isolated_bridge.ps1 swap-kernel /home/zeroos_next.rom
# =============================================================================
param(
    [Parameter(Mandatory=$true, Position=0)][string]$Cmd,
    [Parameter(Position=1)][string]$Arg1 = "",
    [Parameter(Position=2)][string]$Arg2 = "",
    [Parameter(Position=3)][string]$Arg3 = "",
    [Parameter(ValueFromRemainingArguments=$true)][string[]]$Rest
)
$ErrorActionPreference = "Stop"
$Root  = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$Build = "$Root\build"
$VM    = "$Build\zsvm.exe"
$Disk  = "$Build\zeroos_iso.img"
$TmpD  = "$Build\_iso_tmp"
New-Item -ItemType Directory -Path $TmpD -Force | Out-Null

function Export-GuestFile($guestPath, $hostOut) {
    $cmdF = "$TmpD\_r.tmp"
    [IO.File]::WriteAllText($cmdF, "R$guestPath`n")
    & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in $cmdF --out $hostOut | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Guest read failed: $guestPath" }
}

function Get-GuestZsc3() {
    $gComp = "$TmpD\zsc3_guest.rom"
    try {
        Export-GuestFile "/sys/zsc3.rom" $gComp
        return $gComp
    } catch {
        return "$Build\zsc3.bin"
    }
}

switch ($Cmd) {
    "ls" {
        $cmdF = "$TmpD\_l.tmp"
        [IO.File]::WriteAllText($cmdF, "L")
        & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in $cmdF
    }
    "mkdir" {
        $cmdF = "$TmpD\_m.tmp"
        [IO.File]::WriteAllText($cmdF, "M$Arg1`n")
        & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in $cmdF
    }
    "read" {
        $outF = "$TmpD\_read.txt"
        Export-GuestFile $Arg1 $outF
        $lines = Get-Content $outF
        $s = if ($Arg2 -ne "") { [int]$Arg2 } else { 1 }
        $e = if ($Arg3 -ne "") { [int]$Arg3 } else { $lines.Count }
        if ($s -lt 1) { $s = 1 }
        if ($e -gt $lines.Count) { $e = $lines.Count }
        Write-Host "=== $Arg1 (lines $s..$e of $($lines.Count)) ===" -ForegroundColor Cyan
        for ($i = $s; $i -le $e; $i++) {
            Write-Host ("{0,4}: {1}" -f $i, $lines[$i - 1])
        }
    }
    "write" {
        $hdrF = "$TmpD\_w.tmp"
        [IO.File]::WriteAllText($hdrF, "W$Arg1`n4")
        & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in $hdrF --in $Arg2
    }
    "compile-app" {
        $srcs = @($Arg2)
        if ($Arg3 -ne "") { $srcs += $Arg3 }
        if ($Rest) { $srcs += $Rest }
        $inArgs = @(); $idx = 0
        foreach ($gs in $srcs) {
            $lf = "$TmpD\in_$idx.z"; Export-GuestFile $gs $lf
            $inArgs += "--in"; $inArgs += $lf; $idx++
        }
        $crtF = "$TmpD\app_crt0.s"; Export-GuestFile "/src/crt/app_crt0.s" $crtF
        $zsc3Bin = Get-GuestZsc3
        & $VM --headless $zsc3Bin @inArgs --out "$TmpD\app.s"
        if ($LASTEXITCODE -ne 0) { throw "Guest zsc3 compile failed" }
        & $VM --headless "$Build\zld.bin" --in $crtF --in "$TmpD\app.s" --out "$TmpD\app.bin"
        if ($LASTEXITCODE -ne 0) { throw "Guest zld link failed" }
        [IO.File]::WriteAllText("$TmpD\_wa.tmp", "W$Arg1`n2")
        & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$TmpD\_wa.tmp" --in "$TmpD\app.bin"
    }
    "compile-rom" {
        $crtF = "$TmpD\crt.s"; Export-GuestFile $Arg2 $crtF
        $srcs = @($Arg3)
        if ($Rest) { $srcs += $Rest }
        $inArgs = @(); $idx = 0
        foreach ($gs in $srcs) {
            if ($gs -eq "") { continue }
            $lf = "$TmpD\rin_$idx.z"; Export-GuestFile $gs $lf
            $inArgs += "--in"; $inArgs += $lf; $idx++
        }
        $zsc3Bin = Get-GuestZsc3
        & $VM --headless $zsc3Bin @inArgs --out "$TmpD\rom.s"
        if ($LASTEXITCODE -ne 0) { throw "Guest zsc3 compile failed" }
        & $VM --headless "$Build\zsasm2.bin" --in $crtF --in "$TmpD\rom.s" --out "$TmpD\rom.bin"
        if ($LASTEXITCODE -ne 0) { throw "Guest zsasm2 assemble failed" }
        [IO.File]::WriteAllText("$TmpD\_wr.tmp", "W$Arg1`n1")
        & $VM --headless "$Build\fs_tool.rom" --disk $Disk --in "$TmpD\_wr.tmp" --in "$TmpD\rom.bin"
    }
    "run-rom" {
        $romF = "$TmpD\run.rom"; Export-GuestFile $Arg1 $romF
        & $VM --headless $romF --max-cycles 20000000
    }
    "boot-shot" {
        $frames = if ($Arg1 -ne "") { [int]$Arg1 } else { 45 }
        $outPng = if ($Arg2 -ne "") { [IO.Path]::GetFullPath((Join-Path (Get-Location) $Arg2)) } else { "$Build\iso_shot.png" }
        $bmpF   = "$TmpD\shot.bmp"
        & $VM --headless --hd --mt "$Build\zeroos.rom" --disk $Disk --max-frames $frames --dump-fb $bmpF | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "ZeroOS boot failed (exit=$LASTEXITCODE)" }
        Add-Type -AssemblyName System.Drawing
        $b = [System.Drawing.Image]::FromFile($bmpF)
        $b.Save($outPng, [System.Drawing.Imaging.ImageFormat]::Png)
        $b.Dispose()
        Write-Host "[OK] Screenshot saved -> $outPng" -ForegroundColor Green
    }
    "swap-kernel" {
        # A/B Safe Kernel Rollback Watchdog!
        $cand = "$TmpD\zeroos_cand.rom"
        Export-GuestFile $Arg1 $cand
        Write-Host "[A/B] Testing candidate kernel $Arg1 for 30 frames..." -ForegroundColor Yellow
        $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
        & $VM --headless --hd --mt $cand --disk $Disk --max-frames 30 2>&1 | Out-Null
        $rc = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
        if ($rc -eq 0) {
            Copy-Item "$Build\zeroos.rom" "$Build\zeroos_good.rom" -Force
            Copy-Item $cand "$Build\zeroos.rom" -Force
            Write-Host "[A/B PASS] Promoted $Arg1 -> build/zeroos.rom (backup in zeroos_good.rom)" -ForegroundColor Green
        } else {
            Copy-Item "$Build\zeroos_good.rom" "$Build\zeroos.rom" -Force
            Write-Host "[A/B ROLLBACK] Candidate kernel failed (exit=$rc)! Rolled back to zeroos_good.rom." -ForegroundColor Red
            exit 1
        }
    }
    default {
        Write-Host "Unknown command: $Cmd (use: ls, mkdir, read, write, compile-app, compile-rom, run-rom, boot-shot, swap-kernel)" -ForegroundColor Red
        exit 1
    }
}
