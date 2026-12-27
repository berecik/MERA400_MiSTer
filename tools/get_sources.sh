#!/bin/sh
# get_sources.sh: fetches what the tests need into zrodla/ (not kept in this repository):
# the em400 emulator with its test programs, the emas assembler, which it builds, the MEGA boot PROM
# and the PROM of the real-time clock (boot.rom, made from the em400 sources) and the CROOK-5 disk image from mera400.pl.
# Needs git, cmake, a C compiler, bison, flex, python3, curl and unzip.
P="$(cd "$(dirname "$0")/.." && pwd)"; Z="$P/zrodla"; mkdir -p "$Z" && cd "$Z" || exit 1
for r in em400 emas emawp mera400f; do [ -d $r ] || git clone --depth 1 https://github.com/jakubfi/$r.git || exit 1; done
(cd emawp && cmake -B build -DCMAKE_INSTALL_PREFIX="$Z/prefix" -DCMAKE_BUILD_TYPE=Release && cmake --build build && cmake --install build) || exit 1
(cd emas && cmake -B build -DCMAKE_INSTALL_PREFIX="$Z/prefix" -DCMAKE_PREFIX_PATH="$Z/prefix" && cmake --build build && cmake --install build) || exit 1
echo "emas: $Z/prefix/bin/emas (run it with LD_LIBRARY_PATH=$Z/prefix/lib)"
python3 "$P/tools/make_prom.py" em400/src/mem/mega_prom.c boot.rom em400/src/io/cchar/meclo_prom.c || exit 1
mkdir -p images/crook && cd images/crook || exit 1
[ -f crook5-p8f-1.1.1.img ] || { curl -fsSLO https://mera400.pl/img/crook5-p8f-1.1.1.zip && unzip -o -q crook5-p8f-1.1.1.zip; } || exit 1
echo "MEGA PROM: $Z/boot.rom; CROOK-5: $Z/images/crook/crook5-p8f-1.1.1.img"
