"""A short summary of a stretch of a session log: frame rates as played, drops, and their causes.

    python -m perflab.summary <log.txt> [first line (0-based, default 0)]

Minutes are counted from 5 s windows; a window is play at 300 draws a frame or more.
"""
import sys

from .parse import bad_lines, parse_lines, read_lines
from .stats import med_pick, p10_pick, under


def summarize(lines, first=0):
    part = lines[first:]
    p = parse_lines(part)
    play, menu = p.play_fps, p.menu_fps
    out = [f"lines {first}..{len(lines)}: {len(play) * 5 / 60:.1f} min in play, {len(menu) * 5 / 60:.1f} min in menus/movies/loads"]
    if play:
        s = sorted(play)
        low = under(play, 20)
        out.append(f"  play fps (5 s windows): median {med_pick(play):.1f}, p10 {p10_pick(play):.1f}, worst {s[0]:.1f}; windows under 20 fps: {low} of {len(play)}"
                   f" | GPU {med_pick(p.gpu_ms):.1f} ms, replay {med_pick(p.replay_ms):.1f} ms (medians)")
    if p.shown:
        out.append(f"  frame generation on: {med_pick(p.shown) / 5:.0f} fps shown (median)")
    else:
        out.append("  frame generation: no report in this stretch (off, or not in play)")
    if len(p.pipelines) > 1:
        out.append(f"  pipelines built in play: {p.pipelines[-1] - p.pipelines[0]} (first-visit builds)")
    if p.vram:
        vram, mem = p.vram[-1], (p.mem[-1] if p.mem else None)
        out.append(f"  VRAM {vram[0]}/{vram[1]} MB, textures {vram[2]}/{vram[3]} MB" + (f" | RAM working set {mem[0]} MB, private {mem[2]} MB" if mem else ""))
    for l in bad_lines(part)[:3]:
        out.append("  !! " + l[:200])
    return out


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if not argv:
        print(__doc__)
        return 2
    first = int(argv[1]) if len(argv) > 1 else 0
    for line in summarize(read_lines(argv[0]), first):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
