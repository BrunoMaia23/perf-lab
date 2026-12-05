# Porting record

This repository is a curated copy of a private working folder. This page lists, file by file, where each ported file came from, every edit made on the way, and whether the result was executed after porting.

The port was done by an AI agent (Claude Code). The agent was allowed to run only the new standard-library unit tests. It ran no PowerShell from this repository and nothing from the working folder.

**Executed after porting** means one thing here: the unit tests under `tests/`, run on 2026-12-05 on Windows 11 with Python 3.11.3 (`python -I -B -m unittest discover -s tests -t .`, 40 tests, OK). They use the synthetic logs under `examples/` and small inline fixtures. No ported file has been run on a real log since porting.

## Tier 1: Python (`perflab/`)

| Source file (working copy) | Ported file | Edits | Executed after porting |
|---|---|---|---|
| `play_summary.py`, `per_area.py`, `area.py`, `audit.py` (their patterns and their loop) | `perflab/parse.py` | The compiled patterns are copied character for character and renamed to upper case (`re_vi` to `RE_VI`, and so on). `RE_PRES` is the long form used by three scripts; `RE_PRES_SHORT` is the form `per_area.py` used. `RE_WAIT` is the pattern that `audit.py` called `re_wait` and `area.py` called `re_left` (same text). `RE_BAD` is the inline failure pattern of `play_summary.py`. The four near-identical parsing loops became one function, `parse_lines`, that tries the patterns in the same order; the floor of 300 draws is the constant `FLOOR`. New: the `Parsed` container, `read_lines`, `bad_lines`. | Yes: `tests/test_parse.py` |
| `area.py` (the rest) | not ported | Its one-line-per-area report reads a line written by the teleport-driven tour, which is not included. Its shorter variant of the `vi:` pattern and its default floor of 150 draws went with it. | n/a |
| `med()` of the four scripts above; `med`, `boot_ci`, `perm_p` of `compare_soak.py` | `perflab/stats.py` | `med` (element at `len // 2`) became `med_pick`; the inline `s[len(s) // 10]` became `p10_pick`. `boot_ci` and `perm_p` are unchanged apart from docstrings (20,000 draws, seeds 1 and 2). `med` is `statistics.median`, as in `compare_soak.py`. New helpers: `pick` (index `int(share * len)`, never past the end), `worst`, `under`, `mean`. Empty inputs give NaN. | Yes: `tests/test_stats.py` |
| `play_summary.py` | `perflab/summary.py` | Script body moved into `summarize()` and `main()`; uses the shared parser. The first-line argument became optional (default 0). The printed text is unchanged. Docstring no longer names the application's log file. | Yes: `tests/test_parse.py` |
| `per_area.py` | `perflab/per_phase.py` | Renamed (it always reported phases, not areas). Body moved into `read_marks()`, `phase_rows()` and `main()`; uses the shared parser with the short presents pattern. Printed text unchanged. Docstring no longer names the rehearsal script. | Yes: `tests/test_parse.py` |
| `audit.py` | `perflab/audit.py` | Body moved into `audit_row()` and `main()`; uses the shared parser. Printed text unchanged. Docstring: "the game's count" became "the application's count". The build-line lookup still matches the application's own banner text. | Yes: `tests/test_parse.py` |
| `fi_summary.py` | `perflab/pacing.py` | Body moved into `pacing()`, `row()`, `run_name()` and `main()`. Both bucket layouts kept (six buckets and the later seven). The floor is the shared `FLOOR`. Docstring: version and device wording made neutral. Printed text unchanged. | Yes: `tests/test_pacing.py` |
| `compare_soak.py` | `perflab/compare.py` | Printed text translated from Portuguese to English ("antes/depois" became "A/B"). Body moved into `paired()`, `report()` and `main()`. Three guards added where the original raised: no area on both sides, a missing `log.txt`, a wrong number of arguments. The whole-log p10 uses `pick(v, 0.1)`, which is the original index with a bound. New docstring stating the limits. The statistics are unchanged. | Yes: `tests/test_compare.py` |

New files with no source in the working copy: `perflab/__init__.py`, `tools/make_sample_logs.py`, everything under `examples/` (synthetic, written by that tool), everything under `tests/`, `.github/workflows/tests.yml`, `.gitignore`.

## Tier 1: file-sync safety (`safety/`)

| Source file | Ported file | Edits | Executed after porting |
|---|---|---|---|
| `save_sync.ps1` | `safety/sync.ps1` | One header line added. `-SaveHome` lost its default (a personal path) and is now mandatory. `-Others` lost its default (three personal paths) and is now empty. Header comments: script names updated, launcher file names and build-folder names replaced by neutral wording, the backup location described as `-Bak`, "game" became "application", one sentence added about the Portuguese messages. One comment in the body (the fork note) got the same neutral wording. No line of code below the `param` block was changed. The messages stay in Portuguese because the test matches them. | **Yes** (29 of 29, 2026-12-05) |
| `save_sync_test.ps1` | `safety/sync_test.ps1` | One header line added. The script under test is now `sync.ps1`. The first fixture timestamp lost its clock time (`12:00:00` in its place; the test depends only on the order of the timestamps). One comment no longer names a file-sync product. All 29 `Check` calls and the message patterns they match are unchanged. | **Yes** (29 of 29, 2026-12-05) |

The notebook reports 29 of 29 for the working copy. This copy was run on 2026-12-05 with Windows PowerShell 5.1: 29 of 29 (`safety\sync_test.ps1` works only inside a temporary folder it creates and removes).

