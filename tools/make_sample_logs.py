"""Writes the SYNTHETIC demo logs under examples/ (soak_a and soak_b).

    python tools/make_sample_logs.py [destination folder, default: examples/]

Nothing here comes from a real log. The line shapes are derived from the
patterns in perflab/parse.py and perflab/pacing.py, which is all the
parsers need; the order of the lines inside a window and every number are
made up. The real logs are private (they carry machine paths and the times
of personal sessions) and no excerpt of them is in this repository.

What the generator plants, so the demo has something to find or miss:

  * 12 areas, each with one loading window (few draws) and 5 play windows;
    3 title-screen windows before the first area. Gating on draw count has
    to drop 15 of the 75 windows of run A.
  * Run B is run A's recipe with GPU time a frame 1% lower (GPU_EFFECT_B)
    under area-to-area noise of about 4% (areas 08-11: 0.5%, the
    "repeatable" ones). The paired comparison cannot resolve 1% on the
    whole set. That is the point of the demo.
  * Area 07 is "not reached" in run B (no slice, as the scenario driver
    leaves it), so the two runs pair on 11 areas, not 12.
  * One window in area 03 dips under 20 fps in both runs.

Fixed seed, and only random.random() with plain arithmetic, so the files
come out the same on every platform. tests/test_examples.py checks that
the committed files are exactly what this script writes.
"""
import os
import random
import sys

SEED = 20261205
HEADER = f"SYNTHETIC DEMO DATA written by tools/make_sample_logs.py (seed {SEED}); not a recording of any real session"
BUILD = "[hos host] hookshot v0.0.0-synthetic (demo data, no real build)"

AREAS = 12
PLAY_WINDOWS = 5
TITLE_WINDOWS = 3
GPU_EFFECT_B = -0.01
AREA_NOISE_SD = 0.04
QUIET_AREA_NOISE_SD = 0.005     # areas 08-11
WINDOW_NOISE_SD = 0.02
SKIPPED_IN_B = 7
DIP_AREA, DIP_WINDOW = 3, 2

GPU_BASE = [8.4, 12.6, 10.9, 14.8, 13.9, 9.7, 11.5, 12.2, 7.9, 8.1, 8.6, 9.2]            # ms a frame
REPLAY_BASE = [10.5, 15.8, 14.1, 19.6, 18.2, 12.4, 13.3, 16.0, 9.8, 10.1, 10.9, 11.6]    # ms a frame
DRAWS_BASE = [620, 1180, 940, 1420, 1310, 760, 880, 1050, 430, 450, 480, 510]
PHASES = (("warmup", 0, 1), ("outdoor", 2, 7), ("indoor", 8, 11))                        # name, first area, last area


def noise(rnd, sd):
    """Roughly normal, mean 0 and standard deviation sd, bounded at about 3.5 sd: the sum of four uniforms."""
    return (rnd.random() + rnd.random() + rnd.random() + rnd.random() - 2.0) * sd * 1.7320508075688772


def window(fps, draws, gpu, replay, pipes, pipe_ms, left=0.0, waits=0.0, wait_ms=0.0, interp=None):
    n = int(round(fps * 5))
    # (the presents line first: every reading after it is gated by this window's own draw count)
    lines = [
        f"vk: {n} presents, {fps:.1f} fps; a frame: {draws:.1f} draws (synthetic), {pipes} pipelines ({pipe_ms} ms)",
        f"vk: GPU time {gpu:.1f} ms a frame",
        f"a frame's replay time (ms): submit {replay:.1f}",
        f"a frame: {left:.1f} draws left out (not ready), {waits:.2f} waits for shaders or pipelines ({wait_ms:.1f} ms)",
        f"vi: {n} frames presented ({fps:.1f} fps over the last 5.0 s)",
    ]
    if interp:
        lines.append(interp)
    return lines


