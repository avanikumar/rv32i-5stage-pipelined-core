#!/usr/bin/env python3
"""Tiny RV32I assembler for the subset the core implements."""
import argparse
import re

ABI = ["zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2", "s0", "s1",
       "a0", "a1", "a2", "a3", "a4", "a5", "a6", "a7",
       "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9", "s10", "s11",
       "t3", "t4", "t5", "t6"]
REGS = {f"x{i}": i for i in range(32)}
REGS.update({n: i for i, n in enumerate(ABI)})
REGS["fp"] = 8

R_TYPE = {"add": (0x00, 0), "sub": (0x20, 0), "sll": (0x00, 1), "slt": (0x00, 2),
          "sltu": (0x00, 3), "xor": (0x00, 4), "srl": (0x00, 5), "sra": (0x20, 5),
          "or": (0x00, 6), "and": (0x00, 7)}
I_ALU = {"addi": 0, "slti": 2, "sltiu": 3, "xori": 4, "ori": 6, "andi": 7}
SHIFT_I = {"slli": (0x00, 1), "srli": (0x00, 5), "srai": (0x20, 5)}
BRANCH = {"beq": 0, "bne": 1, "blt": 4, "bge": 5, "bltu": 6, "bgeu": 7}
LOADS = {"lb": 0, "lh": 1, "lw": 2, "lbu": 4, "lhu": 5}
STORES = {"sb": 0, "sh": 1, "sw": 2}
SYSTEM = {"ecall": 0x00000073, "ebreak": 0x00100073, "fence": 0x0FF0000F}

def reg(tok):
    tok = tok.strip().lower()
    if tok not in REGS:
        raise ValueError(f"unknown register '{tok}'")
    return REGS[tok]


def num(tok):
    return int(tok.strip(), 0)


def check(value, lo, hi, what):
    if not lo <= value <= hi:
        raise ValueError(f"{what} {value} out of range [{lo}, {hi}]")
    return value


def enc_r(f7, rs2, rs1, f3, rd, op):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def enc_i(imm, rs1, f3, rd, op):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def enc_s(imm, rs2, rs1, f3, op):
    return (((imm >> 5) & 0x7F) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) \
        | ((imm & 0x1F) << 7) | op


def enc_b(imm, rs2, rs1, f3, op):
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 0x3F) << 25) | (rs2 << 20) \
        | (rs1 << 15) | (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | op


def enc_u(imm20, rd, op):
    return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | op


def enc_j(imm, rd, op):
    return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 0x3FF) << 21) \
        | (((imm >> 11) & 1) << 20) | (((imm >> 12) & 0xFF) << 12) | (rd << 7) | op


def expand(mn, ops):
    """Turn pseudo-instructions into real ones (each becomes exactly one)."""
    if mn == "nop":
        return "addi", ["x0", "x0", "0"]
    if mn == "mv":
        return "addi", [ops[0], ops[1], "0"]
    if mn == "li":
        return "addi", [ops[0], "x0", ops[1]]
    if mn == "j":
        return "jal", ["x0", ops[0]]
    if mn == "ret":
        return "jalr", ["x0", "ra", "0"]
    return mn, ops


def target(tok, labels, pc):
    tok = tok.strip()
    if tok in labels:
        return labels[tok] - pc
    return num(tok)


def encode(mn, ops, pc, labels):
    mem = re.compile(r"^(-?\w+)\((\w+)\)$")
    if mn in R_TYPE:
        f7, f3 = R_TYPE[mn]
        return enc_r(f7, reg(ops[2]), reg(ops[1]), f3, reg(ops[0]), 0b0110011)
    if mn in I_ALU:
        imm = check(num(ops[2]), -2048, 2047, "immediate")
        return enc_i(imm, reg(ops[1]), I_ALU[mn], reg(ops[0]), 0b0010011)
    if mn in SHIFT_I:
        f7, f3 = SHIFT_I[mn]
        sh = check(num(ops[2]), 0, 31, "shift amount")
        return enc_i((f7 << 5) | sh, reg(ops[1]), f3, reg(ops[0]), 0b0010011)
    if mn in LOADS:
        m = mem.match(ops[1].replace(" ", ""))
        imm = check(num(m.group(1)), -2048, 2047, "offset")
        return enc_i(imm, reg(m.group(2)), LOADS[mn], reg(ops[0]), 0b0000011)
    if mn in STORES:
        m = mem.match(ops[1].replace(" ", ""))
        imm = check(num(m.group(1)), -2048, 2047, "offset")
        return enc_s(imm, reg(ops[0]), reg(m.group(2)), STORES[mn], 0b0100011)
    if mn in SYSTEM:
        return SYSTEM[mn]
    if mn in BRANCH:
        off = target(ops[2], labels, pc)
        check(off, -4096, 4094, "branch offset")
        if off % 2:
            raise ValueError("branch offset must be even")
        return enc_b(off, reg(ops[1]), reg(ops[0]), BRANCH[mn], 0b1100011)
    if mn == "jal":
        off = target(ops[1], labels, pc)
        check(off, -(1 << 20), (1 << 20) - 2, "jump offset")
        if off % 2:
            raise ValueError("jump offset must be even")
        return enc_j(off, reg(ops[0]), 0b1101111)
    if mn == "jalr":
        imm = check(num(ops[2]), -2048, 2047, "immediate")
        return enc_i(imm, reg(ops[1]), 0, reg(ops[0]), 0b1100111)
    if mn == "lui":
        return enc_u(check(num(ops[1]), 0, 0xFFFFF, "lui immediate"), reg(ops[0]), 0b0110111)
    if mn == "auipc":
        return enc_u(check(num(ops[1]), 0, 0xFFFFF, "auipc immediate"), reg(ops[0]), 0b0010111)
    raise ValueError(f"unsupported instruction '{mn}'")


def assemble(text):
    labels, lines = {}, []
    for raw in text.splitlines():
        line = re.split(r"#|//", raw)[0].strip()
        while ":" in line:                      # label(s) at the start of the line
            label, line = line.split(":", 1)
            labels[label.strip()] = len(lines) * 4
            line = line.strip()
        if line:
            lines.append(line)
    words = []
    for i, line in enumerate(lines):
        parts = line.split(None, 1)
        mn = parts[0].lower()
        ops = [o.strip() for o in parts[1].split(",")] if len(parts) > 1 else []
        mn, ops = expand(mn, ops)
        try:
            words.append(encode(mn, ops, i * 4, labels))
        except (ValueError, AttributeError, IndexError) as e:
            raise ValueError(f"line '{line}': {e}") from e
    return words


def main():
    ap = argparse.ArgumentParser(description="Assemble RV32I source into a hex file")
    ap.add_argument("source")
    ap.add_argument("-o", "--output", required=True)
    args = ap.parse_args()
    with open(args.source) as f:
        words = assemble(f.read())
    with open(args.output, "w") as f:
        f.write("\n".join(f"{w:08X}" for w in words) + "\n")
    print(f"Assembled {len(words)} instructions -> {args.output}")


if __name__ == "__main__":
    main()