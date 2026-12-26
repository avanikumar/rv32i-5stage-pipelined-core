import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "scripts"))
from compare_trace import compare   # noqa: E402
from gen_random import generate     # noqa: E402
from assemble import assemble       # noqa: E402

L1 = "00000000 00500093 01 00000005 00000000 00000000\n"
L2 = "00000004 00700113 02 00000007 00000000 00000000\n"


def write(path, text):
    path.write_text(text)
    return str(path)


def test_identical_traces_match(tmp_path):
    a = write(tmp_path / "a", L1 + L2)
    b = write(tmp_path / "b", L1 + L2)
    assert compare(a, b) is None


def test_mismatch_is_located(tmp_path):
    a = write(tmp_path / "a", L1 + L2)
    b = write(tmp_path / "b", L1 + L2.replace("00000007 00000000", "00000008 00000000"))
    msg = compare(a, b)
    assert "instruction #2" in msg and "wdata" in msg


def test_length_mismatch(tmp_path):
    a = write(tmp_path / "a", L1 + L2)
    b = write(tmp_path / "b", L1)
    assert "length mismatch" in compare(a, b)


def test_generator_is_deterministic_and_assembles():
    assert generate(7) == generate(7)
    assert generate(7) != generate(8)
    for seed in range(1, 30):
        assert len(assemble(generate(seed))) > 60

def test_ignore_nops_filters_wrong_path_bubbles(tmp_path):
    nop = "00000008 00000013 00 00000000 00000000 00000000\n"
    a = write(tmp_path / "a", L1 + L2)
    b = write(tmp_path / "b", L1 + nop + L2)
    assert compare(a, b) is not None
    assert compare(a, b, ignore_nops=True) is None