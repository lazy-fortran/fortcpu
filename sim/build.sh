#!/bin/sh
# The simulator build/sim/run. FFLAGS: options for gfortran
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/sim
# 512 MB of memory, in words of 8 bytes
fpm run fortcpu --profile release -- build/sim 67108864 counts
# shellcheck disable=SC2086
gfortran ${FFLAGS:--O3 -march=native -fwrapv} -Jbuild/sim build/sim/fortcpu_sim.f90 sim/run.f90 -o build/sim/run
