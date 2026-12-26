#!/bin/sh
# get_sources.sh: fetches what the tests need into zrodla/ (not kept in this repository):
# the em400 emulator with its test programs, and the emas assembler, which it builds.
# Needs git, cmake, a C compiler, bison and flex.
P="$(cd "$(dirname "$0")/.." && pwd)"; Z="$P/zrodla"; mkdir -p "$Z" && cd "$Z" || exit 1
for r in em400 emas emawp mera400f; do [ -d $r ] || git clone --depth 1 https://github.com/jakubfi/$r.git || exit 1; done
(cd emawp && cmake -B build -DCMAKE_INSTALL_PREFIX="$Z/prefix" -DCMAKE_BUILD_TYPE=Release && cmake --build build && cmake --install build) || exit 1
(cd emas && cmake -B build -DCMAKE_INSTALL_PREFIX="$Z/prefix" -DCMAKE_PREFIX_PATH="$Z/prefix" && cmake --build build && cmake --install build) || exit 1
echo "emas: $Z/prefix/bin/emas (run it with LD_LIBRARY_PATH=$Z/prefix/lib)"
