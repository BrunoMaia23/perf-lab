# Ported from a private working copy, not re-run after porting. (ini_guard.ps1; every edit is listed in docs/PORTING.md)
# The player's hookshot_options.ini is kept aside while a test run uses its own rows, and put back when the run's game closes.
# (A tour once left its test rows in the file, and the game the player then started came up without frame generation.)
#   state_guard.ps1 -Save      before a test writes its options (a save already pending is kept: it is the player's)
#   state_guard.ps1 -Restore   after the test's game closed; also by the launcher, in case a test ended without it
# The mark holds the path of the file that was saved: the restore goes back to that file, whatever HS_GAME says by then
# (a restore from a shell without HS_GAME once put the new folder's file into the old folder and left the new one in test mode).
param([switch]$Save, [switch]$Restore, [string]$Game = $env:HS_GAME)   # (-Game: the working copy fell back to a hard-coded path here)
$ini = if ($Game) { Join-Path $game "hookshot_options.ini" } else { "" }
$kept = Join-Path $PSScriptRoot "hookshot_options.ini.before_test"
$mark = Join-Path $PSScriptRoot "TEST_INI_ACTIVE"
if ($Save) {
    if (-not $ini) { throw "give -Game <the game's folder> or set HS_GAME" }
    if (-not (Test-Path $mark)) {
        Copy-Item $ini $kept -Force
        Set-Content $mark -Value $ini -Encoding utf8
    }
}
if ($Restore) {
    if ((Test-Path $mark) -and (Test-Path $kept)) {
        $to = (Get-Content $mark -TotalCount 1 -Encoding utf8).Trim()
        if (-not ($to -like "*hookshot_options.ini")) { $to = $ini }   # (a mark of the old kind: a date)
        Copy-Item $kept $to -Force
        Remove-Item $mark -Force
    }
}
