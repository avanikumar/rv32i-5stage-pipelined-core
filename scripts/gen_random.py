#!/usr/bin/env python3
"""Random RV32I program generator.  Programs are loop-free (branches and jumps only go
forward), so they always terminate at the final 'jal x0, end' self-loop."""
import argparse
import random
import re

R_OPS = ["add", "sub", "sll", "slt", "sltu", "xor", "srl", "sra", "or", "and"]
I_OPS = ["addi", "slti", "sltiu", "xori", "ori", "andi"]
SH_OPS = ["slli", "srli", "srai"]
BR_OPS = ["beq", "bne", "blt", "bge", "bltu", "bgeu"]
LOADS = [("lb", 1), ("lbu", 1), ("lh", 2), ("lhu", 2), ("lw", 4)]
STORES = [("sb", 1), ("sh", 2), ("sw", 4)]


def space_out(asm, nops=3):
    """Put `nops` nops after every instruction.  A program spaced like this has no data or
    control hazards on a pipeline without forwarding, stalls or flushes."""
    out = []
    for raw in asm.splitlines():
        line = re.split(r"#|//", raw)[0].strip()
        while ":" in line:
            label, line = line.split(":", 1)
            out.append(label.strip() + ":")
            line = line.strip()
        if line:
            out.append(line)
            out.extend(["nop"] * nops)
    return "\n".join(out) + "\n"


def pad_for_forwarding(asm, load_nop=True):
    """Padding for a pipeline WITH forwarding but without a flush: two nops after every branch
    or jump.  load_nop=True (Step 6, no stall yet) also puts one nop after every load."""
    out = []
    for raw in asm.splitlines():
        line = re.split(r"#|//", raw)[0].strip()
        while ":" in line:
            label, line = line.split(":", 1)
            out.append(label.strip() + ":")
            line = line.strip()
        if line:
            out.append(line)
            mn = line.split()[0]
            if load_nop and mn in ("lb", "lbu", "lh", "lhu", "lw"):
                out.append("nop")
            elif mn in BR_OPS or mn in ("jal", "jalr"):
                out.extend(["nop", "nop"])
    return "\n".join(out) + "\n"


def pad_program(asm, pad):
    """pad: None (no padding), 'full' (3 nops after everything, Step 5), 'fwd' (Step 6) or
    'stall' (Step 7: only the 2 nops after branches and jumps)."""
    if pad == "full":
        return space_out(asm)
    if pad == "fwd":
        return pad_for_forwarding(asm)
    if pad == "stall":
        return pad_for_forwarding(asm, load_nop=False)
    return asm


def generate(seed, n_instr=60, pad=None):
    rnd = random.Random(seed)
    # x16..x31 are reserved.  Writes to x0 happen now and then: they must never change anything.
    dest = lambda: "x0" if rnd.random() < 0.05 else f"x{rnd.randint(1, 15)}"
    src = lambda: f"x{rnd.randint(0, 15)}"
    # Spaced programs run on a pipeline without forwarding: a taken jump skips its spacing nops,
    # so nothing may read a link register soon after.  Use registers nobody reads.
    link = (lambda: f"x{rnd.randint(16, 28)}") if pad == "full" else dest
    lines = []
    for r in range(1, 16):                              # random starting values
        lines.append(f"lui x{r}, {rnd.randint(0, 0xFFFFF):#x}")
        lines.append(f"addi x{r}, x{r}, {rnd.randint(-2048, 2047)}")
    lines.append("addi x31, x0, 256")                   # data base register
    pending = {}                                        # item index -> labels placed before it
    items = []
    label_id = 0
    for _ in range(n_instr):
        kind = rnd.choices(["r", "i", "sh", "lui", "auipc", "ld", "st", "br", "jal", "jalr"],
                           weights=[16, 12, 8, 4, 3, 14, 16, 12, 4, 6])[0]
        here = len(items)
        label_here = "".join(f"L{l}:\n" for l in pending.pop(here, []))
        if kind == "r":
            text = f"{rnd.choice(R_OPS)} {dest()}, {src()}, {src()}"
        elif kind == "i":
            text = f"{rnd.choice(I_OPS)} {dest()}, {src()}, {rnd.randint(-2048, 2047)}"
        elif kind == "sh":
            text = f"{rnd.choice(SH_OPS)} {dest()}, {src()}, {rnd.randint(0, 31)}"
        elif kind == "lui":
            text = f"lui {dest()}, {rnd.randint(0, 0xFFFFF):#x}"
        elif kind == "auipc":
            text = f"auipc {dest()}, {rnd.randint(0, 0xFFFFF):#x}"
        elif kind in ("ld", "st"):
            mn, size = rnd.choice(LOADS if kind == "ld" else STORES)
            off = rnd.randrange(0, 48, size)            # small window: loads often hit stored data
            base = rnd.choice(["x0", "x31"])
            reg = dest() if kind == "ld" else src()
            text = f"{mn} {reg}, {off}({base})"
        elif kind in ("br", "jal"):
            target = here + 1 + rnd.randint(1, 4)       # forward only
            label_id += 1
            pending.setdefault(target, []).append(label_id)
            if kind == "br":
                text = f"{rnd.choice(BR_OPS)} {src()}, {src()}, L{label_id}"
            else:
                text = f"jal {link()}, L{label_id}"
        else:                                           # jalr: land just after the addi below
            jr_off = rnd.choice({"full": [48, 49], "fwd": [20, 21], "stall": [20, 21]}.get(pad, [12, 13]))   # odd: bit 0 must be cleared
            text = f"auipc x30, 0\njalr {link()}, x30, {jr_off}\naddi x29, x29, 1"
        items.append(label_here + text)
    tail = "".join(f"L{l}:\n" for l in sorted(sum((v for v in pending.values()), [])))
    lines.extend(items)
    lines.append("addi x29, x29, 1")                   # a branch to the end must skip at least one instruction
    lines.append(tail + "end: jal x0, end")
    asm = "\n".join(lines) + "\n"
    return pad_program(asm, pad)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("seed", type=int)
    ap.add_argument("-n", type=int, default=60)
    ap.add_argument("-o", "--output", required=True)
    a = ap.parse_args()
    with open(a.output, "w") as f:
        f.write(generate(a.seed, a.n))