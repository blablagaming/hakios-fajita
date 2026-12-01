#!/bin/bash
# HakiOS on the OnePlus 6T, Beta 0.8.8: a TWRP package of your install, to update an installed phone from TWRP.
#
#   ./twrp.sh              → work/out/hakios-6t-v0.8.8-beta-twrp.zip (about 1.5 GB)
#   ISLAND=1 ./twrp.sh     with the Dynamic Island, as ISLAND=1 ./install.sh
#
# Run ./setup.sh first. Then: the zip onto a USB stick (FAT32 or exFAT), TWRP started (fastboot boot twrp.img, or the
# one in Android's slot), the stick plugged in (OTG), Install > Select Storage > USB-OTG > the zip.
#
# It updates a phone HakiOS is installed on (it has the partition darwin), as ./install.sh run again does: the system
# image into darwin (the data volume, /private/var, is kept) and the boot image into HakiOS's slot, each read back
# (twrp/update-binary says how). The first install is ./install.sh: it makes darwin out of userdata.
#
# The zip holds YOUR system image, made from your IPSW: it is for your phone; do not share it.
set -e
ME=twrp
KIT=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$KIT/work}
K=$WORK/hakios-xnu-kernel
D=$WORK/hakios-fajita
VERSION=v0.8.8-beta
OUT=$WORK/out/hakios-6t-$VERSION-twrp.zip

say() { echo "$ME: $*"; }
die() { echo "$ME: $*" >&2; exit 1; }

SYS=$K/userland/system.apfs
[ -f "$SYS" ] && [ -f "$K/userland/root.apfs" ] && [ -f "$K/xnuloader/loader.efi" ] || die "run ./setup.sh first"
[ -f "$KIT/twrp/update-binary" ] || die "no twrp/update-binary in the kit"
for t in zip unzip cc python3; do command -v $t >/dev/null || die "missing: $t"; done
export PATH="$D/hostbin:$PATH"          # sha256sum, as the scripts call it
if [ ! -d "$K/.git" ]; then export HAKIOS_VERSION_SUFFIX=${HAKIOS_VERSION_SUFFIX:--$VERSION}; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

# 1. the boot image, as ./install.sh makes it (its step 4): iOS from darwin where it lies (FLASHROOT=1)
say "1/3 the boot image"
HAKIOS_ROOT=$WORK FLASHROOT=1 EXTRA="${EXTRA:+$EXTRA }$([ "${ISLAND:-0}" = 1 ] && echo island=1)" \
	"$D/scripts/mk-installimg.sh" > "$T/mk-installimg.log" 2>&1 || { cat "$T/mk-installimg.log" >&2; die "the boot image was not made"; }
IMG=$WORK/out/hakios-fajita-install.img
LC_ALL=C grep -a -q 'rdsrc=' "$IMG" || die "the boot image carries no loader payload"

# 2. darwin's header for this image, as the loader writes it (xnuloader/loader.c: struct sysimg_header)
say "2/3 the system image's header"
cat > "$T/fnv.c" <<'EOF'
#include <stdio.h>
#include <stdint.h>
int main(int argc, char **argv)
{
	static unsigned char b[1 << 20];
	FILE *f = argc > 1 ? fopen(argv[1], "rb") : NULL;
	uint64_t h = 0xcbf29ce484222325ULL;
	size_t n;
	if (f == NULL) return 1;
	while ((n = fread(b, 1, sizeof b, f)) > 0)
		for (size_t i = 0; i < n; i++) h = (h ^ b[i]) * 0x100000001b3ULL;
	printf("%016llx\n", (unsigned long long)h);
	return 0;
}
EOF
cc -O2 -o "$T/fnv" "$T/fnv.c"
FNV=$("$T/fnv" "$SYS")
python3 - "$SYS" "$FNV" "$IMG" "$T" "$VERSION" "${ISLAND:-0}" <<'EOF'
import hashlib, os, struct, sys, time, zlib
sys_path, fnv, boot, out, version, island = sys.argv[1:]
MAGIC, OFFSET = 0x474d49535953484b, 1 << 20          # "HKSYSIMG", SYSIMG_OFFSET
SYS_AREA = 2042368 * 4096                            # BLOCK_WRITE_FIRST blocks of 4096
MIN_DARWIN = 5242875 * 4096                          # BLOCK_DARWIN_MIN
MB = 1 << 20
n = os.path.getsize(sys_path)
padded = (n + 4095) & ~4095
if OFFSET + padded > SYS_AREA:
    sys.exit("twrp.sh: the system image is larger than darwin's system area")

def header(crc):
    return struct.pack("<QIIQQQQQ64s", MAGIC, 1, crc, OFFSET, n, int(fnv, 16), int(time.time()), 0,
                       ("twrp " + version).encode())
h = header(0)
h = header(zlib.crc32(h) & 0xffffffff)              # CRC-32 (IEEE, reflected) of the header with crc 0
assert len(h) == 120
block = h + bytes(4096 - len(h))
open(os.path.join(out, "header.bin"), "wb").write(block)

def sha(path):
    d = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(MB), b""):
            d.update(chunk)
    return d.hexdigest()
b = os.path.getsize(boot)
info = {
    "VERSION": version, "ISLAND": island,
    "IMG_BYTES": n, "IMG_MB": (n + MB - 1) // MB, "IMG_SHA256": sha(sys_path), "IMG_FNV": fnv,
    "IMG_END": OFFSET + n, "IMG_PAD": padded - n,
    "SYS_AREA_MB": SYS_AREA // MB, "MIN_DARWIN_MB": MIN_DARWIN // MB,
    "BOOT_BYTES": b, "BOOT_MB": (b + MB - 1) // MB, "BOOT_SHA256": sha(boot),
    "HDR_SHA256": hashlib.sha256(block).hexdigest(),
}
with open(os.path.join(out, "info.txt"), "w") as f:
    for k, v in info.items():
        f.write(f"{k}={v}\n")
EOF

# 3. the zip: TWRP runs META-INF/com/google/android/update-binary from it
say "3/3 the zip (about a minute)"
Z=$T/z
mkdir -p "$Z/META-INF/com/google/android" "$Z/hakios"
cp "$KIT/twrp/update-binary" "$Z/META-INF/com/google/android/update-binary"
echo "#HAKIOS: TWRP runs update-binary" > "$Z/META-INF/com/google/android/updater-script"
cp "$T/header.bin" "$T/info.txt" "$Z/hakios/"
cp "$IMG" "$Z/hakios/boot.img"
ln -s "$SYS" "$Z/hakios/system.apfs"             # zip stores what the link points at
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT" "$OUT.part"
(cd "$Z" && zip -q -X -r "$OUT.part" META-INF hakios) || die "the zip was not made"
unzip -tq "$OUT.part" >/dev/null || die "the zip does not test whole"
mv "$OUT.part" "$OUT"
say "done: $OUT ($(( $(wc -c < "$OUT") / 1048576 )) MB)"
cat <<EOF

  1. Copy it to a USB stick (FAT32 or exFAT).
  2. Start TWRP: the phone in fastboot (Power + Volume Up), then  fastboot boot twrp-<version>-fajita.img
  3. Plug the stick in (USB-C, OTG): Install > Select Storage > USB-OTG > $(basename "$OUT") > swipe.
  4. Reboot > System.
  It updates a phone HakiOS is installed on; the first install is ./install.sh. Keep the zip to yourself: it holds
  your system image, made from your IPSW.
EOF
