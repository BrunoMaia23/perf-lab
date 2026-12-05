# Ported from a private working copy, not re-run after porting. (tvset.ps1; every edit is listed in docs/PORTING.md)
# NOT RUNNABLE AS IT STANDS: it calls two scripts of the working copy that are not in this repository, given here as
# -SessionScript (opens and closes the game in the production configuration) and -ScenarioScript (drives the areas of a run).
#
# After the audit: the scenario script alone runs a 1280x720 background window with frame generation off (GPU 17-18 ms a
# frame); the player's own sessions are 1920x1080 fullscreen with frame generation 2x and pacing (GPU 31-33 ms, 22.6-24.2 fps
# median in play). This is the area tour IN THE PRODUCTION CONFIGURATION: the game is opened by the session script as the player's
# launcher opens it (fullscreen 1080p, FG 2x, pacing, his hookshot_env.txt, a COPY of his newest save), then the scenario script
# -Attach goes through the areas, then it is closed.
# Design, also from the audit: a warm-up tour first (the first tour after a real session is slow), the base repeated between the
# variants (A B C A B C A), and under 2 fps on the mean of the areas counted as no difference.
#   plan_runner.ps1 -Set <name of a plan in -PlanFile> -Game <folder> -SessionScript <path> -ScenarioScript <path>
#   output: bench\plan_<Set>.txt
param([Parameter(Mandatory = $true)][string]$Set,
    [Parameter(Mandatory = $true)][string]$Game,             # the build folder of the runs that name none (was a hard-coded path)
    [Parameter(Mandatory = $true)][string]$SessionScript,    # (was "$scr\ensaio.ps1", not included)
    [Parameter(Mandatory = $true)][string]$ScenarioScript,   # (was "$scr\tour.ps1", not included)
    [string]$PlanFile = (Join-Path $PSScriptRoot "plans.example.psd1"),
    [int[]]$Areas = @(0, 1, 2, 3, 4, 5, 7, 8, 9, 12, 14), [int]$Stay = 24)
$scr = $PSScriptRoot; Set-Location $scr
$out = "$scr\bench\plan_$Set.txt"
function Say($t) { ("{0:HH:mm:ss} {1}" -f (Get-Date), $t) | Add-Content $out }
function HisGame { [bool](Get-CimInstance Win32_Process -Filter "Name='hookshot.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -notmatch '--user' }) }
# (the plans were a table inside the working copy's script, 9 of them, built from the player's own folders and options; here they
# are data: each run is @{ Name; Ini = @{ option = value }; Env = @("NAME=VALUE"); Game = <folder, optional>; NoEnv = $true, optional })
$plans = Import-PowerShellDataFile -LiteralPath $PlanFile
if (-not $plans.ContainsKey($Set)) { throw "no such set: $Set" }
foreach ($r in $plans[$Set]) {
    if (HisGame) { Say "the player's game is open: stopping here"; break }
    $gm = if ($r.Game) { $r.Game } else { $Game }
    $env:HS_GAME = $gm
    Say "run $($r.Name) ($($gm | Split-Path -Leaf); $(($r.Ini.Keys | Sort-Object | ForEach-Object { "$_=$($r.Ini[$_])" }) -join ' ') $(($r.Env | Where-Object { $_ -notmatch '__GL' }) -join ' '))"
    try {
        # (NoEnv: his hookshot_env.txt is not read, because the file wins over a run's own value of the same switch; the run then
        # carries every line of the file it wants to keep)
        if ($r.NoEnv) { $s = & $SessionScript -Phase start -Name $r.Name -Minutes 0.3 -Game $gm -Ini $r.Ini -ExtraEnv $r.Env -NoGameEnv *>&1 | ForEach-Object { "$_" } }
        else { $s = & $SessionScript -Phase start -Name $r.Name -Minutes 0.3 -Game $gm -Ini $r.Ini -ExtraEnv $r.Env *>&1 | ForEach-Object { "$_" } }
        $s | Where-Object { $_ -match 'title after|did not load|already running' } | ForEach-Object { "    " + $_ } | Add-Content $out
        & $ScenarioScript -Name $r.Name -Areas $Areas -Stay $Stay -Attach -NoStop *>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match '^\d\d |not reached|ended|not running' } | ForEach-Object { "    " + $_.Substring(0, [math]::Min(250, $_.Length)) } | Add-Content $out
        $e = & $SessionScript -Phase stop -Name $r.Name -Game $gm *>&1 | ForEach-Object { "$_" }
        $e | Where-Object { $_ -match 'play fps|frame generation on|VRAM|working set at the end|vcores|ini back' } | ForEach-Object { "    " + $_.Trim().Substring(0, [math]::Min(230, $_.Trim().Length)) } | Add-Content $out
    } catch { Say "run $($r.Name) failed: $_" }
    & "$scr\run_stop.ps1" | Out-Null
    & "$scr\state_guard.ps1" -Restore
    # (a test must never leave the game's "load every program at start" marker in the player's folder: 4-5 GB at every start)
    foreach ($mk in @(Get-ChildItem "$gm\cache", $gm -Filter "hookshot_load_start.txt*" -File -Force -ErrorAction SilentlyContinue)) { Say "the run left $($mk.Name): removed"; Remove-Item $mk.FullName -Force }
    Start-Sleep -Seconds 20
}
Say "plan $Set finished; ini $((Get-FileHash "$Game\hookshot_options.ini").Hash.Substring(0, 12))"
