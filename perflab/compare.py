"""Compares two runs that visited the same areas in the same order, area by area.

    python -m perflab.compare <run folder A (before)> <run folder B (after)>

Each folder holds one slice of the log per area (area_NN.txt, written by the
scenario driver) and the whole log (log.txt). For GPU time a frame, CPU
"replay" time a frame and frame rate, the median of each area is taken in A
and in B, and the relative difference (B - A) / A is the paired observation.
Printed: the mean difference, a 95% bootstrap interval of that mean (20,000
resamples of the areas, seed 1), and a sign-flip permutation p-value
(20,000 draws, seed 2). Same input, same output.

Limits, read before quoting a number from this tool:

  * One run per arm. The interval describes how much the difference varies
    BETWEEN AREAS of a single pair of runs. It says nothing about how much
    two identical runs differ from each other; that has to be measured
    separately with A/A runs (the lab notebook reports about 6% on the
    whole route for the real data).
  * Areas are treated as exchangeable and independent. They are neither:
    they are visited in a fixed order within one session.
  * Three metrics are tested with no multiple-comparison control.
  * Area slices are read whole, not gated on draw count, exactly as in the
    working copy: the per-area median is what absorbs the loading-screen
    readings at the start of a slice. An area needs 3 GPU readings to count.
  * Percentile-bootstrap interval, no bias correction.
"""
import glob
import os
import sys

from .parse import RE_GPU, RE_REPLAY, RE_VI
from .stats import boot_ci, med, perm_p, pick, under


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        txt = f.read()
    return ([float(x) for x in RE_GPU.findall(txt)], [float(x) for x in RE_REPLAY.findall(txt)],
            [float(m[1]) for m in RE_VI.findall(txt)])


def areas(folder):
    out = {}
    for p in sorted(glob.glob(os.path.join(folder, "area_*.txt"))):
        g, r, v = read(p)
        if len(g) >= 3:
            out[os.path.basename(p)[5:7]] = (g, r, v)
    return out


def paired(A, B, idx):
    """The areas both runs have, as (area, median in A, median in B) and the relative differences in percent."""
    rel, rows = [], []
    for k in sorted(set(A) & set(B)):
        a, b = med(A[k][idx]), med(B[k][idx])
        if a != a or b != b or a == 0:
            continue
        rel.append((b - a) / a * 100.0)
        rows.append((k, a, b))
    return rel, rows


def report(a_dir, b_dir):
    A, B = areas(a_dir), areas(b_dir)
    common = sorted(set(A) & set(B))
    out = [f"paired areas: {len(common)}"]
    for name, idx, unit in (("GPU ms/frame", 0, "ms"), ("CPU replay ms/frame", 1, "ms"), ("fps (windows)", 2, "fps")):
        rel, rows = paired(A, B, idx)
        if not rel:
            out.append(f"{name}: no area with readings on both sides")
            continue
        lo, hi = boot_ci(rel)
        neg = sum(1 for x in rel if x < 0)
        out.append(f"{name}: A median {med([r[1] for r in rows]):.2f} {unit}, B {med([r[2] for r in rows]):.2f} {unit} | mean difference per area "
                   f"{sum(rel) / len(rel):+.1f}% (95% interval {lo:+.1f}% to {hi:+.1f}%), median {med(rel):+.1f}% | lower in {neg} of {len(rel)} areas | p(permutation) {perm_p(rel):.4f}")
        if idx == 0:
            out.append("   per area (A -> B): " + "  ".join(f"{k}:{a:.1f}->{b:.1f}" for k, a, b in rows))
    for label, folder in (("A", a_dir), ("B", b_dir)):
        path = os.path.join(folder, "log.txt")
        if not os.path.exists(path):
            out.append(f"whole log {label}: no log.txt")
            continue
        g, r, v = read(path)
        out.append(f"whole log {label}: GPU median {med(g):.2f} ms (n={len(g)}), replay median {med(r):.2f} ms, fps median {med(v):.1f}, "
                   f"p10 {pick(v, 0.1):.1f}, windows < 20 fps: {under(v, 20)} of {len(v)}")
    return out


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) != 2:
        print(__doc__)
        return 2
    for line in report(argv[0], argv[1]):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
