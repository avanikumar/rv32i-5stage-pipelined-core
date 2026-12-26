// RV32I instruction-set simulator: the golden reference model for the core.
// Usage: rv32i_iss program.hex [-r]
//   Prints one trace line per retired instruction:
//     PC INSTR RD WDATA SADDR SDATA   (all hex except RD; RD=0 means no register write,
//                                      SADDR=SDATA=0 means no store)
//   With -r it also prints the final register file as lines "xN=VALUE".
// Memories match the RTL: separate 1024-word instruction memory and 4 KB data memory,
// little-endian, aligned accesses, ecall/ebreak/fence are no-ops, pc starts at 0.
// The program ends at the instruction "jal x0, 0" (a jump to itself).
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cstdlib>

static const uint32_t IMEM_WORDS = 1024, DMEM_BYTES = 4096;

static uint32_t imem[IMEM_WORDS];
static uint8_t  dmem[DMEM_BYTES];
static uint32_t x[32];

static int32_t sext(uint32_t v, int bits) {
    uint32_t m = 1u << (bits - 1);
    return (int32_t)((v ^ m) - m);
}

static uint32_t ld(uint32_t addr, int bytes) {
    uint32_t v = 0;
    for (int i = 0; i < bytes; i++) v |= (uint32_t)dmem[(addr + i) & (DMEM_BYTES - 1)] << (8 * i);
    return v;
}

static void st(uint32_t addr, uint32_t val, int bytes) {
    for (int i = 0; i < bytes; i++) dmem[(addr + i) & (DMEM_BYTES - 1)] = (val >> (8 * i)) & 0xFF;
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: %s program.hex [-r]\n", argv[0]); return 2; }
    bool dump_regs = (argc > 2 && strcmp(argv[2], "-r") == 0);

    FILE *f = fopen(argv[1], "r");
    if (!f) { fprintf(stderr, "cannot open %s\n", argv[1]); return 2; }
    char line[256];
    uint32_t n = 0;
    while (fgets(line, sizeof line, f) && n < IMEM_WORDS) {
        char *p = line;
        while (*p == ' ' || *p == '\t') p++;
        if (*p == '\n' || *p == '\r' || *p == '\0' || *p == '/' || *p == '#') continue;
        imem[n++] = (uint32_t)strtoul(p, nullptr, 16);
    }
    fclose(f);

    uint32_t pc = 0;
    for (uint64_t step = 0; step < 1000000; step++) {
        uint32_t i = imem[(pc >> 2) & (IMEM_WORDS - 1)];
        uint32_t opcode = i & 0x7F, rd = (i >> 7) & 31, f3 = (i >> 12) & 7;
        uint32_t rs1 = (i >> 15) & 31, rs2 = (i >> 20) & 31, bit30 = (i >> 30) & 1;
        int32_t imm_i = sext(i >> 20, 12);
        int32_t imm_s = sext(((i >> 25) << 5) | ((i >> 7) & 31), 12);
        int32_t imm_b = sext(((i >> 31) << 12) | (((i >> 7) & 1) << 11) |
                             (((i >> 25) & 0x3F) << 5) | (((i >> 8) & 0xF) << 1), 13);
        uint32_t imm_u = i & 0xFFFFF000u;
        int32_t imm_j = sext(((i >> 31) << 20) | (((i >> 12) & 0xFF) << 12) |
                             (((i >> 20) & 1) << 11) | (((i >> 21) & 0x3FF) << 1), 21);

        uint32_t a = x[rs1], b = x[rs2];
        uint32_t next = pc + 4;
        bool write = false;
        uint32_t val = 0, s_addr = 0, s_data = 0;

        switch (opcode) {
        case 0x33: case 0x13: {                       // R-type and I-type ALU
            bool is_r = (opcode == 0x33);
            uint32_t o = is_r ? b : (uint32_t)imm_i;
            write = true;
            switch (f3) {
            case 0: val = (is_r && bit30) ? a - o : a + o; break;
            case 1: val = a << (o & 31); break;
            case 2: val = ((int32_t)a < (int32_t)o); break;
            case 3: val = (a < o); break;
            case 4: val = a ^ o; break;
            case 5: val = bit30 ? (uint32_t)((int32_t)a >> (o & 31)) : a >> (o & 31); break;
            case 6: val = a | o; break;
            case 7: val = a & o; break;
            }
            break; }
        case 0x03: {                                  // loads
            uint32_t addr = a + imm_i;
            write = true;
            switch (f3) {
            case 0: val = (uint32_t)sext(ld(addr, 1), 8); break;   // lb
            case 1: val = (uint32_t)sext(ld(addr, 2), 16); break;  // lh
            case 4: val = ld(addr, 1); break;                      // lbu
            case 5: val = ld(addr, 2); break;                      // lhu
            default: val = ld(addr, 4); break;                     // lw
            }
            break; }
        case 0x23: {                                  // stores
            uint32_t addr = a + imm_s;
            int bytes = (f3 == 0) ? 1 : (f3 == 1) ? 2 : 4;
            s_addr = addr;
            s_data = (bytes == 4) ? b : (b & ((1u << (8 * bytes)) - 1));
            st(addr, b, bytes);
            break; }
        case 0x63: {                                  // branches
            bool take = false;
            switch (f3) {
            case 0: take = (a == b); break;
            case 1: take = (a != b); break;
            case 4: take = ((int32_t)a < (int32_t)b); break;
            case 5: take = ((int32_t)a >= (int32_t)b); break;
            case 6: take = (a < b); break;
            case 7: take = (a >= b); break;
            }
            if (take) next = pc + imm_b;
            break; }
        case 0x6F: write = true; val = pc + 4; next = pc + imm_j; break;                  // jal
        case 0x67: write = true; val = pc + 4; next = (a + imm_i) & ~1u; break;          // jalr
        case 0x37: write = true; val = imm_u; break;                                      // lui
        case 0x17: write = true; val = pc + imm_u; break;                                 // auipc
        default: break;                                                                   // no-op
        }

        uint32_t logged_rd = (write && rd != 0) ? rd : 0;
        uint32_t logged_val = logged_rd ? val : 0;
        if (logged_rd) x[rd] = val;
        printf("%08x %08x %02u %08x %08x %08x\n", pc, i, logged_rd, logged_val, s_addr, s_data);

        if (i == 0x0000006F) break;                   // jal x0, 0 : end of program
        pc = next;
    }
    if (dump_regs) for (int r = 0; r < 32; r++) printf("x%d=%08x\n", r, x[r]);
    return 0;
}