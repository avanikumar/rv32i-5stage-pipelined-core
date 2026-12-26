import os
import shutil
import subprocess
import sys

import pytest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
sys.path.insert(0, os.path.join(ROOT, "scripts"))
from assemble import assemble  # noqa: E402

pytestmark = pytest.mark.skipif(shutil.which("g++") is None, reason="g++ not installed")


@pytest.fixture(scope="module")
def iss(tmp_path_factory):
    out = str(tmp_path_factory.mktemp("iss") / "iss")
    subprocess.run(["g++", "-O2", "-std=c++17", "-o", out,
                    os.path.join(ROOT, "iss", "rv32i_iss.cpp")], check=True)
    return out


def final_regs(iss, hex_path):
    text = subprocess.run([iss, hex_path, "-r"], capture_output=True, text=True, check=True).stdout
    regs = {}
    for line in text.splitlines():
        if line.startswith("x"):
            name, val = line.split("=")
            regs[int(name[1:])] = int(val, 16)
    return regs


def test_prog1_final_registers(iss):
    r = final_regs(iss, os.path.join(HERE, "prog1.hex"))
    expect = {1: 5, 2: 7, 3: 12, 4: 2, 5: 12, 6: 0, 7: 1, 8: 40, 9: 0, 10: 0, 11: 0x12345000}
    for reg, val in expect.items():
        assert r[reg] == val, f"x{reg}"


def test_prog2_loads_and_stores(iss, tmp_path):
    with open(os.path.join(HERE, "prog2.s")) as f:
        words = assemble(f.read())
    hex_path = str(tmp_path / "prog2.hex")
    with open(hex_path, "w") as f:
        f.write("\n".join(f"{w:08X}" for w in words) + "\n")
    r = final_regs(iss, hex_path)
    expect = {1: 0x8081F2F3, 2: 0xFFFFFFF3, 3: 0xF3, 4: 0xFFFFFF80, 5: 0x81,
              6: 0xFFFFF2F3, 7: 0x8081, 8: 0xFFFF8081, 10: 0x808155F3,
              12: 0x012355F3, 14: 0x7E2355F3, 15: 0x55}
    for reg, val in expect.items():
        assert r[reg] == val, f"x{reg}"


def test_trace_ends_at_self_jump(iss):
    out = subprocess.run([iss, os.path.join(HERE, "prog1.hex")],
                         capture_output=True, text=True, check=True).stdout.splitlines()
    assert out[-1].split()[1] == "0000006f"