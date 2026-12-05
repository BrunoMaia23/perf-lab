"""Per-phase numbers of runs that carry phase marks.

For each run folder given, the stretch of log.txt between each "<what> line N"
and "<what> end line M" of its phases.txt (the harness writes a mark as the
number of log lines at that moment): frame rate as played (5 s windows), GPU
and replay time, VRAM.

    python -m perflab.per_phase <bench folder> <run> [<run> ...]
"""
import os
import re
import sys

from .parse import RE_PRES_SHORT, parse_lines, read_lines
from .stats import med_pick, p10_pick, under

RE_MARK = re.compile(r"\S+ (.+?) line (\d+)$")


def read_marks(phase_lines):
    marks = {}
    for p in phase_lines:
        m = RE_MARK.match(p.strip())
        if m:
            marks[m.group(1)] = int(m.group(2))
    return marks


def phase_rows(lines, marks):
    out = []
    for what in [k for k in marks if not k.endswith(" end")]:
        a, b = marks[what], marks.get(what + " end", len(lines))
        p = parse_lines(lines[a:b], pres=RE_PRES_SHORT)
        fps = p.play_fps
        vram = [v[0] for v in p.vram]
        out.append(f"{what:8s} med {med_pick(fps):5.1f} p10 {p10_pick(fps):5.1f} <20: {under(fps, 20):2d}/{len(fps):2d}"
                   f" GPU {med_pick(p.gpu_ms):5.1f} rep {med_pick(p.replay_ms):5.1f} VRAM max {max(vram) if vram else 0}")
    return out


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) < 2:
        print(__doc__)
        return 2
    bench, runs = argv[0], argv[1:]
    for run in runs:
        folder = os.path.join(bench, run)
        try:
            lines = read_lines(os.path.join(folder, "log.txt"))
            phases = read_lines(os.path.join(folder, "phases.txt"))
        except OSError as e:
            print(f"{run}: {e}")
            continue
        print(run)
        for o in phase_rows(lines, read_marks(phases)):
            print("   " + o)
    return 0


if __name__ == "__main__":
    sys.exit(main())
