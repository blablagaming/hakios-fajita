#!/bin/bash
# The boot image of a phone that boots HakiOS by itself, with no host (Beta 0.4): U-Boot and the loader, and in the
# loader's payload the kernel, the small root (root.apfs, md1) and rdsrc=darwin -- the system image (md0) is not in it
# (2.5 GB: the boot partition has 64 MB) but read at boot from the partition darwin, where `fastboot oem darwinput`
# wrote it (xnuloader/loader.c, "The system image in darwin"). This script only builds the file; it flashes nothing.
#
#   mk-installimg.sh            → $ROOT/out/hakios-fajita-install.img: runs until iOS shuts down or restarts, which power
#                                 the phone off or reset it into its boot slot again (halt_psci=1, PSCI)
#   SECS=600 mk-installimg.sh   → $ROOT/out/hakios-fajita-oneshot.img: a test from a host (`fastboot boot` it): the run
#                                 ends after SECS as a run from the Mac does, then the loader resets into ABL's fastboot;
#                                 the slot is not marked; EXTRA="halt_psci=1" to try iOS's shut down and restart (PSCI)
#
# The kernel's clock: the host's time when this image is built (epoch=); iOS sets it right from the network.
#
# The boot screen while the loader reads the system image, or checks it with FLASHROOT=1 (xnuloader/bootscreen.c): HakiOS,
# a progress bar and one line; DEBUG=1 mk-installimg.sh adds the loader's log at the bottom (bootscreen=log) and the
# kernel's own text on the screen after it (-v), for development and for a phone that does not start (a photo of it).
set -e
REPO=$(cd -P "$(dirname "$0")/.." && pwd); ROOT=${HAKIOS_ROOT:-$(dirname "$REPO")}; K=$ROOT/hakios-xnu-kernel
# U-Boot: installed, the install environment (prebuilt/u-boot-install.bin, hakios_fajita_install_defconfig: the reboot
# reason cleared before the loader, ABL's fastboot if the loader comes back); a test from a host, the usual one
UB_DEV=${UB:-$REPO/prebuilt/u-boot.bin}; UB_INSTALL=${UB:-$REPO/prebuilt/u-boot-install.bin}
KERNEL=${KERNEL:-$K/hakios-kernel}
RD=${RD:-$K/userland/root.apfs}
. "$REPO/scripts/lib-args.sh"
resolve_args "$K" "$KERNEL" || exit 1
[ -f "$K/xnuloader/loader.efi" ] || { echo "mk-installimg.sh: no loader: build xnuloader first" >&2; exit 1; }
strings -a "$K/xnuloader/loader.efi" | grep -q "rdsrc=darwin" ||
	{ echo "mk-installimg.sh: this loader cannot read the system image from darwin (rdsrc): rebuild xnuloader" >&2; exit 1; }
if [ -n "${SECS:-}" ]; then
	END="loader_return_after=$SECS"; OUTNAME=hakios-fajita-oneshot.img; UB=$UB_DEV; INSTALLED=
else
	# installed: the loader marks the boot slot successful once the system image is read (payload "installed")
	END="halt_psci=1"; OUTNAME=hakios-fajita-install.img; UB=$UB_INSTALL; INSTALLED=--installed
	[ -f "$UB" ] || { echo "mk-installimg.sh: no $UB: build it (u-boot/files/configs/hakios_fajita_install_defconfig)" >&2; exit 1; }
fi
# FLASHROOT=1 (lanes/rootfs-flash-plan.md): the root is darwin's image where it lies on the flash, not read into memory
# at boot (rdsrc=flash; the kernel's root_ufs=ufs_darwin_sys): what a phone with less RAM needs (a 6 GB 6T, issue #4),
# and 2.6 GB more of it for iOS on any. The loader checks darwin's header before it starts the kernel, as with darwin.
RDSRC=darwin
if [ "${FLASHROOT:-0}" = 1 ]; then
	strings -a "$K/xnuloader/loader.efi" | grep -q "rdsrc=flash" ||
		{ echo "mk-installimg.sh: FLASHROOT=1, but this loader cannot start off the flash (rdsrc=flash): rebuild xnuloader" >&2; exit 1; }
	strings -a "$KERNEL" | grep -q "root_ufs" ||
		{ echo "mk-installimg.sh: FLASHROOT=1, but this kernel cannot take its root from the flash (root_ufs): rebuild it" >&2; exit 1; }
	RDSRC=flash
	EXTRA="${EXTRA:+$EXTRA }root_ufs=ufs_darwin_sys"
fi
CMDLINE="$END epoch=$(date +%s) sb_delay=8${DEBUG:+ bootscreen=log -v} ${PRE:-} $ARGS $SOCARGS${EXTRA:+ $EXTRA}"
echo "mk-installimg.sh: cmdline=$CMDLINE"
mkdir -p "$K/build" "$ROOT/out"
cd "$K"
python3 xnuloader/mkpayload.py -o build/install-payload.bin loader.efi=xnuloader/loader.efi kernel="$KERNEL" ramdisk="$RD" \
	--cmdline "$CMDLINE" --rdsrc "$RDSRC" $INSTALLED >/dev/null
python3 tools/mkubootimg.py -d fajita -u "$UB" -p build/install-payload.bin -c build/install.hkub >/dev/null
"$REPO/scripts/pack-fajita.sh" "$UB" build/install.hkub >/dev/null
mv "$ROOT/out/hakios-u-boot-fajita.img" "$ROOT/out/$OUTNAME"
size=$(stat -f %z "$ROOT/out/$OUTNAME")
[ "$size" -le $((64 * 1048576)) ] || { echo "mk-installimg.sh: $OUTNAME is $size bytes: more than the 64 MB boot partition" >&2; exit 1; }
ls -la "$ROOT/out/$OUTNAME"
