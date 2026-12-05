[Leia em português (Brasil)](README.pt-br.md)

# perf-lab

Experiment design, log analytics and paired statistics (bootstrap, permutation) in standard-library Python, on self-collected messy data, reported with its null result and its retraction.

Can tuning decisions for a real-time graphics workload be made with data instead of feel, on one constrained desktop?

The headline result is a null one. A vendor auto-overclock that displayed "+62 MHz" measured **+0.3% GPU time per frame, with a 95% bootstrap interval of -6% to +6.5% over 22 paired areas**. That number is reported in the lab notebook, from one run per arm. The interval reflects variation between areas, not between runs, and there is no multiple-comparison control. The honest reading is "no measurable gain".

This repository is the measurement lab behind that answer: an experiment harness, log analytics, a paired comparison with a bootstrap interval and a permutation test, and four short write-ups: a null result, an incident the harness caused itself, a published retraction and a decision that chose the lower frame rate.

Number labels used on this page: **measured** (counted by a run of this repository, with the date), **reported** (stated in the private lab notebook, not re-run here), **synthetic** (produced from the demo data).

## Read this first: limits

- It is a single-subject lab: one application, one desktop (six cores, 16 GB of RAM and a 6 GB graphics card, replaced on the last day of the lab; reported), about three and a half weeks (09/11 to 04/12/2026). Finding 01 applies to the old card only.
- The parsers are bound to one application's log format. This is not a general benchmarking toolkit.
- The Windows scripts need PowerShell 5.1 and one GPU vendor's command-line tool. Apart from the file sync and its test, they were not re-run after porting.
- Decisions rest on 1 to 6 runs per arm (reported).
- The logs hold 5-second windows and no per-frame times, so there are no 1% lows and no p99 frame times here.
- The real logs are private. The demo data under `examples/` is synthetic and does not reproduce the reported numbers.

## Quickstart

Python 3.11, standard library only. Nothing to install.

```
git clone https://github.com/BrunoMaia23/perf-lab
cd perf-lab
python -m perflab.compare examples/soak_a examples/soak_b
python -m unittest discover -s tests -t .
```

The first command compares two synthetic runs area by area. Negative means B needs less GPU time per frame. The generator plants a 1% gain under about 4% area-to-area noise, and with 11 areas the interval (-2.0% to +1.5%) cannot tell that gain from zero. That is the expected answer, and it is the same shape as the real result above (synthetic):

```
paired areas: 11
GPU ms/frame: A median 10.05 ms, B 10.25 ms | mean difference per area -0.3% (95% interval -2.0% to +1.5%), median -0.8% | lower in 6 of 11 areas | p(permutation) 0.7492
```

