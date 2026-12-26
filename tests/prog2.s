        lui  x1, 0x8081F
        addi x1, x1, 0x2F3      # x1 = 0x8081F2F3
        sw   x1, 0(x0)
        lb   x2, 0(x0)          # 0xF3 sign-extended
        lbu  x3, 0(x0)          # 0xF3 zero-extended
        lb   x4, 3(x0)          # 0x80 sign-extended
        lbu  x5, 2(x0)          # 0x81
        lh   x6, 0(x0)          # 0xF2F3 sign-extended
        lhu  x7, 2(x0)          # 0x8081
        lh   x8, 2(x0)          # 0x8081 sign-extended
        addi x9, x0, 0x55
        sb   x9, 1(x0)          # word -> 0x808155F3
        lw   x10, 0(x0)
        addi x11, x0, 0x123
        sh   x11, 2(x0)         # word -> 0x012355F3
        lw   x12, 0(x0)
        addi x13, x0, 0x7E
        sb   x13, 3(x0)         # word -> 0x7E2355F3
        lw   x14, 0(x0)
        sb   x9, 5(x0)          # lane 1 of word 1
        lbu  x15, 5(x0)
end:    jal  x0, end