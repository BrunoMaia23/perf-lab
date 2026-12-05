import os
import unittest

from perflab import audit, per_phase, summary
from perflab.parse import FLOOR, RE_PRES_SHORT, bad_lines, parse_lines, read_lines

from ._support import SOAK_A, SOAK_B

PRES = "vk: {n} presents, {fps} fps; a frame: {draws} draws (x), {pipes} pipelines (5 ms)"
VI = "vi: {n} frames presented ({fps} fps over the last 5.0 s)"


def win(fps, draws, gpu, pipes=10):
    return [PRES.format(n=int(fps * 5), fps=fps, draws=draws, pipes=pipes), f"vk: GPU time {gpu} ms a frame",
            "a frame's replay time (ms): submit 9.0", VI.format(n=int(fps * 5), fps=fps)]


class Gating(unittest.TestCase):
    def test_floor_is_300_draws_and_inclusive(self):
        self.assertEqual(FLOOR, 300.0)
        p = parse_lines(win(60.0, 299.9, 1.0) + win(30.0, 300.0, 11.0, pipes=12))
        self.assertEqual(p.play_fps, [30.0])
        self.assertEqual(p.menu_fps, [60.0])
        self.assertEqual(p.gpu_ms, [11.0])
        self.assertEqual(p.replay_ms, [9.0])
        self.assertEqual(p.pipelines, [10, 12])
        self.assertEqual(p.reports, [(60.0, 299.9), (30.0, 300.0)])

    def test_a_title_screen_is_not_a_session(self):
        # (the lab once read a title screen as a "30 fps locked session": 0 minutes in play is the answer)
        lines = []
        for _ in range(12):
            lines += win(30.0, 18.0, 0.9)
        p = parse_lines(lines)
        self.assertEqual(p.play_minutes, 0.0)
        self.assertEqual(p.menu_minutes, 1.0)
        self.assertEqual(p.gpu_ms, [])
        out = summary.summarize(lines)
        self.assertIn("0.0 min in play, 1.0 min in menus/movies/loads", out[0])
        self.assertFalse(any("play fps" in l for l in out))

    def test_before_any_presents_report_nothing_is_play(self):
        p = parse_lines([VI.format(n=150, fps=30.0), "vk: GPU time 10.0 ms a frame"])
        self.assertEqual((p.play_fps, p.menu_fps, p.gpu_ms), ([], [30.0], []))

    def test_short_presents_pattern_sets_draws_without_pipelines(self):
        lines = ["vk: 150 presents, 30.0 fps; a frame: 500.0 draws", VI.format(n=150, fps=30.0)]
        self.assertEqual(parse_lines(lines).play_fps, [])                      # the long pattern does not see this line
        p = parse_lines(lines, pres=RE_PRES_SHORT)
        self.assertEqual(p.play_fps, [30.0])
        self.assertEqual(p.pipelines, [])

    def test_other_readings(self):
        lines = win(30.0, 500.0, 10.0) + [
            "a frame: 2.0 draws left out (not ready), 0.25 waits for shaders or pipelines (40.0 ms)",
            "frame interpolation: 290 frames shown on time, 10 late; shown apart: <7 ms 1, 7-9 2, 9-12 3, 12-17 4, 17-25 5, over 25 6",
            "vk: VRAM: 3000 MB used of 4096 MB allowed; textures 1200 MB (budget 1500 MB)",
            "vk: memory: working set 6000 MB (peak 6050), private 9000 MB",
            "vk: something failed: VK_ERROR_DEVICE_LOST",
        ]
        p = parse_lines(lines)
        self.assertEqual((p.left_out, p.waits), ([2.0], [0.25]))
        self.assertEqual(p.shown, [300])
        self.assertEqual(p.vram, [(3000, 4096, 1200, 1500)])
        self.assertEqual(p.mem, [(6000, 6050, 9000)])
        self.assertEqual(len(bad_lines(lines)), 1)


class SampleLogs(unittest.TestCase):
    """The synthetic logs under examples/: what the generator planted has to come back out."""

    def test_run_a_windows(self):
        p = parse_lines(read_lines(os.path.join(SOAK_A, "log.txt")))
        self.assertEqual(len(p.play_fps), 60)        # 12 areas x 5 play windows
        self.assertEqual(len(p.menu_fps), 15)        # 3 title windows + 12 loading windows
        self.assertEqual(len(p.gpu_ms), 60)
        self.assertEqual(len(p.replay_ms), 60)
        self.assertEqual(sum(1 for x in p.play_fps if x < 20), 1)
        self.assertEqual(sum(1 for w in p.waits if w > 0), 12)
        self.assertEqual(len(p.vram), 12)
        self.assertTrue(all(g > 5 for g in p.gpu_ms))   # no loading-screen reading got through the gate

    def test_run_b_windows(self):
        p = parse_lines(read_lines(os.path.join(SOAK_B, "log.txt")))
        self.assertEqual(len(p.play_fps), 55)        # area 07 not reached
        self.assertEqual(len(p.menu_fps), 14)

    def test_summary_runs_on_the_sample(self):
        out = summary.summarize(read_lines(os.path.join(SOAK_A, "log.txt")))
        self.assertIn("5.0 min in play, 1.2 min in menus/movies/loads", out[0])
        self.assertIn("windows under 20 fps: 1 of 60", out[1])
        self.assertTrue(any("frame generation on" in l for l in out))

    def test_audit_row(self):
        row = audit.audit_row("soak_a", read_lines(os.path.join(SOAK_A, "log.txt")))
        cells = [c.strip() for c in row.split("|")]
        self.assertEqual(len(cells), len(audit.HEADER.split("|")))
        self.assertEqual(cells[0], "soak_a")
        self.assertIn("synthetic", cells[1])
        self.assertEqual(cells[2], "5.0")
        self.assertEqual(cells[9], "0.20, 12 of 60")

    def test_per_phase(self):
        for folder, outdoor in ((SOAK_A, 30), (SOAK_B, 25)):
            marks = per_phase.read_marks(read_lines(os.path.join(folder, "phases.txt")))
            self.assertEqual([k for k in marks if not k.endswith(" end")], ["warmup", "outdoor", "indoor"])
            rows = per_phase.phase_rows(read_lines(os.path.join(folder, "log.txt")), marks)
            self.assertIn("<20:  0/10", rows[0])
            self.assertIn(f"<20:  1/{outdoor}", rows[1])
            self.assertIn("<20:  0/20", rows[2])


if __name__ == "__main__":
    unittest.main()
