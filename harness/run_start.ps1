# Ported from a private working copy, not re-run after porting. (start_run.ps1; every edit is listed in docs/PORTING.md)
# Starts one measured run of the game in a background window (no focus taken, muted), logging to the run's folder.
param(
    [Parameter(Mandatory = $true)][string]$Name,
    [string[]]$Set = @(),            # extra NAME=VALUE lines for this run
    [string]$InputScript = "",       # HOS_INPUT_SCRIPT
    [string]$Priority = "Normal",    # Normal | High
    [int]$ShotEvery = 300,
    [switch]$Foreground,             # a normal window in front instead of behind
    [switch]$UseGameEnv,             # the player's own hookshot_env.txt is read (the run's switches go in the process environment)
    [string]$User = "benchuser",     # the test saves' folder (in this folder): never the player's own
    [string]$Game = $env:HS_GAME     # the game's folder (the working copy fell back to a hard-coded path here)
)
$ErrorActionPreference = "Stop"
if (-not $Game) { throw "give -Game <the game's folder> or set HS_GAME" }
$scr = $PSScriptRoot
$run = Join-Path $scr "bench\$Name"
if (Get-Process hookshot -ErrorAction SilentlyContinue) { throw "hookshot is already running" }
New-Item -ItemType Directory -Force -Path $run, (Join-Path $run "shots") | Out-Null
$userDir = Join-Path $scr $User
if (-not (Test-Path $userDir)) {
    New-Item -ItemType Directory -Force -Path $userDir | Out-Null
    Copy-Item -Recurse -Force (Join-Path $game "user\save") (Join-Path $userDir "save")
}
$live = Join-Path $run "live.txt"
Set-Content -Path $live -Value "" -NoNewline -Encoding ascii
$lines = @(
    "HOOKSHOT_NO_UPDATE_CHECK=1",
    # (later versions: the game copies its saves to %LOCALAPPDATA%\Hookshot\save-backups at each start and save, and an
    # empty save folder gets the newest copy back. A test's saves must never become that copy: both off in every test run.)
    "HOS_SAVE_BACKUP=0",
    "HOS_SAVE_RESTORE=0",
    # (later versions: the game starts a second hookshot.exe, "--crash-watch", that shows a window after a crash. Not in test runs: the
    # scripts tell a test's game from the player's by --user on the command line, and the watcher has none)
    "HOS_CRASH_WATCH=0",
    # (shader programs loaded when the game makes them, as the player's own env file says now. Without this a test's slow
    # moment decides: once a screenshot run left cache\hookshot_load_start.txt in the game's folder and every start after it,
    # real sessions too, loaded all programs before the title: 4-5 GB more memory. A run that wants the other mode sets start.)
    "RX_VK_LOAD=create",
    "HOS_AUDIO=0",   # (no audio device opened: HOS_AUDIO_MUTE set the program's volume to 0 in Windows' mixer, which Windows keeps for the player's own game too)
    "HOS_WINDOW_SIZE=1280x720",
    "HOS_INPUT_SCRIPT_BACKGROUND=1",
    "HOS_INPUT_LIVE=$live",
    "RX_VK_SHOTS=$(Join-Path $run 'shots')",
    "RX_VK_SHOT_EVERY=$ShotEvery"
)
if (-not $Foreground) { $lines += "HOS_WINDOW_NOACTIVATE=1" }
if ($InputScript) { $lines += "HOS_INPUT_SCRIPT=$InputScript" }
$lines += $Set
$envFile = Join-Path $run "env.txt"
Set-Content -Path $envFile -Value $lines -Encoding ascii
$log = Join-Path $run "log.txt"
$names = @()
if ($UseGameEnv) {
    Remove-Item Env:HOS_ENV_FILE -ErrorAction SilentlyContinue
    foreach ($l in $lines) { $i = $l.IndexOf('='); $names += $l.Substring(0, $i); [Environment]::SetEnvironmentVariable($l.Substring(0, $i), $l.Substring($i + 1), 'Process') }
} else { $env:HOS_ENV_FILE = $envFile }
$exe = if (Test-Path "$game\bin\hookshot.exe") { "$game\bin\hookshot.exe" } else { "$game\hookshot.exe" }
$cmd = '"{0}" --user "{1}" 2> "{2}"' -f $exe, $userDir, $log
Start-Process -FilePath "cmd.exe" -ArgumentList "/c", "`"$cmd`"" -WindowStyle Hidden | Out-Null
foreach ($n in $names) { [Environment]::SetEnvironmentVariable($n, $null, 'Process') }   # (not left for the next run of this shell)
Remove-Item Env:HOS_ENV_FILE -ErrorAction SilentlyContinue
$p = $null
foreach ($i in 1..40) { Start-Sleep -Milliseconds 250; $p = Get-Process hookshot -ErrorAction SilentlyContinue; if ($p) { break } }
if (-not $p) { throw "hookshot did not start; log: $(Get-Content $log -ErrorAction SilentlyContinue | Select-Object -First 5)" }
if ($Priority -eq "High") { $p.PriorityClass = "High" }
"started $Name pid $($p.Id) priority $($p.PriorityClass) at $(Get-Date -Format HH:mm:ss)"
