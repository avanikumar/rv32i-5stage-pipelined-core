# Start-up code: set the stack, clear .bss, call main, then stop.
# main's return value (a0) is the number of failed checks: 0 means the test passed.
    .section .text.start
    .globl _start
_start:
    la    sp, _stack_top
    la    t0, __bss_start
    la    t1, __bss_end
1:  bgeu  t0, t1, 2f
    sw    zero, 0(t0)
    addi  t0, t0, 4
    j     1b
2:  call  main
3:  j     3b                 # "jal x0, 0": the model and the testbench stop here