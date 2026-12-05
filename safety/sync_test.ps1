# Ported from a private working copy (save_sync_test.ps1). Ported file; every edit is listed in docs/PORTING.md.
# Tests sync.ps1 on throwaway folders (never the player's): every case the two launchers can meet.
#   sync_test.ps1        prints PASS/FAIL per case and a total; exit code 1 on any failure
$ErrorActionPreference = "Stop"
$sync = Join-Path $PSScriptRoot "sync.ps1"
$root = Join-Path ([System.IO.Path]::GetTempPath()) ("save_sync_test_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$homeDir = Join-Path $root "HS-2011\user\save"; $here = Join-Path $root "HS-NEW\user\save"; $bak = Join-Path $root "bak"
$other = Join-Path $root "HS-OTHER\user\save"   # (another build folder; never a real one here)
$fails = 0; $n = 0
function Check([string]$name, [bool]$ok, [string]$detail = "") { $script:n++; if ($ok) { "PASS $name" } else { $script:fails++; "FAIL $name $detail" } }
function Put([string]$dir, [string]$rel, [string]$text, [datetime]$t) { $p = Join-Path $dir $rel; New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; [System.IO.File]::WriteAllText($p, $text); (Get-Item -LiteralPath $p).LastWriteTime = $t }
function Listing([string]$d) { if (-not (Test-Path -LiteralPath $d)) { return "<none>" }; $r = (Resolve-Path -LiteralPath $d).Path.TrimEnd('\'); (Get-ChildItem -LiteralPath $r -Recurse -File | ForEach-Object { $_.FullName.Substring($r.Length) + "=" + [System.IO.File]::ReadAllText($_.FullName) + "@" + $_.LastWriteTime.ToString('s') } | Sort-Object) -join ";" }
function Run([string]$mode, [int]$keep = 40) { & $sync -Mode $mode -Here $here -SaveHome $homeDir -Others @($other) -Bak $bak -Keep $keep }
function Leftovers { @(Get-ChildItem (Split-Path $here) -Directory -ErrorAction SilentlyContinue) + @(Get-ChildItem (Split-Path $homeDir) -Directory -ErrorAction SilentlyContinue) | Where-Object { $_.Name -match '\.(new|old)_' } }
$t1 = [datetime]"2026-11-14 12:00:00"; $t2 = [datetime]"2026-11-15 20:00:00"; $t3 = [datetime]"2026-11-15 21:00:00"; $t4 = [datetime]"2026-11-16 10:00:00"
try {
    # the player's save at home, as now: files at the top and in a subfolder
    Put $homeDir "progress.sav" "P1" $t1; Put $homeDir "option.sav" "O1" $t1; Put $homeDir "sub\caption.sav" "C1" $t1
    $before = Listing $homeDir

    $m = Run in
    Check "1 in, folder empty: home copied" ((Listing $here) -eq $before -and $m -match 'copiado para HS-NEW') $m
    Check "1b home untouched" ((Listing $homeDir) -eq $before)
    Check "1c timestamps kept" ((Get-Item (Join-Path $here "progress.sav")).LastWriteTime -eq $t1)

    $m = Run in
    Check "2 in again: nothing copied" ($m -match 'ja tem o mais novo' -and (Listing $here) -eq $before) $m

    $m = Run out
    Check "3 out after a session that saved nothing: home as it was" ($m -match 'nada novo' -and (Listing $homeDir) -eq $before) $m

    # a TV session that saved: one file changed, one new
    Put $here "progress.sav" "P2" $t2; Put $here "sub\new.sav" "N2" $t2
    $session = Listing $here
    $bakBefore = @(Get-ChildItem $bak -Directory -ErrorAction SilentlyContinue).Count
    $m = Run out
    Check "4 out after a save: home gets it" ((Listing $homeDir) -eq $session -and $m -match 'copiado de volta para HS-2011') $m
    $nb = @(Get-ChildItem $bak -Directory | Sort-Object Name | Select-Object -Last 1)
    Check "4b the old home is in the backup" ($nb.Count -eq 1 -and (Listing $nb[0].FullName) -eq $before -and @(Get-ChildItem $bak -Directory).Count -eq $bakBefore + 1)
    Check "4c no .new/.old folders left" (@(Leftovers).Count -eq 0)

    $m = Run in
    Check "5 in after out: nothing copied" ($m -match 'ja tem o mais novo' -and (Listing $here) -eq $session) $m

    # a session whose copy back never ran (power cut): the next start heals home first
    Put $here "progress.sav" "P3" $t3
    $session3 = Listing $here
    $m = Run in
    Check "6 in heals home from the newer folder" ((Listing $homeDir) -eq $session3 -and (Listing $here) -eq $session3 -and $m -match 'era mais novo') $m

    # the player saved on the PC with the oldest build (home newer): the folder gets it, its own copy backed up
    Put $homeDir "progress.sav" "P4" $t4
    $home4 = Listing $homeDir
    $m = Run in
    Check "7 in when home is newer: folder replaced" ((Listing $here) -eq $home4 -and $m -match 'copiado para HS-NEW') $m
    $nb = Get-ChildItem $bak -Directory | Sort-Object Name | Select-Object -Last 1
    Check "7b the folder's old save is in the backup" ((Listing $nb.FullName) -eq $session3)

    # a folder with no save yet, out: nothing happens to home
    $hereSaved = $here; Remove-Item $here -Recurse -Force
    $m = Run out
    Check "8 out with no save in the folder: home untouched" ($m -match 'nenhum save' -and (Listing $homeDir) -eq $home4) $m

    # no save at home at all (first ever start): nothing breaks
    $homeSaved = Listing $homeDir; Rename-Item $homeDir "save_hidden"
    $m = Run in
    Check "9 in with no save at home: nothing" ($m -match 'nenhum save em HS-2011' -and -not (Test-Path $here)) $m
    Rename-Item (Join-Path (Split-Path $homeDir) "save_hidden") "save"

    $m = & $sync -Mode in -Here $homeDir -SaveHome $homeDir -Others @($other) -Bak $bak
    Check "10 same folder: nothing" ($m -match 'mesma pasta' -and $m -notmatch 'era mais novo') $m

    # the backup folder is pruned to -Keep
    foreach ($i in 1..4) { Put $homeDir "progress.sav" "P5_$i" ($t4.AddMinutes($i)); $null = Run in 3 }
    Check "11 backups pruned to Keep" (@(Get-ChildItem $bak -Directory).Count -le 3) "count $(@(Get-ChildItem $bak -Directory).Count)"
    Check "11b folder holds the last save" ([System.IO.File]::ReadAllText((Join-Path $here "progress.sav")) -eq "P5_4")

    # (review) the fallback: a session in another build folder whose copy back never ran, then the oldest build opened, whose
    # folder IS home: home must get that progress before the game starts, not say "same folder"
    $t5 = $t4.AddHours(2)
    Put $other "progress.sav" "OTHER" $t5; Put $other "option.sav" "O1" $t1
    $otherL = Listing $other
    $m = & $sync -Mode in -Here $homeDir -SaveHome $homeDir -Others @($other) -Bak $bak -Keep 40
    Check "13 fallback to home heals from a newer build folder" ((Listing $homeDir) -eq $otherL -and $m -match 'HS-OTHER .*era mais novo' -and $m -match 'mesma pasta') $m
    $nb = Get-ChildItem $bak -Directory | Sort-Object Name | Select-Object -Last 1
    Check "13b home's previous save is in the backup" ($nb.Name -match 'in-cura_HS-2011' -and [System.IO.File]::ReadAllText((Join-Path $nb.FullName "progress.sav")) -eq "P5_4")
    Check "13c the other folder untouched" ((Listing $other) -eq $otherL)

    # another build folder newer than both home and the folder opened: home heals from it, then the opened folder gets it
    $t6 = $t5.AddHours(1)
    Put $other "progress.sav" "OTHER2" $t6
    $other2 = Listing $other
    $m = Run in
    Check "14 a newer third folder reaches home and the opened folder" ((Listing $homeDir) -eq $other2 -and (Listing $here) -eq $other2 -and $m -match 'era mais novo' -and $m -match 'copiado para HS-NEW') $m

    # a swap cut short between its renames (home missing, its .old_ copy beside it): put back at the next run
    $homeNow = Listing $homeDir
    Rename-Item -LiteralPath $homeDir -NewName "save.old_20261115_180000_000"
    $m = Run out
    Check "15 a missing home comes back from its .old_ copy" ((Listing $homeDir) -eq $homeNow -and $m -match 'voltou da copia' -and @(Leftovers).Count -eq 0) $m

    # out with the opened folder being home: nothing
    $m = & $sync -Mode out -Here $homeDir -SaveHome $homeDir -Others @($other) -Bak $bak
    Check "16 out on the same folder: nothing" ($m -match 'mesma pasta' -and (Listing $homeDir) -eq $homeNow) $m

    # (review) a fork: after a sync, progress on BOTH sides (a copy back that never ran, then the oldest build opened outside the
    # shortcuts): the newer side wins as before, but the side it replaces is kept in a _FORK backup that the pruning never deletes
    $m = Run in   # (both equal after this: the base is recorded)
    Check "17a no _FORK backup in the normal runs above" (@(Get-ChildItem $bak -Directory | Where-Object { $_.Name -match '_FORK' }).Count -eq 0)
    $t7 = $t6.AddHours(1); $t8 = $t7.AddHours(1)
    Put $here "progress.sav" "HERE_FORK" $t7      # (progress in the build folder, not copied back)
    Put $homeDir "progress.sav" "HOME_FORK" $t8   # (and later progress at home)
    $homeFork = Listing $homeDir
    $m = Run in 1
    $fk = @(Get-ChildItem $bak -Directory | Where-Object { $_.Name -match '_FORK$' })
    Check "17 fork: the replaced side kept in a _FORK backup and the note says so" ($fk.Count -eq 1 -and [System.IO.File]::ReadAllText((Join-Path $fk[0].FullName "progress.sav")) -eq "HERE_FORK" -and $m -match 'ATENCAO' -and (Listing $here) -eq $homeFork) $m
    foreach ($i in 1..3) { Put $homeDir "progress.sav" "P9_$i" ($t8.AddMinutes($i)); $null = Run in 1 }
    Check "17b the _FORK backup survives the pruning" (@(Get-ChildItem $bak -Directory | Where-Object { $_.Name -match '_FORK$' }).Count -eq 1 -and @(Get-ChildItem $bak -Directory | Where-Object { $_.Name -notmatch '_FORK$' }).Count -le 1)
    $m = Run out
    Check "17c the next normal run says nothing about a fork" ($m -notmatch 'ATENCAO') $m

    # a path with spaces and accents, as synced desktop folders have (the name built from its code, as this file is read as ANSI)
    $homeDir = Join-Path $root "$([char]0x00C1)rea de Trabalho\HS-2011\user\save"; $here = Join-Path $root "Jogos novos\HS-MAIN\user\save"
    $other = Join-Path $root "Jogos novos\HS-2100\user\save"
    Put $homeDir "progress.sav" "S1" $t1
    $m = Run in
    Check "12 paths with spaces and accents" ((Listing $here) -eq (Listing $homeDir) -and $m -match 'copiado para HS-MAIN' -and $homeDir -match [char]0x00C1) $m
    Check "12b no .new/.old folders left" (@(Leftovers).Count -eq 0)
} catch { $fails++; "FAIL exception: $_ at $($_.InvocationInfo.ScriptLineNumber)" }
finally { Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue }
"{0} of {1} checks passed" -f ($n - $fails), $n
if ($fails) { exit 1 }
