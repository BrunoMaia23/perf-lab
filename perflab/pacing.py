"""What reached the screen in a run, from the frame generation's own 5 s lines ("frame interpolation: N frames shown on time,
M late ...; shown apart: <7 ms a, 7-9 b, 9-12 c, 12-17 d, 17-25 e, over 25 f"; a later version of the application splits the
first bucket: "<2 ms a, 2-7 b, ..."), counted only while the application draws a world (the window's "a frame: N draws" at 300 or
more). For a 60 Hz stream the even cadence is one frame every 16.7 ms: the share in 12-25 ms is the frames shown at that pace;
under 12 ms means more than 60 a second (the stream drops some, unevenly).

    python -m perflab.pacing <log.txt> [<log.txt> ...]
"""
import re
import sys

from .parse import FLOOR

HEAD = re.compile(r"frame interpolation: (\d+) frames shown on time, (\d+) late")
OLD = re.compile(r"shown apart: <7 ms (\d+), 7-9 (\d+), 9-12 (\d+), 12-17 (\d+), 17-25 (\d+), over 25 (\d+)")
NEW = re.compile(r"shown apart: <2 ms (\d+), 2-7 (\d+), 7-9 (\d+), 9-12 (\d+), 12-17 (\d+), 17-25 (\d+), over 25 (\d+)")
DRAWS = re.compile(r"a frame: ([\d.]+) draws \(")
TITLE = f"{'run':28} {'min':>5} {'shown/s':>8} {'late/min':>9} {'<12ms%':>7} {'12-25%':>7} {'>25/min':>8}"


def pacing(lines, floor=FLOOR):
    """Totals over the play windows of one log: windows, frames, late frames,
    frames under 12 ms apart, 12-25 ms apart, over 25 ms apart."""
    d = 0.0
    n = tot = late = under12 = mid = over = 0
    for line in lines:
        m = DRAWS.search(line)
        if m:
            d = float(m.group(1))
            continue
        h = HEAD.search(line)
        if not h or d < floor:
            continue
        b = NEW.search(line)
        if b:
            v = [int(x) for x in b.groups()]
            u, mi, ov = v[0] + v[1] + v[2] + v[3], v[4] + v[5], v[6]
        else:
            b = OLD.search(line)
            if not b:
                continue
            v = [int(x) for x in b.groups()]
            u, mi, ov = v[0] + v[1] + v[2], v[3] + v[4], v[5]
        n += 1
        tot += int(h.group(1)) + int(h.group(2))
        late += int(h.group(2))
        under12 += u
        mid += mi
        over += ov
    return dict(windows=n, frames=tot, late=late, under12=under12, mid=mid, over=over)


def row(name, t):
    n, tot = t["windows"], t["frames"]
    if n < 3:
        return f"{name:28} too few play windows ({n})"
    mins = n * 5 / 60
    return (f"{name:28} {mins:5.1f} {tot / (n * 5):8.1f} {t['late'] / mins:9.1f} {t['under12'] / max(tot, 1) * 100:7.1f} "
            f"{t['mid'] / max(tot, 1) * 100:7.1f} {t['over'] / mins:8.1f}")


def run_name(path):
    """The run folder's name (the folder that holds the log), or the path itself."""
    p = path.replace("\\", "/")
    return p.rstrip("/").split("/")[-2] if "/" in p else path


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if not argv:
        print(__doc__)
        return 2
    print(TITLE)
    for path in argv:
        with open(path, encoding="utf-8", errors="replace") as f:
            print(row(run_name(path), pacing(f)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
