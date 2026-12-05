# Ported from a private working copy, not re-run after porting. (bench_pc.ps1; every edit is listed in docs/PORTING.md)
# NOT RUNNABLE AS IT STANDS: it drives harness\crash_repro.ps1, which needs two scripts of the working copy that are not in this
# repository (-SessionScript, -ScenarioScript). The sampler itself (the Start-Job block below) depends on neither.
#
# One repeatable benchmark of the PC with the game (a COPY of the player's save, the same tour of areas each time),
# instrumented from outside the game: Windows' paging, the C: disk's read and write latency, the CPU's load and
# which other processes took CPU time during the run. Used before and after each PC change, so a change is kept for what it measured.
#   counters_sampler.ps1 -Name b1 -Game <folder> -SessionScript <path> -ScenarioScript <path> [-Config desk|tv] [-ExtraEnv "NAME=VALUE",...] [-ExtraIni @{...}]
#   desk: his desk rows (docked, 75%, his DLSS), no frame cap: the frame rate shows what the CPU and GPU can do.
#   tv:   what the streaming launcher sets (docked, DLSS 720p -> 1080p, the picture rows), cap 30 with 2x frame generation.
# Result: runs\<Name>.txt (and the samples in runs\<Name>.csv). It never touches his save or his options (crash_repro.ps1 puts them back).
param([Parameter(Mandatory = $true)][string]$Name, [ValidateSet('desk', 'tv')][string]$Config = 'desk', [int[]]$Areas = @(1, 2, 5, 7, 12),
    [int]$Stay = 40, [string[]]$ExtraEnv = @(), [hashtable]$ExtraIni = @{}, [Parameter(Mandatory = $true)][string]$Game,
    [Parameter(Mandatory = $true)][string]$SessionScript, [Parameter(Mandatory = $true)][string]$ScenarioScript,
    [string]$Harness = (Join-Path $PSScriptRoot "..\harness"))   # (the harness folder was a hard-coded path)
