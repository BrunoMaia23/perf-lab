import math
import unittest

from perflab.stats import boot_ci, mean, med, med_pick, p10_pick, perm_p, pick, under, worst


class Picks(unittest.TestCase):
    def test_med_pick_is_an_observed_value_the_upper_one_when_even(self):
        self.assertEqual(med_pick([4, 1, 3, 2]), 3)
        self.assertEqual(med_pick([5, 1, 3]), 3)
        self.assertEqual(med([4, 1, 3, 2]), 2.5)         # the textbook median, used by the paired comparison

    def test_p10_pick(self):
        self.assertEqual(p10_pick(range(1, 21)), 3)      # 20 values: index 2
        self.assertEqual(p10_pick(range(1, 11)), 2)      # 10 values: index 1
        self.assertEqual(p10_pick(range(1, 10)), 1)      # under 10 values: the worst one
        self.assertEqual(p10_pick([7.5]), 7.5)

    def test_pick_agrees_with_p10_pick(self):
        for n in range(1, 301):
            v = list(range(n))
            self.assertEqual(pick(v, 0.1), p10_pick(v), n)
        self.assertEqual(pick([1, 2, 3], 1.0), 3)        # never past the end

    def test_empty_inputs_give_nan_not_an_error(self):
        for f in (med_pick, p10_pick, worst, mean, med):
            self.assertTrue(math.isnan(f([])), f.__name__)
        self.assertTrue(math.isnan(pick([], 0.1)))

    def test_under_and_worst(self):
        self.assertEqual(under([19.9, 20.0, 25.0], 20), 1)
        self.assertEqual(worst([30.0, 12.5, 40.0]), 12.5)
        self.assertEqual(mean([1.0, 2.0, 6.0]), 3.0)


class Resampling(unittest.TestCase):
    D = [-6.1, 3.2, 0.4, -1.8, 7.5, -2.2, 1.1, -0.9, 4.0, -3.3, 0.6]

    def test_bootstrap_is_deterministic_under_its_seed(self):
        a = boot_ci(self.D, n=3000)
        self.assertEqual(a, boot_ci(self.D, n=3000))
        self.assertEqual(boot_ci(self.D, n=3000, seed=7), boot_ci(self.D, n=3000, seed=7))
        self.assertNotEqual(a, boot_ci(self.D, n=3000, seed=7))

    def test_bootstrap_interval_is_ordered_and_holds_the_mean_of_this_sample(self):
        lo, hi = boot_ci(self.D, n=3000)
        self.assertLess(lo, hi)
        self.assertLess(lo, mean(self.D))
        self.assertLess(mean(self.D), hi)
        self.assertGreaterEqual(lo, min(self.D))
        self.assertLessEqual(hi, max(self.D))

    def test_bootstrap_of_a_constant_is_that_constant(self):
        lo, hi = boot_ci([2.0] * 8, n=500)
        self.assertAlmostEqual(lo, 2.0)
        self.assertAlmostEqual(hi, 2.0)

    def test_permutation_is_deterministic_under_its_seed(self):
        a = perm_p(self.D, n=3000)
        self.assertEqual(a, perm_p(self.D, n=3000))
        self.assertTrue(0.0 < a <= 1.0)

    def test_permutation_extremes(self):
        self.assertEqual(perm_p([1.0, -1.0, 2.0, -2.0], n=500), 1.0)      # observed mean 0: every draw is at least as far
        self.assertLess(perm_p([1.0] * 12, n=4000), 0.01)                 # all one sign: 2 of 4096 sign choices match
        self.assertGreater(perm_p(self.D, n=3000), 0.2)                   # a sample centred near zero is not "significant"


if __name__ == "__main__":
    unittest.main()