## Tier 2 (optional): harness (`harness/`)

| Source file | Ported file | Edits | Executed after porting |
|---|---|---|---|
| `start_run.ps1` | `harness/run_start.ps1` | Header line added. The hard-coded fallback path of the application's folder was removed: new parameter `-Game` (default: the `HS_GAME` environment variable), and the script throws when neither is given. One comment lost a clock time and a build-folder name. | **No** |
| `stop_run.ps1` | `harness/run_stop.ps1` | Header line added. Calls `state_guard.ps1` (was `ini_guard.ps1`). | **No** |
| `ini_guard.ps1` | `harness/state_guard.ps1` | Header line added; usage lines renamed. The hard-coded fallback path was removed: new parameter `-Game` (default: `HS_GAME`); `-Save` throws when neither is given. `-Restore` still returns the file to the path stored in the mark. Known gap, left as it is: a mark of the oldest kind (a date instead of a path) cannot be restored without `-Game`. | **No** |
| `tvset.ps1` | `harness/plan_runner.ps1` | Header added, with a "not runnable as it stands" note. The table of 9 plans (59 run definitions), built from personal folders, options and switches, was removed; plans are read from a data file (`-PlanFile`). The variables that held personal folder paths were removed. Closing a list of personal programs before the set, and reopening them after it, was removed (with the 10-second wait that followed the closing). New mandatory parameters `-Game`, `-SessionScript`, `-ScenarioScript`: the two scripts it called are not included. Output file renamed `plan_<Set>.txt`; "tvtour"/"tvset" in messages became "run"/"plan". Calls `run_stop.ps1` and `state_guard.ps1`. Header comment reworded with neutral names. | **No** (and cannot run without the two missing scripts) |
| the plan table of `tvset.ps1` | `harness/plans.example.psd1` | Written new as data: two example plans with placeholder option and switch names, showing the discarded warm-up and the interleaved baseline. None of the 9 real plans is in it. | **No** |
| `ft_repro.ps1` | `harness/crash_repro.ps1` | Header added, with a "not runnable as it stands" note. `-Game` lost its default (a personal path) and is mandatory. New mandatory parameters `-SessionScript`, `-ScenarioScript`. Header comment lost two clock times, a place name and two area names. "ft_repro" in two messages became "crash_repro". Calls `run_stop.ps1` and `state_guard.ps1`. The log checks are unchanged. | **No** (same reason) |

## Tier 2 (optional): observability (`observability/`)

| Source file | Ported file | Edits | Executed after porting |
|---|---|---|---|
| `bench_pc.ps1` | `observability/counters_sampler.ps1` | Header added, with a "not runnable as it stands" note. `-Game` lost its default and is mandatory. The hard-coded harness folder became `-Harness` (default: `..\harness`). New mandatory `-SessionScript`, `-ScenarioScript`, passed on to `crash_repro.ps1`. A first name and the application's version were removed from the header comment; "TV shortcut" became "streaming launcher". The application's process name (line 20) and switch names were kept. The player's option rows (`desk` and `tv` defaults) and the default `-Areas` list were kept as they were. "bench_pc" in the result line became "counters_sampler". The sampler job and the summary are unchanged. | **No** |
| `gpu_sampler.ps1` | `observability/gpu_sampler.ps1` | Header line added. The three comment lines were translated to English and a personal path in the usage line was replaced by `<folder>`. No line of code changed. | **No** |

## Read for understanding only, not ported

The teleport-driven area tour, the phased rehearsal script, the end-to-end launcher check and the read-only driver-curve reader were read to write the method notes and `docs/01` to `docs/04`. None of their code is here.

## Comment-only edits after review

A second pass changed comments only, in the files below; no code line changed.

- Day/month stamps removed from comments: `safety/sync.ps1`, `safety/sync_test.ps1`, `harness/run_start.ps1`, `harness/plan_runner.ps1`, `harness/crash_repro.ps1`, `observability/counters_sampler.ps1`, `observability/gpu_sampler.ps1`.
- Session details removed: the length of the crashed session (`harness/crash_repro.ps1`, `docs/02`), "where the player was" (`crash_repro.ps1`), "his sessions" became "real sessions" (`run_start.ps1`).
- Application version numbers removed from comments (`run_start.ps1`, `sync_test.ps1`: "the 2.0.11" became "the oldest build").
- Real build-folder names removed from comments: `sync.ps1` (header and the `Folder` function's note now say `<home>` and `<folder>`), `sync_test.ps1` line 8.

## Sanitization applied to every file

Removed or replaced: Windows user paths, first names, addresses on the home network, lists of personal programs, shortcut identifiers, clock times and dates of sessions, third-party URLs, handles and commit hashes.

Kept on purpose:

- The application's own identifiers wherever the code needs them: process name, options and environment file names, switch names, log line texts (including the banner `perflab/audit.py` matches, which names the community project). See "About the subject" in the README.
- The GPU vendor's command-line tool, its driver event name and the upscaler's name, where the code or a comment needs them.
- Build-folder names used as test fixtures in `safety/sync_test.ps1`, together with the messages the checks match (changing one without the other would break the test).
- The player's option rows and default area lists in `observability/counters_sampler.ps1`, `harness/crash_repro.ps1` and `harness/plan_runner.ps1` (harmless graphics settings and indexes, kept to keep the diff minimal).
