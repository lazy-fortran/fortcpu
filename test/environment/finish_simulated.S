# Sends the 768 bytes at state to the serial interface and halts.
.globl finish
finish: la x5, state
  li x6, 0x10000000
  addi x7, x5, 768
1: lbu x8, 0(x5)
  sb x8, 0(x6)
  addi x5, x5, 1
  bne x5, x7, 1b
  ecall
