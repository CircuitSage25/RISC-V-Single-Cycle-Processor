.option norvc
.option norelax
.text
.globl _start
_start:
    addi x1, x0, 7
    addi x1, x1, 5
    add  x2, x1, x1
    sw   x2, 0(x0)
    lw   x3, 0(x0)
    sub  x4, x3, x1
    beq  x4, x1, taken
    sw   x1, 0(x0)
    .word 0
taken:
    lw   x5, 0(x0)
    sw   x5, 4(x0)
    lw   x6, 4(x0)
    bne  x6, x2, fail
    lw   x0, 0(x0)
    addi x0, x0, 1
    addi x7, x0, -1
    lui  x8, 0x80000
    auipc x9, 2
    jal  x10, subroutine
    jal  x0, after
subroutine:
    addi x10, x10, 1
    jalr x11, 0(x10)
    sw   x0, 4(x0)
after:
    addi x12, x0, 6
loop:
    addi x12, x12, -1
    bne  x12, x0, loop
    blt  x7, x8, fail
    bge  x8, x7, fail
    bltu x7, x8, fail
    bgeu x8, x7, fail
    blt  x8, x7, 1f
fail:
    .word 0
1:  bge  x7, x8, 2f
    .word 0
2:  bltu x8, x7, 3f
    .word 0
3:  bgeu x7, x8, 4f
    .word 0
4:  addi x13, x0, 256
    sw   x8, -8(x13)
    lw   x14, -8(x13)
    addi x15, x0, 14
    srai x15, x14, 31
