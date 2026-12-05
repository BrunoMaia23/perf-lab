# Ported from a private working copy, not re-run after porting. (ft_repro.ps1; every edit is listed in docs/PORTING.md)
# NOT RUNNABLE AS IT STANDS: it calls two scripts of the working copy that are not in this repository, given here as
# -SessionScript (opens and closes the game in the production configuration) and -ScenarioScript (drives the areas of a run).
#
# The game fell twice in a row during a long session: an access violation, at the second Windows said it
# was out of virtual memory (System event 26), and a GPU loss 150 s after the next start (nvlddmkm 153).
# This opens the game as his DESK shortcut does (docked, 75%, frame generation 2x, no cap) on a COPY of his newest save, which
# loads where he is, walks there for -Minutes, optionally goes through -Then areas (indexes of the scenario script), closes it,
# and says what the log holds: a loss, a crash, memory, video memory, frame rate.
#   crash_repro.ps1 -Name ft1 -Game <folder> -SessionScript <path> -ScenarioScript <path> [-Ini @{...}] [-Minutes 5] [-ExtraEnv ...] [-Then 10,23]
#   result: bench\ft_<Name>.txt
param([string]$Name = "ft1", [Parameter(Mandatory = $true)][string]$Game,
    [Parameter(Mandatory = $true)][string]$SessionScript,    # (was "$scr\ensaio.ps1", not included)
    [Parameter(Mandatory = $true)][string]$ScenarioScript,   # (was "$scr\tour.ps1", not included)
    [hashtable]$Ini = @{ handheld_profile = 0; resolution = 2; upscaling = 0; sharpness = 0 }, [double]$Minutes = 5,
    [string[]]$ExtraEnv = @(), [int[]]$Then = @(), [int]$Stay = 30)
$scr = $PSScriptRoot; Set-Location $scr
$out = "$scr\bench\ft_$Name.txt"
function Say($t) { ("{0:HH:mm:ss} {1}" -f (Get-Date), $t) | Add-Content $out }
Set-Content $out ("{0:HH:mm:ss} crash_repro {1} ({2}; {3}; {4} min; env {5})" -f (Get-Date), $Name, (Split-Path $Game -Leaf), (($Ini.Keys | Sort-Object | ForEach-Object { "$_=$($Ini[$_])" }) -join ' '), $Minutes, ($ExtraEnv -join ' '))
if (Get-CimInstance Win32_Process -Filter "Name='hookshot.exe'" -ErrorAction SilentlyContinue) { Say "a game is open: not started"; return }
$os = Get-CimInstance Win32_OperatingSystem
Say ("before: RAM free {0:N1} GB, commit {1:N1} of {2:N1} GB" -f ($os.FreePhysicalMemory / 1MB), (($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1MB), ($os.TotalVirtualMemorySize / 1MB))
$env:HS_GAME = $Game
$envs = @("__GL_SHADER_DISK_CACHE_PATH=$Game-glcache") + $ExtraEnv
try {
    & $SessionScript -Phase start -Name $Name -Minutes $Minutes -Game $Game -Ini $Ini -ExtraEnv $envs -NoGameEnv *>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match 'title after|did not load|already running|walked' } | ForEach-Object { "    " + $_ } | Add-Content $out
    if ($Then.Count) {
        & $ScenarioScript -Name $Name -Areas $Then -Stay $Stay -Attach -NoStop *>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match '^\d\d |not reached|ended|not running' } | ForEach-Object { "    " + $_.Substring(0, [math]::Min(230, $_.Length)) } | Add-Content $out
    }
    $os = Get-CimInstance Win32_OperatingSystem
    Say ("at the end of the walk: RAM free {0:N1} GB, commit {1:N1} of {2:N1} GB; game alive {3}" -f ($os.FreePhysicalMemory / 1MB), (($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1MB), ($os.TotalVirtualMemorySize / 1MB), [bool](Get-Process hookshot -ErrorAction SilentlyContinue))
    & $SessionScript -Phase stop -Name $Name -Game $Game *>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match 'play fps|frame generation on|VRAM|working set at the end|vcores|ini back' } | ForEach-Object { "    " + $_.Trim().Substring(0, [math]::Min(230, $_.Trim().Length)) } | Add-Content $out
} catch { Say "failed: $_" }
& "$scr\run_stop.ps1" | Out-Null
& "$scr\state_guard.ps1" -Restore
# (a test must never leave the game's "load every program at start" marker in the player's folder: 4-5 GB at every start)
foreach ($mk in @(Get-ChildItem "$Game\cache", $Game -Filter "hookshot_load_start.txt*" -File -Force -ErrorAction SilentlyContinue)) { Say "the run left $($mk.Name) ($((Get-Content $mk.FullName -TotalCount 1).Substring(0, 80))...): removed"; Remove-Item $mk.FullName -Force }
$log = "$scr\bench\$Name\log.txt"
if (Test-Path $log) {
    $lost = @(Select-String -Path $log -Pattern 'DEVICE_LOST|device lost: reading').Count
    $crash = @(Select-String -Path $log -Pattern '\] CRASH: exception').Count
    $limit = @(Select-String -Path $log -Pattern 'commit limit near').Count
    $mem = Select-String -Path $log -Pattern 'vk: memory: working set (\d+) MB \(peak (\d+)\), private (\d+) MB' | ForEach-Object { [int]$_.Matches[0].Groups[3].Value }
    $vram = Select-String -Path $log -Pattern 'vk: VRAM: (\d+) MB used of (\d+) MB allowed.*textures (\d+) MB \(budget (\d+) MB\)'
    $over = @($vram | Where-Object { [int]$_.Matches[0].Groups[3].Value -gt [int]$_.Matches[0].Groups[4].Value }).Count
    $vmax = ($vram | ForEach-Object { [int]$_.Matches[0].Groups[1].Value } | Measure-Object -Maximum).Maximum
    $maps = @(Select-String -Path $log -Pattern 'map "?([A-Za-z_]+)"? ' -AllMatches | ForEach-Object { $_.Matches | ForEach-Object { $_.Groups[1].Value } } | Where-Object { $_ -match '_' } | Select-Object -Unique)
    Say ("log: GPU lost {0}, crash {1}, commit-limit lines {2}; private max {3} MB; VRAM max {4} MB, textures over their budget in {5} of {6} readings; maps: {7}" -f $lost, $crash, $limit, ($mem | Measure-Object -Maximum).Maximum, $vmax, $over, @($vram).Count, ($maps -join ', '))
    if ($lost -or $crash) { Select-String -Path $log -Pattern 'CRASH: exception|device lost: \d+ checkpoints|stage 0x1: marker|FATAL|timed out|failed \(-' | Select-Object -First 8 | ForEach-Object { "    " + $_.Line.Substring(0, [math]::Min(220, $_.Line.Length)) } | Add-Content $out }
} else { Say "no log" }
Say "crash_repro $Name finished; ini $((Get-FileHash "$Game\hookshot_options.ini").Hash.Substring(0, 12))"
