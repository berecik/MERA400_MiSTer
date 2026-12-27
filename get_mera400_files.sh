#!/bin/bash
# get_mera400_files.sh: downloads what the MX-16 machine of the MERA400 core needs and puts it in games/MERA400:
#   boot.rom               the boot PROM of the MEGA memory, made from the copy in the sources of the em400
#                          emulator (https://github.com/jakubfi/em400, src/mem/mega_prom.c)
#   crook5-p8f-1.1.1.img   a Winchester disk image with the CROOK-5 operating system, from https://mera400.pl
# Neither is part of the core. Files that are already there are never replaced.
# Usage: get_mera400_files.sh [target directory]     (run it once from the MiSTer Scripts menu)
PROM_URL="https://raw.githubusercontent.com/jakubfi/em400/81c4c8e68eac12e85046e798009a85db6e94cfa8/src/mem/mega_prom.c"
PROM_SUM=9f32e68a8984edb5ba55dc7ca06818838aa732f0cfe8a35b47e7a266aa8a0cdc
IMG=crook5-p8f-1.1.1.img
IMG_URL="https://mera400.pl/img/crook5-p8f-1.1.1.zip"
IMG_SUM=cfabe9339e0962a97192536596bef02e7e5f926f8b06fec580588daf6e9af37c
DIR="${1:-/media/fat/games/MERA400}"
CA=""; [ -f /etc/ssl/certs/cacert.pem ] && CA="--cacert /etc/ssl/certs/cacert.pem"
fail() { echo "ERROR: $1"; exit 1; }
TMP="$(mktemp -d)" || fail "no temporary directory"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$DIR" || fail "cannot make $DIR"

put() {  # put file checksum name
	echo "$2  $1" | sha256sum -c - >/dev/null 2>&1 || fail "wrong checksum: $3"
	cp "$1" "$DIR/$3.new" && mv "$DIR/$3.new" "$DIR/$3" || fail "cannot write $DIR/$3"
	echo "Done: $DIR/$3"
}

if [ -e "$DIR/boot.rom" ]; then echo "$DIR/boot.rom is already there, not changed"; else
	echo "Downloading the MEGA PROM"
	curl $CA -s -S -f -L -m 120 -o "$TMP/prom.c" "$PROM_URL" || fail "cannot download the MEGA PROM"
	# 4096 words, the high byte first
	python3 - "$TMP/prom.c" "$TMP/boot.rom" <<'PY' || fail "cannot convert the MEGA PROM"
import re, sys
src = open(sys.argv[1]).read()
words = [int(x, 16) for x in re.findall(r'0x([0-9a-fA-F]+)', src[src.index('{') + 1:src.rindex('}')])]
assert 0 < len(words) <= 4096
words += [0] * (4096 - len(words))
open(sys.argv[2], 'wb').write(b''.join(bytes([w >> 8, w & 255]) for w in words))
PY
	put "$TMP/boot.rom" $PROM_SUM boot.rom
fi

if [ -e "$DIR/$IMG" ]; then echo "$DIR/$IMG is already there, not changed"; else
	echo "Downloading CROOK-5"
	curl $CA -s -S -f -L -m 300 -o "$TMP/crook.zip" "$IMG_URL" || fail "cannot download CROOK-5"
	python3 -c 'import sys, zipfile; open(sys.argv[2], "wb").write(zipfile.ZipFile(sys.argv[1]).read(sys.argv[3]))' "$TMP/crook.zip" "$TMP/$IMG" "$IMG" || fail "cannot unpack CROOK-5"
	put "$TMP/$IMG" $IMG_SUM "$IMG"
fi