def interpolation(rnd, fps, dip):
    tot = int(round(fps * 2 * 5))
    late = 1 if rnd.random() < 0.15 else 0
    over = late + (2 if dip else 0)
    b2, b7, b9, b17 = int(tot * 0.05), int(tot * 0.10), int(tot * 0.22), int(tot * 0.20)
    b12 = tot - (b2 + b7 + b9 + b17 + over)
    return (f"frame interpolation: {tot - late} frames shown on time, {late} late; "
            f"shown apart: <2 ms 0, 2-7 {b2}, 7-9 {b7}, 9-12 {b9}, 12-17 {b12}, 17-25 {b17}, over 25 {over}")


def make_run(rnd, gpu_effect, skipped):
    """One run: (log lines, {area index: slice lines}, phase lines)."""
    log = [HEADER, BUILD]
    slices, marks = {}, {}
    pipes, pipe_ms = 12000, 480000
    for _ in range(TITLE_WINDOWS):
        log += window(60.0, 18.0, 0.9, 0.6, pipes, pipe_ms)
    clock = TITLE_WINDOWS * 5
    for i in range(AREAS):
        if i in skipped:                                                # "not reached": no lines, no slice
            continue
        phase = next(name for name, first, last in PHASES if first <= i <= last)
        if phase not in marks:
            marks[phase] = (clock, len(log))                            # a mark is the number of log lines so far
        sd = QUIET_AREA_NOISE_SD if i >= 8 else AREA_NOISE_SD
        f_gpu = 1.0 + gpu_effect + noise(rnd, sd)
        f_rep = 1.0 + noise(rnd, sd)
        area = window(60.0, 16.0, 1.2, 0.8, pipes, pipe_ms)             # the loading screen
        for w in range(PLAY_WINDOWS):
            gpu = GPU_BASE[i] * f_gpu * (1.0 + noise(rnd, WINDOW_NOISE_SD))
            rep = REPLAY_BASE[i] * f_rep * (1.0 + noise(rnd, WINDOW_NOISE_SD))
            draws = DRAWS_BASE[i] * (1.0 + noise(rnd, 0.03))
            dip = (i == DIP_AREA and w == DIP_WINDOW)
            fps = 1000.0 / (rep + 0.55 * gpu + 8.0) * (0.55 if dip else 1.0)
            left, waits, wait_ms = 0.0, 0.0, 0.0
            if w == 0:                                                  # the first frames of an area wait for what it needs
                built = 3 + int(rnd.random() * 10)
                pipes += built
                pipe_ms += built * 40
                left, waits, wait_ms = 2.0, 0.20, 35.0
            area += window(fps, draws, gpu, rep, pipes, pipe_ms, left, waits, wait_ms, interpolation(rnd, fps, dip))
            if w == 2:
                area.append(f"vk: VRAM: {3000 + 20 * i} MB used of 4096 MB allowed; textures {1200 + 10 * i} MB (budget 1500 MB)")
                area.append(f"vk: memory: working set {6000 + 15 * i} MB (peak {6050 + 15 * i}), private {9000 + 20 * i} MB")
        log += area
        clock += (1 + PLAY_WINDOWS) * 5
        slices[i] = [HEADER] + area
        marks[phase + " end"] = (clock, len(log))                       # moves on until the phase's last area
    phases = [HEADER]
    for name, _, _ in PHASES:
        for key in (name, name + " end"):
            if key in marks:
                phases.append(f"t+{marks[key][0]:04d}s {key} line {marks[key][1]}")
    return log, slices, phases


def write(path, lines):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def build(dest):
    """Writes soak_a and soak_b under dest and returns the files written (relative paths)."""
    written = []
    for name, seed, effect, skipped in (("soak_a", SEED, 0.0, ()), ("soak_b", SEED + 1, GPU_EFFECT_B, (SKIPPED_IN_B,))):
        log, slices, phases = make_run(random.Random(seed), effect, skipped)
        files = {"log.txt": log, "phases.txt": phases}
        for i, lines in slices.items():
            files[f"area_{i:02d}.txt"] = lines
        for rel, lines in sorted(files.items()):
            write(os.path.join(dest, name, rel), lines)
            written.append(f"{name}/{rel}")
    return written


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    dest = argv[0] if argv else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "examples")
    for rel in build(dest):
        print(rel)
    return 0


if __name__ == "__main__":
    sys.exit(main())