$bench = $Harness
$runs = Join-Path $PSScriptRoot "runs"; New-Item -ItemType Directory -Force $runs | Out-Null
$out = Join-Path $runs "$Name.txt"; $csv = Join-Path $runs "$Name.csv"; $stop = Join-Path $runs "$Name.stop"
Remove-Item $stop, $csv -Force -ErrorAction SilentlyContinue
if (Get-CimInstance Win32_Process -Filter "Name='hookshot.exe'" -ErrorAction SilentlyContinue) { "a game is open: not started"; return }
if ($Config -eq 'tv') {
    $ini = @{ handheld_profile = 0; resolution = 3; upscaling = 0; sharpness = 0; shadow_resolution = 3; object_detail = 200; shadow_distance = 150; foliage_distance = 150; grass_density = 200 }
    $envs = @("HOS_FPS_MAX=30", "RX_VK_FRAMEGEN_MULT=2")
} else {
    $ini = @{ handheld_profile = 0; resolution = 2; upscaling = 0; sharpness = 0 }
    $envs = @()
}
foreach ($k in $ExtraIni.Keys) { $ini[$k] = $ExtraIni[$k] }
$envs += $ExtraEnv
function Snap { $h = @{}; foreach ($p in (Get-Process)) { $s = 0.0; try { $s = $p.TotalProcessorTime.TotalSeconds } catch {}; $h["$($p.Id)|$($p.ProcessName)"] = $s }; $h }
$os = Get-CimInstance Win32_OperatingSystem
$head = "{0:dd/MM HH:mm} counters_sampler {1} ({2}; env {3}; ini {4}) | before: RAM free {5:N1} GB, commit {6:N1} of {7:N1} GB, C: free {8:N1} GB" -f (Get-Date), $Name, $Config, ($envs -join ' '),
    (($ini.Keys | Sort-Object | ForEach-Object { "$_=$($ini[$_])" }) -join ' '), ($os.FreePhysicalMemory / 1MB), (($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1MB), ($os.TotalVirtualMemorySize / 1MB), ((Get-PSDrive C).Free / 1GB)
$t0 = Get-Date
# (the sampler: raw counters by their class names, which do not change with Windows' language; every 3 s until the stop file)
$job = Start-Job -ArgumentList $csv, $stop -ScriptBlock {
    param($csv, $stop)
    "t,pin,pout,preads,avail_mb,commit_gb,rlat_ms,wlat_ms,reads,writes,rmb,wmb,cpu_util,queue" | Set-Content $csv -Encoding ascii
    $pm = $null; $pd = $null; $i = 0; $first = @{}; $last = @{}
    $inv = [Globalization.CultureInfo]::InvariantCulture   # (this Windows writes 1,5 for 1.5: the CSV's numbers with points)
    function D32($a, $b) { $x = [double]$a - [double]$b; if ($x -lt 0) { $x += 4294967296 }; $x }   # (32-bit counters wrap)
    while (-not (Test-Path $stop)) {
        try {
            # (every 15 s: each process's CPU time so far, protected ones too (the antivirus, memory compression), which Get-Process cannot read)
            if (($i++ % 5) -eq 0) {
                foreach ($p in (Get-CimInstance Win32_PerfRawData_PerfProc_Process -ErrorAction Stop)) {
                    if ($p.Name -eq '_Total' -or $p.Name -eq 'Idle') { continue }
                    $k = "$($p.IDProcess)|$($p.Name -replace '#\d+$', '')"
                    if (-not $first.ContainsKey($k)) { $first[$k] = [double]$p.PercentProcessorTime }
                    $last[$k] = [double]$p.PercentProcessorTime
                }
            }
            $m = Get-CimInstance Win32_PerfRawData_PerfOS_Memory -ErrorAction Stop
            $d = Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk -ErrorAction Stop | Where-Object { $_.Name -match 'C:' } | Select-Object -First 1
            $c = Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -Filter "Name='_Total'" -ErrorAction Stop
            if ($pm -and $pd -and $d) {
                $rb = D32 $d.AvgDisksecPerRead_Base $pd.AvgDisksecPerRead_Base; $wb = D32 $d.AvgDisksecPerWrite_Base $pd.AvgDisksecPerWrite_Base
                $rl = 0.0; if ($rb -gt 0) { $rl = (D32 $d.AvgDisksecPerRead $pd.AvgDisksecPerRead) / [double]$d.Frequency_PerfTime / $rb * 1000 }
                $wl = 0.0; if ($wb -gt 0) { $wl = (D32 $d.AvgDisksecPerWrite $pd.AvgDisksecPerWrite) / [double]$d.Frequency_PerfTime / $wb * 1000 }
                [string]::Format($inv, "{0:HH:mm:ss},{1:F0},{2:F0},{3:F0},{4:F0},{5:F1},{6:F2},{7:F2},{8:F0},{9:F0},{10:F1},{11:F1},{12:F0},{13:F0}", (Get-Date),
                    (D32 $m.PagesInputPersec $pm.PagesInputPersec), (D32 $m.PagesOutputPersec $pm.PagesOutputPersec), (D32 $m.PageReadsPersec $pm.PageReadsPersec),
                    ([double]$m.AvailableBytes / 1MB), ([double]$m.CommittedBytes / 1GB), $rl, $wl, $rb, $wb,
                    (([double]$d.DiskReadBytesPersec - [double]$pd.DiskReadBytesPersec) / 1MB), (([double]$d.DiskWriteBytesPersec - [double]$pd.DiskWriteBytesPersec) / 1MB),
                    [double]$c.PercentProcessorUtility, [double]$d.CurrentDiskQueueLength) | Add-Content $csv -Encoding ascii
            }
            $pm = $m; $pd = $d
        } catch {}
        Start-Sleep -Seconds 3
    }
    # (CPU seconds by process name between its first and last sighting: the counter is in 100 ns units)
    $by = @{}
    foreach ($k in $last.Keys) { $n = $k.Split('|')[1]; $by[$n] = [double]$by[$n] + ($last[$k] - $first[$k]) / 1e7 }
    $by.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 14 | ForEach-Object { [string]::Format($inv, "{0},{1:F1}", $_.Key, $_.Value) } | Set-Content "$csv.cpu" -Encoding ascii
}
& "$bench\crash_repro.ps1" -Name $Name -Game $Game -SessionScript $SessionScript -ScenarioScript $ScenarioScript -Ini $ini -Minutes 1 -ExtraEnv $envs -Then $Areas -Stay $Stay | Out-Null
$secs = ((Get-Date) - $t0).TotalSeconds
New-Item -ItemType File -Force $stop | Out-Null; Wait-Job $job -Timeout 20 | Out-Null; Remove-Job $job -Force; Remove-Item $stop -Force -ErrorAction SilentlyContinue
$r = @($head)
$ft = "$bench\bench\ft_$Name.txt"
if (Test-Path $ft) { $r += Get-Content $ft | Where-Object { $_ -match 'play fps|frame generation on|log: |not started|failed|not reached' } | ForEach-Object { $t = $_.Trim(); "  " + $t.Substring(0, [math]::Min(235, $t.Length)) } }
$log = "$bench\bench\$Name\log.txt"
if (Test-Path $log) {
    foreach ($p in 'program loads at create \(close\)', 'first uses waited for loads', 'hl mem: cold pages \(heaps\)', 'hl drop: ') {
        $m = Select-String -LiteralPath $log -Pattern $p | Select-Object -Last 1
        if ($m) { $r += "  " + ($m.Line -replace '^\[hos [^\]]+\] ', '').Substring(0, [math]::Min(330, ($m.Line -replace '^\[hos [^\]]+\] ', '').Length)) }
    }
}
# (the samples: decimal commas of this Windows' numbers were written as points by the format above only where the culture allows; read both)
if (Test-Path $csv) {
    $rows = @(Get-Content $csv | Select-Object -Skip 1 | ForEach-Object { , ($_ -split ',') } | Where-Object { $_.Count -ge 14 })
    function Col($i) { @($rows | ForEach-Object { [double]::Parse($_[$i], [Globalization.CultureInfo]::InvariantCulture) }) }
    function Q($xs, $p) { $s = @($xs | Sort-Object); if (-not $s.Count) { return 0 }; $s[[math]::Min($s.Count - 1, [int]($p * $s.Count))] }
    if ($rows.Count -gt 5) {
        $pin = Col 1; $pout = Col 2; $av = Col 4; $cm = Col 5; $rl = Col 6; $wl = Col 7; $rmb = Col 10; $wmb = Col 11; $cu = Col 12; $qu = Col 13
        $r += "  paging ({0} samples of 3 s): read back from disk {1:N0} MB in all (worst 3 s {2:N0} MB), written out {3:N0} MB in all (worst 3 s {4:N0} MB); RAM available median {5:N0}, lowest {6:N0} MB; commit highest {7:N1} GB" -f $rows.Count,
            (($pin | Measure-Object -Sum).Sum * 4 / 1024), ((($pin | Measure-Object -Maximum).Maximum) * 4 / 1024), (($pout | Measure-Object -Sum).Sum * 4 / 1024), ((($pout | Measure-Object -Maximum).Maximum) * 4 / 1024), (Q $av .5), ($av | Measure-Object -Minimum).Minimum, ($cm | Measure-Object -Maximum).Maximum
        $r += "  disk C: read latency median {0:N2}, p90 {1:N2}, worst {2:N1} ms | write latency median {3:N2}, p90 {4:N2}, worst {5:N1} ms | read {6:N0} MB, written {7:N0} MB in all | queue p90 {8:N0}, worst {9:N0}" -f (Q $rl .5), (Q $rl .9), ($rl | Measure-Object -Maximum).Maximum, (Q $wl .5), (Q $wl .9), ($wl | Measure-Object -Maximum).Maximum, ($rmb | Measure-Object -Sum).Sum, ($wmb | Measure-Object -Sum).Sum, (Q $qu .9), ($qu | Measure-Object -Maximum).Maximum
        $r += "  CPU load (all 6 cores): median {0:N0}%, p90 {1:N0}%, samples at 95% or more: {2} of {3}" -f (Q $cu .5), (Q $cu .9), @($cu | Where-Object { $_ -ge 95 }).Count, $cu.Count
    } else { $r += "  sampler: too few samples ($($rows.Count))" }
}
# (CPU seconds each process name took during the run; 100% = one core busy the whole run, 600% = all six)
if (Test-Path "$csv.cpu") {
    $r += ("  CPU time by process over {0:N0} s (% of one core): " -f $secs) + ((Get-Content "$csv.cpu" | ForEach-Object { $f = $_ -split ','; "{0} {1:N0}%" -f $f[0], ([double]::Parse($f[1], [Globalization.CultureInfo]::InvariantCulture) / $secs * 100) }) -join ', ')
}
$r | Set-Content $out -Encoding utf8
$r
