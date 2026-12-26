# Writes the 768 bytes at state to the standard output and exits.
.globl finish
finish: li a0, 1
  la a1, state
  li a2, 768
  li a7, 64
  ecall
  li a0, 0
  li a7, 93
  ecall
