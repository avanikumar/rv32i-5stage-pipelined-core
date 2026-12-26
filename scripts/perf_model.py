#!/usr/bin/env python3
"""Analytical cycle count of the 5-stage pipeline, computed from the reference model's trace.

  cycles = retired instructions + 3 (pipeline fill) + load-use stalls + 2 * taken branches/jumps

where
  * a load-use stall is one extra cycle when an instruction needs the register that the load
    right before it writes, and
  * every taken branch or jump costs 2 cycles (the two wrong-path instructions are flushed);
    the last instruction (the end-of-program jump) is not counted, it has already been fetched.
"""
LOADS = 0b0000011
NO_RS1 = {0b0110111, 0b0010111, 0b1101111}          # lui, auipc, jal
USES_RS2 = {0b0110011, 0b1100011, 0b0100011}        # R-type, branch, store


def expected_cycles(rows):
    """rows: list of trace lines already split into fields [pc, instr, rd, wdata, saddr, sdata]."""
    n = len(rows)
    stalls = flushes = 0
    for i, row in enumerate(rows):
        instr = int(row[1], 16)
        op = instr & 0x7F
        if i > 0:
            prev = int(rows[i - 1][1], 16)
            if prev & 0x7F == LOADS:
                prd = (prev >> 7) & 31
                rs1, rs2 = (instr >> 15) & 31, (instr >> 20) & 31
                if prd != 0 and ((op not in NO_RS1 and rs1 == prd) or (op in USES_RS2 and rs2 == prd)):
                    stalls += 1
        if i < n - 1:
            if op in (0b1101111, 0b1100111):                        # jal, jalr: always redirect
                flushes += 1
            elif op == 0b1100011 and int(rows[i + 1][0], 16) != int(row[0], 16) + 4:   # taken branch
                flushes += 1
    return n + 3 + stalls + 2 * flushes