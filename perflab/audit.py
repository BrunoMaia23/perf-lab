"""Read-only numbers of benchmark runs already made, for an audit: one line per run folder (its log.txt).

    python -m perflab.audit <bench folder> <run> [<run> ...]

Per run: minutes in play, frame rate as played (5 s windows: median, p10, worst), share of windows under 20 fps, GPU time and
replay (CPU) time a frame (mean and median, ms), frames that waited for a shader or pipeline (max a frame, windows with any),
pipelines built in play, VRAM peak (the application's count), working set and private memory peaks, vcores escapes, and the build line.
No per-frame times are in these logs: a 1% low or a p99 frame time cannot be computed from them.
"""
import os
import re
import sys

from .parse import parse_lines, read_lines
from .stats import NAN, mean, med_pick, p10_pick, under

HEADER = ("run | build | play min | fps med | p10 | worst 5s | <20fps % | GPU ms mean/med | replay ms mean/med | waits max/frame, windows>0 | "
          "left out max | pipelines in play | VRAM peak/allowed | tex peak | WS peak | private peak | escapes")


def audit_row(run, lines):
    build = next((re.sub(r"^\[hos host\] ", "", l) for l in lines[:5] if "hookshot v" in l), "?")
    p = parse_lines(lines)
    fps, gpu, rep, waits, left, pipes = p.play_fps, p.gpu_ms, p.replay_ms, p.waits, p.left_out, p.pipelines
    vram = max((v[0] for v in p.vram), default=0)
    allowed = p.vram[-1][1] if p.vram else 0
    tex = max((v[2] for v in p.vram), default=0)
    ws = max((m[1] for m in p.mem), default=0)
    priv = max((m[2] for m in p.mem), default=0)
    s = sorted(fps)
    esc = sum(1 for l in lines if "ran without a core" in l)
    low = 100.0 * under(fps, 20) / len(fps) if fps else NAN
    return (f"{run} | {build} | {len(fps) * 5 / 60:.1f} | {med_pick(fps):.1f} | {p10_pick(fps):.1f} | {(s[0] if s else NAN):.1f} | {low:.1f} | "
            f"{mean(gpu):.1f}/{med_pick(gpu):.1f} | {mean(rep):.1f}/{med_pick(rep):.1f} | {max(waits) if waits else 0:.2f}, {sum(1 for w in waits if w > 0)} of {len(waits)} | "
            f"{max(left) if left else 0:.1f} | {(pipes[-1] - pipes[0]) if len(pipes) > 1 else 0} | {vram}/{allowed} | {tex} | {ws} | {priv} | {esc}")


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) < 2:
        print(__doc__)
        return 2
    bench, runs = argv[0], argv[1:]
    print(HEADER)
    for run in runs:
        path = os.path.join(bench, run, "log.txt")
        try:
            lines = read_lines(path)
        except OSError as e:
            print(f"{run} | missing: {e}")
            continue
        print(audit_row(run, lines))
    return 0


if __name__ == "__main__":
    sys.exit(main())
