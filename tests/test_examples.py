"""The files under examples/ are exactly what tools/make_sample_logs.py writes, and say so in their first line.

To refresh them after changing the generator, run the suite once with the
environment variable PERFLAB_UPDATE_EXAMPLES=1 (or run the generator itself
and copy the new output of perflab.compare into examples/expected_compare.txt).
"""
import contextlib
import io
import os
import shutil
import tempfile
import unittest

from perflab import compare

from ._support import EXAMPLES, EXPECTED_COMPARE, SOAK_A, SOAK_B, load_generator, tree

gen = load_generator()


def setUpModule():
    if os.environ.get("PERFLAB_UPDATE_EXAMPLES") != "1":
        return
    for folder in (SOAK_A, SOAK_B):
        shutil.rmtree(folder, ignore_errors=True)
    gen.build(EXAMPLES)
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        compare.main([SOAK_A, SOAK_B])
    with open(EXPECTED_COMPARE, "w", encoding="utf-8", newline="\n") as f:
        f.write("SYNTHETIC DEMO DATA: output of `python -m perflab.compare examples/soak_a examples/soak_b`\n" + buf.getvalue())


class Generator(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.tmp.cleanup()

    def test_two_builds_are_identical(self):
        one, two = os.path.join(self.tmp.name, "one"), os.path.join(self.tmp.name, "two")
        gen.build(one)
        gen.build(two)
        self.assertEqual(tree(one), tree(two))

    def test_committed_examples_are_what_the_generator_writes(self):
        fresh = os.path.join(self.tmp.name, "fresh")
        written = gen.build(fresh)
        made = tree(fresh)
        self.assertEqual(sorted(made), sorted(written))
        kept = {k: v for k, v in tree(EXAMPLES).items() if k.startswith(("soak_a/", "soak_b/"))}
        self.assertEqual(sorted(kept), sorted(made))
        for name in sorted(made):
            self.assertEqual(kept[name], made[name], name)

    def test_layout(self):
        made = tree(EXAMPLES)
        self.assertEqual(sum(1 for k in made if k.startswith("soak_a/area_")), 12)
        self.assertEqual(sum(1 for k in made if k.startswith("soak_b/area_")), 11)
        self.assertNotIn("soak_b/area_07.txt", made)
        for run in ("soak_a", "soak_b"):
            self.assertIn(f"{run}/log.txt", made)
            self.assertIn(f"{run}/phases.txt", made)

    def test_every_example_file_says_it_is_synthetic_in_its_first_line(self):
        for name, text in tree(EXAMPLES).items():
            self.assertTrue(text.startswith("SYNTHETIC"), name)


if __name__ == "__main__":
    unittest.main()
