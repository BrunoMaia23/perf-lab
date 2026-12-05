# Ported from a private working copy, not re-run after porting. (stop_run.ps1; every edit is listed in docs/PORTING.md)
# Closes the test's game as a player would (its window's close), and puts the player's options file back.
# Only a game the tests started (it has --user <test saves> on its command line) is closed: the player's own game is never touched.
param([string]$Name = "", [int]$Tail = 0)
$mine = @(Get-CimInstance Win32_Process -Filter "Name='hookshot.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match '--user' })
if ($mine.Count) {
    foreach ($m in $mine) {
        $p = Get-Process -Id $m.ProcessId -ErrorAction SilentlyContinue
        if (-not $p) { continue }
        $ws = [math]::Round($p.WorkingSet64 / 1MB); $pm = [math]::Round($p.PrivateMemorySize64 / 1MB)
        "before close: working set $ws MB, private $pm MB, cpu $([math]::Round($p.CPU)) s, threads $($p.Threads.Count)"
        $null = $p.CloseMainWindow()
        if (-not $p.WaitForExit(30000)) { "did not exit in 30 s: killed"; $p.Kill() } else { "closed cleanly at $(Get-Date -Format HH:mm:ss)" }
    }
} elseif (Get-Process hookshot -ErrorAction SilentlyContinue) {
    "a game is running that the tests did not start (the player's own): left alone"
} else { "hookshot is not running" }
& (Join-Path $PSScriptRoot "state_guard.ps1") -Restore
if ($Name -and $Tail) { Get-Content (Join-Path $PSScriptRoot "bench\$Name\log.txt") -Tail $Tail }
