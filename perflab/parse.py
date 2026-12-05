"""The one shared parser of the application's text log.

The application writes a group of report lines about every 5 seconds. One
"vi:" line is one window. A window counts as play only while the last
"presents" report said the application was drawing a world: `FLOOR` draws a
frame or more. Menus, movies, loading screens and the title screen draw a
few dozen at most, so they fall out of every play statistic. (The lab once
reported a "30 fps locked session" that was the title screen; see
docs/03-know-your-noise.md.)

The patterns below are copied verbatim from the private working copy
(play_summary.py, per_area.py, area.py, audit.py). They were written
against one application's log and are not a general format.

What the logs do not hold: per-frame times. A 1% low or a p99 frame time
cannot be computed from them; everything here is a statistic of 5-second
windows.
"""
import re

FLOOR = 300.0     # draws a frame at or above which a window is play
WINDOW_S = 5      # seconds covered by one "vi:" report

# --- patterns, verbatim ------------------------------------------------------
RE_VI = re.compile(r"vi: (\d+) frames presented \(([\d.]+) fps over the last ([\d.]+) s")
RE_PRES = re.compile(r"vk: (\d+) presents, ([\d.]+) fps; a frame: ([\d.]+) draws .*?(\d+) pipelines \((\d+) ms\)")
# (per_area.py used this shorter form: a presents line without the pipelines part still sets the draw count)
RE_PRES_SHORT = re.compile(r"vk: (\d+) presents, ([\d.]+) fps; a frame: ([\d.]+) draws")
RE_GPU = re.compile(r"vk: GPU time ([\d.]+) ms a frame")
RE_REPLAY = re.compile(r"a frame's replay time \(ms\): submit ([\d.]+)")
RE_WAIT = re.compile(r"a frame: ([\d.]+) draws left out \(not ready\), ([\d.]+) waits for shaders or pipelines \(([\d.]+) ms\)")
RE_FG = re.compile(r"frame interpolation: (\d+) frames shown on time, (\d+) late")
RE_VRAM = re.compile(r"vk: VRAM: (\d+) MB used of (\d+) MB allowed.*textures (\d+) MB \(budget (\d+) MB\)")
RE_MEM = re.compile(r"vk: memory: working set (\d+) MB \(peak (\d+)\), private (\d+) MB")
RE_BAD = re.compile(r"DEVICE_LOST|GPU was lost|out of memory|OUT_OF_(HOST|DEVICE)|hang dump|background job failed")


class Parsed:
    """What one pass over a stretch of log collected."""

    def __init__(self):
        self.play_fps = []      # one value per 5 s window in play
        self.menu_fps = []      # windows in menus, movies, loads, the title
        self.gpu_ms = []        # GPU time a frame, play only
        self.replay_ms = []     # CPU "replay" time a frame, play only
        self.waits = []         # waits for shaders or pipelines a frame, play only
        self.left_out = []      # draws left out (not ready) a frame, play only
        self.shown = []         # frames shown per interpolation report (on time + late), not gated
        self.reports = []       # (fps, draws) of every presents report
        self.pipelines = []     # running count of pipelines at every presents report (long pattern only)
        self.vram = []          # (used, allowed, textures, texture budget) MB, every reading
        self.mem = []           # (working set, working set peak, private) MB, every reading

    @property
    def play_minutes(self):
        return len(self.play_fps) * WINDOW_S / 60

    @property
    def menu_minutes(self):
        return len(self.menu_fps) * WINDOW_S / 60


def read_lines(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read().splitlines()


def parse_lines(lines, floor=FLOOR, pres=RE_PRES):
    """One pass. Each line is taken by the first pattern it matches, in the
    order the working copy's scripts tried them."""
    out = Parsed()
    draws = 0.0
    with_pipelines = pres.groups >= 5
    for l in lines:
        m = pres.search(l)
        if m:
            draws = float(m.group(3))
            out.reports.append((float(m.group(2)), draws))
            if with_pipelines:
                out.pipelines.append(int(m.group(4)))
            continue
        m = RE_VI.search(l)
        if m:
            (out.play_fps if draws >= floor else out.menu_fps).append(float(m.group(2)))
            continue
        m = RE_GPU.search(l)
        if m:
            if draws >= floor:
                out.gpu_ms.append(float(m.group(1)))
            continue
        m = RE_REPLAY.search(l)
        if m:
            if draws >= floor:
                out.replay_ms.append(float(m.group(1)))
            continue
        m = RE_WAIT.search(l)
        if m:
            if draws >= floor:
                out.left_out.append(float(m.group(1)))
                out.waits.append(float(m.group(2)))
            continue
        m = RE_FG.search(l)
        if m:
            out.shown.append(int(m.group(1)) + int(m.group(2)))
            continue
        m = RE_VRAM.search(l)
        if m:
            out.vram.append(tuple(int(x) for x in m.groups()))
            continue
        m = RE_MEM.search(l)
        if m:
            out.mem.append(tuple(int(x) for x in m.groups()))
    return out


def bad_lines(lines):
    """Lines that say something went wrong (a lost GPU, memory, a failed job)."""
    return [l for l in lines if RE_BAD.search(l)]
