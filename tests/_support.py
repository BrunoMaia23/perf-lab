"""Paths and loaders shared by the tests."""
import importlib.util
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXAMPLES = os.path.join(ROOT, "examples")
SOAK_A = os.path.join(EXAMPLES, "soak_a")
SOAK_B = os.path.join(EXAMPLES, "soak_b")
EXPECTED_COMPARE = os.path.join(EXAMPLES, "expected_compare.txt")


def load_generator():
    """tools/make_sample_logs.py, loaded by path (tools/ is not a package)."""
    spec = importlib.util.spec_from_file_location("make_sample_logs", os.path.join(ROOT, "tools", "make_sample_logs.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def read_text(path):
    """Text with universal newlines, so a checkout that converts line endings still compares equal."""
    with open(path, encoding="utf-8") as f:
        return f.read()


def tree(folder):
    """{relative path: text} of every file under folder."""
    out = {}
    for base, _, names in os.walk(folder):
        for name in names:
            full = os.path.join(base, name)
            out[os.path.relpath(full, folder).replace("\\", "/")] = read_text(full)
    return out
