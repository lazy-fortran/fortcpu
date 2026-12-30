#!/bin/sh
# The simulator build/verilator/run from the exported Verilog. Needs verilator.
set -eu
cd "$(dirname "$0")/.."
[ -f build/sim/fortcpu.v ] || sh sim/build.sh
verilator --cc --exe --build -j 8 -O3 --x-assign fast --x-initial fast --noassert \
    -Wno-fatal -Wno-lint -CFLAGS "-O3 -march=native" \
    -MAKEFLAGS "OPT_FAST=-O3 OPT_SLOW=-O3 OPT_GLOBAL=-O3" --Mdir build/verilator \
    -o run sim/verilator.vlt build/sim/fortcpu.v "$PWD/sim/verilator.cpp"
