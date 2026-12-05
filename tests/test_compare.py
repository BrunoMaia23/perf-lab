import contextlib
import io
import os
import tempfile
import unittest

from perflab import compare

from ._support import EXPECTED_COMPARE, SOAK_A, SOAK_B, read_text


def slice_text(gpu, replay=10.0, fps=30.0):
    return "".join(f"vk: GPU time {g} ms a frame\na frame's replay time (ms): submit {replay}\n"
                   f"vi: 150 frames presented ({fps} fps over the last 5.0 s)\n" for g in gpu)


def put(folder, name, text):
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, name), "w", encoding="utf-8") as f:
        f.write(text)


class Pairing(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.a, self.b = os.path.join(self.tmp.name, "a"), os.path.join(self.tmp.name, "b")

    def tearDown(self):
        self.tmp.cleanup()

    def test_an_area_needs_three_gpu_readings_and_must_exist_on_both_sides(self):
        put(self.a, "area_00.txt", slice_text([10.0, 10.0, 10.0]))
        put(self.a, "area_01.txt", slice_text([20.0, 20.0, 20.0]))
        put(self.a, "area_02.txt", slice_text([30.0, 30.0, 30.0]))
        put(self.b, "area_00.txt", slice_text([11.0, 11.0, 11.0]))
        put(self.b, "area_01.txt", slice_text([20.0, 20.0]))            # two readings: not an area
        put(self.b, "area_03.txt", slice_text([40.0, 40.0, 40.0]))      # only on this side
        A, B = compare.areas(self.a), compare.areas(self.b)
        self.assertEqual(sorted(A), ["00", "01", "02"])
        self.assertEqual(sorted(B), ["00", "03"])
        rel, rows = compare.paired(A, B, 0)
        self.assertEqual(rows, [("00", 10.0, 11.0)])
        self.assertAlmostEqual(rel[0], 10.0)

    def test_the_median_of_an_area_absorbs_one_loading_reading(self):
        put(self.a, "area_00.txt", slice_text([1.2, 10.0, 10.2, 9.8, 10.1]))
        g, _, _ = compare.areas(self.a)["00"]
        self.assertEqual(compare.med(g), 10.0)

    def test_report_without_pairs_or_whole_logs_does_not_fail(self):
        put(self.a, "area_00.txt", slice_text([10.0, 10.0, 10.0]))
        os.makedirs(self.b)
        out = compare.report(self.a, self.b)
        self.assertEqual(out[0], "paired areas: 0")
        self.assertIn("no area with readings on both sides", out[1])
        self.assertIn("whole log A: no log.txt", out)

    def test_a_planted_difference_is_reported_with_its_sign(self):
        for i, base in enumerate([10.0, 12.0, 14.0, 16.0, 18.0, 20.0]):
            put(self.a, f"area_{i:02d}.txt", slice_text([base] * 3))
            put(self.b, f"area_{i:02d}.txt", slice_text([base * 0.9] * 3))
        out = compare.report(self.a, self.b)
        self.assertEqual(out[0], "paired areas: 6")
        self.assertIn("mean difference per area -10.0% (95% interval -10.0% to -10.0%)", out[1])
        self.assertIn("lower in 6 of 6 areas", out[1])
        p = float(out[1].rsplit("p(permutation) ", 1)[1])
        self.assertLess(p, 0.05)                                        # 2 of 64 sign choices: about 0.03


class EndToEnd(unittest.TestCase):
    """python -m perflab.compare examples/soak_a examples/soak_b, against the output kept in examples/."""

    def run_main(self):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = compare.main([SOAK_A, SOAK_B])
        return code, buf.getvalue()

    def test_output_matches_the_kept_copy(self):
        code, text = self.run_main()
        self.assertEqual(code, 0)
        kept = read_text(EXPECTED_COMPARE).splitlines()
        self.assertTrue(kept[0].startswith("SYNTHETIC"))
        self.assertEqual(text.splitlines(), kept[1:])

    def test_same_input_same_output(self):
        self.assertEqual(self.run_main(), self.run_main())

    def test_shape_of_the_result(self):
        _, text = self.run_main()
        lines = text.splitlines()
        self.assertEqual(lines[0], "paired areas: 11")                  # 12 areas in A, area 07 not reached in B
        self.assertTrue(lines[1].startswith("GPU ms/frame: "))
        lo, hi = lines[1].split("95% interval ")[1].split(")")[0].replace("%", "").split(" to ")
        self.assertLess(float(lo), 0.0)                                 # the planted 1% is inside an interval that holds zero
        self.assertGreater(float(hi), 0.0)
        self.assertIn("windows < 20 fps: 1 of 75", lines[-2])
        self.assertIn("windows < 20 fps: 1 of 69", lines[-1])

    def test_wrong_arguments_print_the_usage(self):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(compare.main([SOAK_A]), 2)
        self.assertIn("python -m perflab.compare", buf.getvalue())


if __name__ == "__main__":
    unittest.main()
