import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "scripts"))
from assemble import assemble           # noqa: E402
from perf_model import expected_cycles  # noqa: E402


def rows_for(asm, pcs, skip=()):
    """Fake trace rows: the assembled instructions that are executed, at the given pcs.
    `skip` lists instruction indexes that the program jumps over."""
    words = [w for i, w in enumerate(assemble(asm)) if i not in skip]
    return [[f"{pc:08x}", f"{w:08x}", "00", "0", "0", "0"] for pc, w in zip(pcs, words)]


def test_straight_line_code_needs_only_pipeline_fill():
    rows = rows_for("addi x1, x0, 1\naddi x2, x1, 1\naddi x3, x2, 1\nend: jal x0, end\n", [0, 4, 8, 12])
    assert expected_cycles(rows) == 4 + 3          # forwarding: no stalls


def test_load_use_costs_one_cycle():
    rows = rows_for("lw x1, 0(x0)\nadd x2, x1, x1\nend: jal x0, end\n", [0, 4, 8])
    assert expected_cycles(rows) == 3 + 3 + 1


def test_load_into_x0_and_unused_operand_do_not_stall():
    rows = rows_for("lw x0, 0(x0)\nadd x2, x0, x0\nlw x5, 0(x0)\nlui x6, 1\nend: jal x0, end\n", [0, 4, 8, 12, 16])
    assert expected_cycles(rows) == 5 + 3


def test_taken_branch_costs_two_cycles_not_taken_costs_none():
    taken = rows_for("beq x0, x0, L\nnop\nL: jal x0, L\n", [0, 8], skip=(1,))
    assert expected_cycles(taken) == 2 + 3 + 2
    not_taken = rows_for("bne x0, x0, L\nL: jal x0, L\n", [0, 4])
    assert expected_cycles(not_taken) == 2 + 3