Where this was verified (measured): 40 tests, all passing, on Windows 11 with Python 3.11.3, on 2026-12-05, run by the AI agent that prepared this copy. One of the tests calls the same entry point as the first command and compares its output with `examples/expected_compare.txt`. The same suite ran green in GitHub Actions on Windows and Ubuntu for the import commit ([tests workflow](https://github.com/BrunoMaia23/perf-lab/actions/workflows/tests.yml)).

## How a run works

```mermaid
flowchart LR
    A["Isolated run<br/>copy of the saved state,<br/>own environment file"] --> B["Text log<br/>one group of report lines<br/>every 5 seconds"]
    B --> C["5-second windows<br/>kept only while the application<br/>draws a world (300+ draws a frame)"]
    C --> D["Per-area table<br/>median, p10, worst window,<br/>share under a threshold"]
    D --> E["Paired comparison<br/>bootstrap interval,<br/>permutation p-value"]
```

One detail the diagram hides: the paired comparison reads each area's slice whole and lets the per-area median absorb the loading-screen readings. The gate on draw count is applied by the session tables (`summary`, `audit`, `per_phase`, `pacing`).

## Method

- **A copy of the state per run.** Test runs work on a copy of the saved state with their own environment file. The player's options file is set aside under a marker that stores its original path, and put back afterwards.
- **Only processes the harness started are closed.** They are recognized by a marker on their command line. A session the harness did not start is left alone, and a plan stops if one appears.
- **A/A before A/B.** Identical runs are repeated to state what each test route can resolve before any difference is believed.
- **Discarded warm-up.** The first tour after a real session runs slower, so it is thrown away.
- **Interleaved baselines.** A B C A B C A, so drift over an evening shows up between the baselines before a variant is compared with them.
- **A rule stated in advance.** Under 2 fps on the mean across areas is "no difference" (the per-run decision rule; inside each area the tables use the robust summaries below).
- **Robust summaries per area.** Median, p10, worst window and the share of windows under a threshold, not the average of the windows.

## Findings

All four are **reported**: they come from the lab notebook and were not re-run for this repository.

**[01. A statistically null overclock](docs/01-null-overclock.md).** The vendor's "+62 MHz" was the average of a tilted curve. At the voltage the card runs at in this workload the offset was +16 MHz, under 1%. The paired comparison agreed: +0.3% GPU time per frame, interval -6% to +6.5%.

**[02. When the benchmark changed the system](docs/02-benchmark-changed-the-system.md).** A crash under virtual-memory pressure was traced to a startup marker left behind by one of the harness's own test runs, which silently switched every later start to a heavier loading mode (a second failure, a GPU loss, had a separate cause that was fixed upstream). Removing the marker took reserved memory from 26.2 to 20.2 GB, time to the title screen from 82 to 58 s and GPU time per frame from 13.2 to 9.5 ms. The harness now pins the mode and deletes the marker.

**[03. Know your noise first](docs/03-know-your-noise.md).** An independent audit recomputed the first results from the raw files. Run-to-run variation was ±6 fps, not ±3, and an early "session" was the title screen. Earlier gains were reclassified as noise, and the notebook kept the corrections.

**[04. The cap that plays better](docs/04-cap-that-plays-better.md).** With 2x frame generation, the uncapped game rendered about 35 fps and sent about 72 frames per second to a 60 fps stream; 35 to 45% of them arrived under 12 ms apart, so the stream dropped some unevenly. Capped at 30 fps, 96% arrived 12 to 25 ms apart. The lower number was adopted for the stream.

## What I learned

- Find the operating point before trusting a vendor figure.
- Measure the noise (A/A) before believing an A/B.
- Optimize the metric the viewer experiences.

## Reliability in miniature

`safety/sync.ps1` moves a folder of saved state between two locations without ever leaving it half-written: the destination is backed up first, the new copy is written beside it, flushed to disk and compared by SHA-256 listing, then swapped in by rename, with a rollback if the rename is refused and a repair step for a swap cut short. If both sides changed since the last sync, the side being replaced is kept in a backup that pruning never deletes. `safety/sync_test.ps1` exercises this with 29 checks on temporary folders.

Status: 29 of 29 on the private copy (reported) and 29 of 29 on this public copy (measured: Windows 11, Windows PowerShell 5.1, 2026-12-05).

## What is in the repository

| Path | What it is | Run after porting? |
|---|---|---|
| `perflab/` | Log parser, statistics, session summary, audit table, per-phase table, frame pacing, paired comparison | Yes, by the unit tests, on synthetic data only |
| `tools/`, `examples/` | Seeded generator and the synthetic demo logs it writes | Yes |
| `tests/` | 40 unit tests: parser, gating on draw count, percentile helpers, determinism under the seed, comparison end to end | Yes (measured, 2026-12-05) |
| `safety/` | Verified file sync and its 29-check test (PowerShell) | Yes, by its own test (measured, 2026-12-05) |
| `harness/` | Optional tier: run start and stop, state guard, plan runner with an example plan file, crash reproduction (PowerShell) | No |
| `observability/` | Optional tier: sampler of Windows performance counters, GPU sampler (PowerShell) | No |
| `docs/` | The four write-ups and [PORTING.md](docs/PORTING.md): source file, ported file, every edit, executed or not | n/a |

What ran where: the scripts these files were ported from (the parsers, the paired comparison, the file sync, the harness and the samplers) were used on the author's own desktop, on real sessions. The unit tests, the sample-log generator, the synthetic examples and the merged parser module were written for this copy. In this public copy the Python part has been executed by the unit tests, and the file sync by its own 29-check test. The PowerShell files are minimal-diff ports offered as readable code. Three of them (`plan_runner.ps1`, `crash_repro.ps1`, `counters_sampler.ps1`) cannot run as they stand, because they call two scripts that are not included.

**Not included:** the scenario and area lists and the teleport-driven tour, the rehearsal script, driver-level scripts that use undocumented calls, system-tuning and device scripts, launcher checks, stream-log scripts, build, fetch and prepare scripts, raw logs, saves and screenshots.

## About the subject

The workload is a community PC build of a commercial game. This repository holds no assets, saves, screenshots or binaries, and no build or download instructions. It is not affiliated with the game's publisher or with the community project.

The community project's name appears literally in the code: in the log banner that `perflab/audit.py` matches (and so in `tools/make_sample_logs.py` and the two example logs), and in process, file and switch names in `harness/` and `observability/`. The test folders in `safety/` use its initials. The code also keeps the GPU vendor's command-line tool and driver event names. It is not hidden; it is just not the point.

## How this was built

This lab was AI-pair-engineered under Bruno Maia's direction, with Claude Code and multi-agent workflows. The scripts were written in pair with the assistant, the lab notebook was written by the assistant (it is in the assistant's first person), an independent agent audited the first analysis, and this public copy was curated and ported by an agent as well. He approved the privileged and long-running actions and supplied the real sessions the analysis was checked against. Bruno set the questions and the acceptance rule for each test, asked for evidence before accepting a result, and made the decisions.

More on who does what: [how I work with AI](https://github.com/BrunoMaia23/BrunoMaia23/tree/main/how-i-work-with-ai).

## Provenance

Imported from a private working folder on 5 December 2026. The working folder is not a git repository, so there is no earlier history; the work is visible only through the dated sections of the notebook that the write-ups summarize. From the import on, changes arrive as small, scoped commits.

## License

MIT. See [LICENSE](LICENSE).
