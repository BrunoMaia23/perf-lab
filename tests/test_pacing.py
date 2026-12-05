import os
import unittest

from perflab import pacing

from ._support import SOAK_A

PLAY = "vk: 150 presents, 30.0 fps; a frame: 500.0 draws (x), 10 pipelines (5 ms)"
MENU = "vk: 300 presents, 60.0 fps; a frame: 20.0 draws (x), 10 pipelines (5 ms)"
OLD = "frame interpolation: 290 frames shown on time, 10 late; shown apart: <7 ms 30, 7-9 30, 9-12 40, 12-17 100, 17-25 90, over 25 10"
NEW = "frame interpolation: 290 frames shown on time, 10 late; shown apart: <2 ms 5, 2-7 25, 7-9 30, 9-12 40, 12-17 100, 17-25 90, over 25 10"
EXPECTED = dict(windows=3, frames=900, late=30, under12=300, mid=570, over=30)


class Buckets(unittest.TestCase):
    def test_old_layout_six_buckets(self):
        self.assertEqual(pacing.pacing([PLAY, OLD, OLD, OLD]), EXPECTED)

    def test_new_layout_seven_buckets(self):
        self.assertEqual(pacing.pacing([PLAY, NEW, NEW, NEW]), EXPECTED)

    def test_both_layouts_in_one_log(self):
        self.assertEqual(pacing.pacing([PLAY, OLD, NEW, OLD]), EXPECTED)

    def test_only_play_windows_count(self):
        t = pacing.pacing([MENU, NEW, NEW, PLAY, NEW, MENU, OLD])
        self.assertEqual(t["windows"], 1)
        self.assertEqual(pacing.pacing([NEW, NEW])["windows"], 0)      # no draw count seen yet

    def test_a_wait_line_does_not_reset_the_draw_count(self):
        wait = "a frame: 0.0 draws left out (not ready), 0.00 waits for shaders or pipelines (0.0 ms)"
        self.assertEqual(pacing.pacing([PLAY, wait, NEW])["windows"], 1)

    def test_row(self):
        row = pacing.row("demo", EXPECTED).split()
        # run, minutes, shown a second, late a minute, share under 12 ms, share 12-25 ms, over 25 ms a minute
        self.assertEqual(row, ["demo", "0.2", "60.0", "120.0", "33.3", "63.3", "120.0"])
        self.assertIn("too few play windows (2)", pacing.row("demo", dict(EXPECTED, windows=2)))

    def test_run_name(self):
        self.assertEqual(pacing.run_name("examples/soak_a/log.txt"), "soak_a")
        self.assertEqual(pacing.run_name("bench\\run1\\log.txt"), "run1")
        self.assertEqual(pacing.run_name("log.txt"), "log.txt")


class SampleLog(unittest.TestCase):
    def test_sample_log(self):
        with open(os.path.join(SOAK_A, "log.txt"), encoding="utf-8") as f:
            t = pacing.pacing(f)
        self.assertEqual(t["windows"], 60)
        self.assertEqual(t["frames"], t["under12"] + t["mid"] + t["over"])   # the generator's buckets add up
        self.assertGreater(t["mid"], t["under12"])


if __name__ == "__main__":
    unittest.main()
