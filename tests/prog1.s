        addi x1, x0, 5
        addi x2, x0, 7
        add  x3, x1, x2
        sub  x4, x2, x1
        sw   x3, 0(x0)
        lw   x5, 0(x0)
        beq  x3, x5, skip1
        addi x6, x0, 99        # skipped
skip1:  addi x7, x0, 1
        jal  x8, skip2
        addi x9, x0, 55        # skipped
skip2:  addi x10, x0, 3
loop:   addi x10, x10, -1
        bne  x10, x0, loop
        lui  x11, 0x12345
end:    jal  x0, end