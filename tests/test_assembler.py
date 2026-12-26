import os
import sys

import pytest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "scripts"))
from assemble import assemble  # noqa: E402


@pytest.mark.parametrize("src, word", [
    ("addi x1, x0, -1",     0xFFF00093),
    ("add x3, x1, x2",      0x002081B3),
    ("sub x3, x1, x2",      0x402081B3),
    ("and x3, x1, x2",      0x0020F1B3),
    ("slt x3, x1, x2",      0x0020A1B3),
    ("srli x1, x1, 3",      0x0030D093),
    ("srai x1, x1, 3",      0x4030D093),
    ("lw x3, -4(x1)",       0xFFC0A183),
    ("lb x3, -4(x1)",       0xFFC08183),
    ("lh x3, -4(x1)",       0xFFC09183),
    ("lbu x3, -4(x1)",      0xFFC0C183),
    ("lhu x3, -4(x1)",      0xFFC0D183),
    ("sb x2, 8(x1)",        0x00208423),
    ("sh x2, 8(x1)",        0x00209423),
    ("ecall",               0x00000073),
    ("ebreak",              0x00100073),
    ("fence",               0x0FF0000F),
    ("sw x2, 8(x1)",        0x0020A423),
    ("beq x1, x2, 8",       0x00208463),
    ("lui x5, 0x12345",     0x123452B7),
    ("auipc x1, 1",         0x00001097),
    ("jal x0, 8",           0x0080006F),
    ("jalr x0, x1, 0",      0x00008067),
])
def test_single_instruction_encodings(src, word):
    assert assemble(src) == [word]


def test_prog1_matches_handwritten_hex():
    with open(os.path.join(HERE, "prog1.s")) as f:
        words = assemble(f.read())
    with open(os.path.join(HERE, "prog1.hex")) as f:
        expected = [int(line, 16) for line in f if line.strip()]
    assert words == expected


def test_label_offsets():
    assert assemble("top: addi x1, x0, 1\n bne x1, x0, top") == [0x00100093, 0xFE009EE3]


@pytest.mark.parametrize("bad", [
    "addi x1, x0, 5000",
    "addi x99, x0, 1",
    "slli x1, x1, 32",
    "mul x1, x2, x3",
])
def test_bad_input_raises(bad):
    with pytest.raises(ValueError):
        assemble(bad)