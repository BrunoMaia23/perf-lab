# Ported from a private working copy (save_sync.ps1). Ported file; every edit is listed in docs/PORTING.md.
# The player's save between its home (<home>\user\save in the working copy: the folder the oldest build and the fallback
# launcher read it from) and the build folder a launcher opens (<folder>\user\save). Used by the two launchers (not included).
#   sync.ps1 -Mode in  -Here <folder>\user\save -SaveHome <home>   before the application starts: home -> here when home is newer.
#                                                      First, if any build folder (here, or one of -Others) holds newer progress
#                                                      than home (a copy back that never ran: power cut, reboot, launcher killed),
#                                                      home gets it, also when the folder opened now is home itself (the fallback)
#   sync.ps1 -Mode out -Here <folder>\user\save -SaveHome <home>   after the application exits: here -> home when here is newer
# Every replacement: the destination is copied to -Bak\<stamp>_<mode>_<folder> first; the new copy is written
# beside the destination, flushed to disk and checked (same files, sizes, contents) before it takes the destination's place, with
# retries and a way back if Windows refuses a rename (a file held open by the antivirus or the indexer); the old one goes only after
# that, and only because the backup holds it. A folder left missing by an interrupted swap is put back from its .old_ copy at the
# next run. Nothing is deleted without a backup. The newest -Keep backups are kept (~1 per session that saved).
# Prints one line for the launcher's log; throws when it cannot do its job (the launchers then do not open the application).
# The messages are in Portuguese, as in the working copy: sync_test.ps1 matches them, so the two change together or not at all.
# Tested by sync_test.ps1.
param(
    [Parameter(Mandatory = $true)][ValidateSet('in', 'out')][string]$Mode,
    [Parameter(Mandatory = $true)][string]$Here,
    [Parameter(Mandatory = $true)][string]$SaveHome,
    [string[]]$Others = @(),
    [string]$Bak = (Join-Path $PSScriptRoot "saves_bak"),
    [int]$Keep = 200
)
$ErrorActionPreference = "Stop"
function Newest([string]$d) {
    if (-not (Test-Path -LiteralPath $d)) { return [datetime]::MinValue }
    $f = Get-ChildItem -LiteralPath $d -Recurse -File -Force | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($f) { $f.LastWriteTime } else { [datetime]::MinValue }
}
function Listing([string]$d) {
    $root = (Resolve-Path -LiteralPath $d).Path.TrimEnd('\')
    @(Get-ChildItem -LiteralPath $root -Recurse -File -Force | ForEach-Object { "{0}|{1}|{2}" -f $_.FullName.Substring($root.Length), $_.Length, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash } | Sort-Object)
}
function Same([string]$a, [string]$b) { ((Listing $a) -join "`n") -ceq ((Listing $b) -join "`n") }
function Folder([string]$d) { Split-Path (Split-Path (Split-Path $d)) -Leaf }   # (...\<folder>\user\save -> <folder>)
function Retry([scriptblock]$op) { for ($i = 1; ; $i++) { try { & $op; return } catch { if ($i -ge 20) { throw }; Start-Sleep -Milliseconds 500 } } }
# (the copy's data on the disk before the old copy goes: a power cut right after a sync must not leave files that read as zeros)
function Flush-Tree([string]$d) {
    Get-ChildItem -LiteralPath $d -Recurse -File -Force | ForEach-Object {
        $fs = [System.IO.File]::Open($_.FullName, 'Open', 'ReadWrite', 'ReadWrite'); try { $fs.Flush($true) } finally { $fs.Dispose() }
    }
}
# (a swap cut short between its two renames leaves the folder missing and its .old_ copy beside it: put it back)
function Repair([string]$d) {
    $parent = Split-Path $d; $leaf = Split-Path $d -Leaf
    if (-not (Test-Path -LiteralPath $parent)) { return "" }
    $olds = @(Get-ChildItem -LiteralPath $parent -Directory -Force | Where-Object { $_.Name -like "$leaf.old_*" } | Sort-Object Name -Descending)
    if (-not (Test-Path -LiteralPath $d) -and $olds.Count) {
        Retry { Rename-Item -LiteralPath $olds[0].FullName -NewName $leaf }
        return "$(Folder $d) estava sem a pasta do save e voltou da copia $($olds[0].Name); "
    }
    return ""
}
# (review: "fork") After each run that leaves a build folder equal to home, its listing is kept in saves_bak\base_<folder>.txt.
# A replacement where BOTH sides changed since then (progress made on each side: a copy back that never ran, then the application
# opened outside the launchers) keeps the side it replaces in a backup marked _FORK, which the pruning never deletes, and says so.
function Base-File([string]$d) { Join-Path $Bak "base_$(Folder $d).txt" }
function Text-Of([string]$d) { if (Test-Path -LiteralPath $d) { (Listing $d) -join "`n" } else { "" } }
function Keep-Base([string]$d) {
    if ((Test-Path -LiteralPath $d) -and (Test-Path -LiteralPath $SaveHome) -and (Same $d $SaveHome)) {
        New-Item -ItemType Directory -Force -Path $Bak | Out-Null
        [System.IO.File]::WriteAllText((Base-File $d), (Text-Of $d))
    }
}
$script:forkNote = ""
function Copy-Checked([string]$src, [string]$dst, [string]$tag, [string]$pair) {
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss_fff"
    New-Item -ItemType Directory -Force -Path $Bak | Out-Null
    $fork = $false
    if ($pair -and (Test-Path -LiteralPath (Base-File $pair)) -and (Test-Path -LiteralPath $dst)) {
        $base = [System.IO.File]::ReadAllText((Base-File $pair))
        $fork = ((Text-Of $src) -cne $base) -and ((Text-Of $dst) -cne $base)
    }
    if (Test-Path -LiteralPath $dst) {
        $b = Join-Path $Bak "$stamp`_$tag`_$(Folder $dst)$(if ($fork) { '_FORK' })"
        if ($fork) { $script:forkNote = " ATENCAO: havia progresso nos dois lados desde a ultima copia; o de $(Folder $dst) ficou guardado em saves_bak\$(Split-Path $b -Leaf) (nunca apagado)." }
        Copy-Item -LiteralPath $dst -Destination $b -Recurse
        Flush-Tree $b
        if (-not (Same $dst $b)) { throw "the backup of $dst differs from it: nothing replaced" }
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    $tmp = "$dst.new_$stamp"
    Copy-Item -LiteralPath $src -Destination $tmp -Recurse
    Flush-Tree $tmp
    if (-not (Same $src $tmp)) { Remove-Item -LiteralPath $tmp -Recurse -Force; throw "the copy of $src came out different: nothing replaced" }
    $old = $null
    if (Test-Path -LiteralPath $dst) { $old = "$dst.old_$stamp"; Retry { Rename-Item -LiteralPath $dst -NewName (Split-Path $old -Leaf) } }
    try { Retry { Rename-Item -LiteralPath $tmp -NewName (Split-Path $dst -Leaf) } }
    catch {
        $why = $_
        if ($old) { try { Retry { Rename-Item -LiteralPath $old -NewName (Split-Path $dst -Leaf) } } catch {} }
        throw "the new copy could not take the place of $dst ($why); $(if (Test-Path -LiteralPath $dst) { 'the previous one is back' } else { "the previous one is at $old" })"
    }
    if ($old) { try { Remove-Item -LiteralPath $old -Recurse -Force } catch {} }   # (its copy is the backup checked above; a leftover is harmless)
    Get-ChildItem -LiteralPath $Bak -Directory | Where-Object { $_.Name -notmatch '_FORK$' } | Sort-Object Name -Descending | Select-Object -Skip $Keep | Remove-Item -Recurse -Force
}
$Here = $Here.TrimEnd('\'); $SaveHome = $SaveHome.TrimEnd('\')
$fmt = { param($t) if ($t -eq [datetime]::MinValue) { "nenhum" } else { $t.ToString('dd/MM HH:mm:ss') } }
$healed = (Repair $SaveHome) + $(if ($Here -ne $SaveHome) { Repair $Here } else { "" })
$best = $null
$msg = $(
    if ($Mode -eq 'in') {
        # (the newest progress in any build folder goes home first: the folder opened now, and the others, which a fallback or a
        # change of version would otherwise leave behind)
        $h = Newest $SaveHome
        $bt = $h
        foreach ($o in @(@($Here) + @($Others | ForEach-Object { $_.TrimEnd('\') }) | Where-Object { $_ -and $_ -ne $SaveHome } | Select-Object -Unique)) {
            $t = Newest $o
            if ($t -gt $bt) { $best = $o; $bt = $t }
        }
        if ($best) {
            Copy-Checked $best $SaveHome "in-cura" $best
            $healed += "$(Folder $best) ($(& $fmt $bt)) era mais novo e foi copiado para $(Folder $SaveHome) antes; "
            $h = Newest $SaveHome
        }
        $x = Newest $Here
        if ($Here -eq $SaveHome) { "saves: ${healed}mesma pasta, nada a copiar" }
        elseif ($h -eq [datetime]::MinValue) { "saves: ${healed}nenhum save em $(Folder $SaveHome)" }
        elseif ($h -gt $x) { Copy-Checked $SaveHome $Here "in" $Here; "saves: $healed$(Folder $SaveHome) ($(& $fmt $h)) copiado para $(Folder $Here)" }
        else { "saves: ${healed}$(Folder $Here) ja tem o mais novo ($(& $fmt $x)), nada copiado" }
    } else {
        $h = Newest $SaveHome; $x = Newest $Here
        if ($Here -eq $SaveHome) { "saves: ${healed}mesma pasta, nada a copiar" }
        elseif ($x -eq [datetime]::MinValue) { "saves: ${healed}nenhum save em $(Folder $Here), nada copiado de volta" }
        elseif ($x -gt $h) { Copy-Checked $Here $SaveHome "out" $Here; "saves: $healed$(Folder $Here) ($(& $fmt $x)) copiado de volta para $(Folder $SaveHome)" }
        else { "saves: ${healed}nada novo em $(Folder $Here) ($(& $fmt $x)), $(Folder $SaveHome) fica como esta ($(& $fmt $h))" }
    }
)
# (the base for the next run's fork check: each build folder that is now the same as home)
foreach ($d in @(@($Here, $best) | Where-Object { $_ -and $_ -ne $SaveHome } | Select-Object -Unique)) { Keep-Base $d }
"$msg$($script:forkNote)"
