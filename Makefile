# make            the simulator build/sim/run
# make test       instruction tests. Needs RISC-V GCC and binutils, qemu-riscv64 and, at
#                 RISCV_TESTS, https://github.com/riscv-software-src/riscv-tests
# make session    boots an operating system, see test/session. Needs BOOT.
# make verilator  the simulator build/verilator/run from the exported Verilog
# make ecp5       size and clock on a Lattice ECP5. Needs yosys and nextpnr-ecp5.

# gfortran takes a module file of this folder before those of -J, also an old one
STRAY := $(wildcard *.mod *.smod)
ifneq ($(STRAY),)
$(info removed module files of other builds: $(STRAY))
$(shell rm -f $(STRAY))
endif

FC := gfortran
FFLAGS := -O3 -march=native -fwrapv
RISCV := riscv64-elf-
RISCV_TESTS :=
BOOT :=
# Memory in words of 8 bytes: 512 MB, on the chip 16 KB
WORDS := 67108864
CHIP_WORDS := 2048
GENERATE := fpm run fortcpu --profile release --
SOURCES := $(wildcard src/*.f90) app/fortcpu.f90 fpm.toml

build/sim/run: build/sim/fortcpu_sim.f90 sim/run.f90
	$(FC) $(FFLAGS) -Jbuild/sim $^ -o $@

build/sim/fortcpu_sim.f90: $(SOURCES)
	mkdir -p build/sim
	$(GENERATE) build/sim $(WORDS) counts

test: build/sim/run
	fpm build --profile release
	RISCV=$(RISCV) RISCV_TESTS=$(RISCV_TESTS) test/instructions build/sim

session: build/sim/run
	test/session build/sim $(BOOT)

verilator: build/sim/fortcpu_sim.f90
	verilator --cc --exe --build -j 8 -O3 --x-assign fast --x-initial fast --noassert \
	    -Wno-fatal -Wno-lint -CFLAGS "-O3 -march=native" \
	    -MAKEFLAGS "OPT_FAST=-O3 OPT_SLOW=-O3 OPT_GLOBAL=-O3" --Mdir build/verilator \
	    -o run sim/verilator.vlt build/sim/fortcpu.v $(CURDIR)/sim/verilator.cpp

ecp5: $(SOURCES)
	mkdir -p build/ecp5
	$(GENERATE) build/ecp5 $(CHIP_WORDS)
	cd build/ecp5 && yosys -q -l yosys.log -p "read_verilog fortcpu.v; \
	    synth_ecp5 -abc9 -top fortcpu -json fortcpu.json"
	cd build/ecp5 && nextpnr-ecp5 -q -l nextpnr.log --85k --package CABGA756 --speed 6 \
	    --json fortcpu.json --freq 80 --lpf-allow-unconstrained --timing-allow-fail
	grep -E 'TRELLIS_(COMB|FF|RAMW):|DP16KD:' build/ecp5/nextpnr.log
	grep 'Max frequency' build/ecp5/nextpnr.log | tail -1

clean:
	rm -rf build

.PHONY: test session verilator ecp5 clean
