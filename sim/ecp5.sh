#!/bin/sh
# Size and clock on a Lattice ECP5. Needs yosys and nextpnr-ecp5.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/ecp5
# 16 KB of memory, in words of 8 bytes
fpm run fortcpu --profile release -- build/ecp5 2048
cd build/ecp5
yosys -q -l yosys.log -p "read_verilog fortcpu.v; synth_ecp5 -abc9 -top fortcpu -json fortcpu.json"
nextpnr-ecp5 -q -l nextpnr.log --85k --package CABGA756 --speed 6 \
    --json fortcpu.json --freq 80 --lpf-allow-unconstrained --timing-allow-fail
grep -E 'TRELLIS_(COMB|FF|RAMW):|DP16KD:' nextpnr.log
grep 'Max frequency' nextpnr.log | tail -1
