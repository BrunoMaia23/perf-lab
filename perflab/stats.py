"""Small statistics helpers, kept as the working copy had them.

Two medians live here on purpose. The window tables (summary, audit,
per_phase) pick an element of the sorted list, so every number they print is
a value that was really observed. The paired comparison uses the textbook
median. Changing either would change numbers already reported.
"""
import random
import statistics

NAN = float("nan")


def med_pick(v):
    """The element at len // 2 of the sorted values (the upper one when the count is even)."""
    s = sorted(v)
    return s[len(s) // 2] if s else NAN


def p10_pick(v):
    """The element at len // 10 of the sorted values: the "worst 10%" line of the tables."""
    s = sorted(v)
    return s[len(s) // 10] if s else NAN


def pick(v, share):
    """The element at int(share * len) of the sorted values (compare's whole-log p10 uses 0.1)."""
    s = sorted(v)
    return s[min(len(s) - 1, int(share * len(s)))] if s else NAN


def worst(v):
    return min(v) if v else NAN


def under(v, threshold):
    """How many values are under the threshold."""
    return sum(1 for x in v if x < threshold)


def mean(v):
    return sum(v) / len(v) if v else NAN


def med(x):
    return statistics.median(x) if x else NAN


def boot_ci(d, n=20000, seed=1):
    """95% percentile-bootstrap interval of the mean of d. The values of d are
    the resampling unit; the generator is seeded, so the same d gives the
    same interval."""
    rnd = random.Random(seed)
    k = len(d)
    means = sorted(sum(d[rnd.randrange(k)] for _ in range(k)) / k for _ in range(n))
    return means[int(0.025 * n)], means[int(0.975 * n)]


def perm_p(d, n=20000, seed=2):
    """Two-sided sign-flip permutation p-value of the mean of the paired
    differences d: how often a random choice of signs gives a mean at least
    as far from zero. Seeded."""
    rnd = random.Random(seed)
    obs = abs(sum(d) / len(d))
    hit = sum(1 for _ in range(n) if abs(sum(x if rnd.random() < 0.5 else -x for x in d) / len(d)) >= obs)
    return (hit + 1) / (n + 1)
