# 02. When the benchmark changed the system

*All numbers here are **reported**: private lab notebook, not re-run for this repository. One six-minute run per table column.*

## Incident

After a long session the application died with an access violation. Three seconds later Windows logged that virtual memory was running out: the commit limit was 40 GB and the process alone had 27.5 GB reserved. Reopened, it lost the GPU 150 seconds later.

## Ruled out first

The location and the saved state were the obvious suspects. A reproduction on a copy of that state, with other programs closed, ran five minutes at 40.7 fps without failing. The arithmetic still pointed at memory: every session on that build had passed 26 GB reserved.

## Root cause

The application normally loads each shader program when it is first created. A built-in safety net switches the installation, permanently, to "load everything before the title" if a first use ever waits more than two seconds; its source prices that at 4-5 GB per later start. That had happened five days before the crashes, during one of the harness's own runs. The marker file recorded a 3211 ms wait. Every real session since, and the lab's own validation run, had used the heavy mode without anyone choosing it.

## Before and after (same state, same areas)

| | Marker present | Marker removed |
|---|---|---|
| Time to the title screen | 82 s | 58 s |
| Memory reserved by the process | 26.2 GB | 20.2 GB |
| System commit (limit 40 GB) | 32.8 GB | 26.8 GB |
| GPU time per frame, median | 13.2 ms | 9.5 ms |

## Guard

The load mode is now pinned. `harness/run_start.ps1` sets it for every test run; `harness/plan_runner.ps1` and `harness/crash_repro.ps1` delete the marker if a run leaves one.

## Still open at the time

Reserved memory kept rising about 0.15 GB per area change in 30-area soaks. The GPU loss followed a separate warning, fixed upstream in a later version that was then adopted.

## Lesson

A harness that shares folders with the system it measures is part of that system. Assume test runs leave state behind, find where, and remove it in code.
