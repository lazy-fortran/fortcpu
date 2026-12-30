# fortcpu

fortcpu is a 64-bit RISC-V processor (RV64IM) written in standard Fortran with
[FortHDL](https://github.com/lazy-fortran/forthdl). It boots an operating system in
simulation. In a session of 4.4 billion cycles this system compiles itself, and the
SHA-256 hashes of the results are right. It has not run on a chip yet.

## Source

An excerpt from [the core](src/fortcpu_core.f90), which chooses the address of the next
instruction:

```fortran
holds = merge(merge(less, less_signed, f3%bit(1)), a == b, f3%bit(2)) &
    .neqv. f3%bit(0)
self%taken = named('taken', valid .and. .not. hazard .and. &
    (is_jal .or. is_jalr .or. (is_branch .and. holds)))
sum = named('sum', a + imm)
link = named('link', pc + 4)
target = merge(sum%bits(63, 1)//constant(0, 1), pc + offset, is_jalr)
self%next_pc = merge(target, link, self%taken)
self%next_pc = named('next_pc', merge(pc, self%next_pc, &
    stall .or. self%halted .or. .not. valid))
pc%next = self%next_pc
```

| File | Content |
|---|---|
| [`fortcpu_core.f90`](src/fortcpu_core.f90) | fetch, execute, write back |
| [`fortcpu_muldiv.f90`](src/fortcpu_muldiv.f90) | multiplication and division |
| [`fortcpu_system.f90`](src/fortcpu_system.f90) | core, memory and serial interface |
| [`run.f90`](sim/run.f90) | simulation of a memory image |

Verilog is generated into `build/` and never committed.

## Use

`sh sim/build.sh` builds the simulator `build/sim/run`. It needs fpm and gfortran. An image is
loaded and entered at 80200000 (hexadecimal):

```sh
build/sim/run IMAGE OUTPUT CYCLES [INPUT]
```

[verilator.sh](sim/verilator.sh) builds the simulator for the comparison with Verilator,
[ecp5.sh](sim/ecp5.sh) reports size and clock on a chip, and `sh test/session build/sim BOOT`
boots an operating system.

## Behaviour

- Memory of 512 MB begins at 80000000, the serial interface is at 10000000 (both
  hexadecimal). Byte 0 receives and sends, byte 5 shows its state.
- A load or store may have any address. One that crosses 8 bytes takes 2 cycles.
- An instruction takes 1 cycle, also a jump. An instruction that uses the value loaded
  just before waits 1 cycle. Multiplication and division take 66 cycles.
- `ecall` and every other system instruction halts. There are no interrupts, no control
  registers and no memory protection. `fence` and `fence.i` do nothing.

## Measurements

The session has 4,136,068,235 instructions in 4,418,466,513 cycles, 0.936 per cycle.

| Simulation of the first 100 million cycles | Speed |
|---|---|
| FortHDL, gfortran 16.2 `-O3 -march=native` | 50 MHz |
| Verilator 5.041, one thread, same options, exported Verilog | 14 MHz |

These are medians of 5 alternating runs on an AMD Ryzen 9 5950X that also had other work.
Both simulators finish the session in the same number of cycles with the same output.

On a Lattice ECP5 (LFE5U-85, speed grade 6) with 16 KB of memory, yosys and nextpnr
report 6019 logic cells, 517 flip-flops, 16 block memories and 33.8 MHz.

Two choices were measured on the session, with the clock as the mean of three placements:

| A loaded value | Address after a jump | Cycles / 10⁹ | Clock / MHz | Session / s |
|---|---|---|---|---|
| **waits 1 cycle** | **same cycle** | 4.42 | 33.5 | 132 |
| is used at once | same cycle | 4.35 | 30.2 | 144 |
| waits 1 cycle | waits 1 cycle | 4.95 | 33.7 | 147 |
| is used at once | waits 1 cycle | 4.88 | 33.0 | 148 |

The first is implemented. In all four, about 15 ns pass from the instruction memory
through decoding and registers before the arithmetic starts. A fourth stage at this place
is the next step for the clock.

## Tests

`fpm test` runs the 68 programs `rv64ui` and `rv64um` of the official
[riscv-tests](https://github.com/riscv-software-src/riscv-tests), which are not copied
here, and 40 random programs whose final registers and memory must equal those of
`qemu-riscv64`.

fortcpu is [MIT licensed](LICENSE).
