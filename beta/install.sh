#!/bin/bash
# HakiOS on the OnePlus 6T, Beta 0.8.9: installed, so that the phone starts iOS by itself -- no Mac, no cable.
#
#   ./install.sh                 install; run again to update an install (steps 3 and 4 only: nothing is erased)
#   GIB=32 ./install.sh          the size of the partition darwin when it is made (20 to 64; 32 by default): the data
#                                volume for /private/var is what is past its first 12 GiB (8 to 52 GiB)
#   TARGET=a|b ./install.sh      the slot to install into (by default the one HakiOS is in already, else the one
#                                Android is not using)
#   ISLAND=1 ./install.sh        the Dynamic Island: SpringBoard takes the phone for one with an island (an iPhone 14
#                                Pro's top), the notch-like pill at the top of the screen; ISLAND=0 (or none) the
#                                iPhone X's notch as before. Run again with the other to change it (steps 3 and 4)
#   FLASHROOT=0 ./install.sh     Beta 0.8.1's way, where the phone's memory has room (not a 6 GB one): the system image
#                                read into memory at boot, instead of iOS started from storage (FLASHROOT=1, the default)
#
# What it does, saying each step before it; the ones that change the phone are marked *:
#   1.  the phone's partition table and boot, dtbo and vbmeta of both slots, read twice, are kept the first time in
#       ~/HakiOS-6T-backup/<serial>/ (never overwritten: uninstall.sh puts the phone back from it); which 6T it is
#       (its RAM and storage) is said
#   2*  if the phone has no partition darwin: one is made of the last GIB GiB of userdata. ANDROID'S DATA IS ERASED
#       (fastboot -w; Android starts as new). You type ERASE first; the loader writes the table only if it changes
#       nothing but userdata's end and darwin (xnuloader/gpt.c), and reads it back.
#   3*  the iOS system image (2.6 GB, built by ./setup.sh) is written into darwin in pieces of 512 MB, each read back
#       (about 3 minutes): every configuration of the 6T goes the same way
#   4*  HakiOS's boot image goes into the boot partition of its slot, that slot's dtbo and vbmeta become those of the
#       slot Android uses, and the slot is made active. Android stays whole in its own slot: ./switch.sh android
#
# Afterwards the phone starts iOS from its power button, from the system image in darwin as it lies (nothing read into
# memory first). /private/var (settings, Wi-Fi networks, what apps keep) is kept in darwin across restarts. Back to Android: ./switch.sh android; HakiOS off the phone: ./uninstall.sh.
#
# For re-testing a phone that had darwin: EXPECT_DARWIN=FIRST..LAST stops unless darwin is, or would be made,
# exactly those blocks; ERASE_ANDROID_DATA=yes answers step 2's question; NO_REBOOT=1 leaves the phone in fastboot.
set -e
ME=install
. "$(cd "$(dirname "$0")" && pwd)/lib-install.sh"
GIB=${GIB:-32}

# --- 0. what this needs ---------------------------------------------------------------------------------------------
[ -f "$K/userland/system.apfs" ] && [ -f "$K/userland/root.apfs" ] && [ -f "$USBIMG" ] && [ -f "$K/xnuloader/loader.efi" ] ||
	die "run ./setup.sh first"
LC_ALL=C grep -a -q "oem gptwrite" "$K/xnuloader/loader.efi" || die "this loader is older than Beta 0.4: run ./setup.sh again"
command -v fastboot >/dev/null || die "no fastboot (brew install android-platform-tools)"
[ "$GIB" -ge 20 ] && [ "$GIB" -le 64 ] 2>/dev/null || die "GIB is to be 20 to 64 (the data volume is what is past 12 GiB)"
[ "$(fastboot devices | wc -l)" -le 1 ] || die "more than one phone in fastboot: leave one"
if [ ! -d "$K/.git" ]; then export HAKIOS_VERSION_SUFFIX=${HAKIOS_VERSION_SUFFIX:--v0.8.9-beta}; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

to_abl
SERIAL=$(fastboot devices | awk '$2=="fastboot" && $1!="xnuloader" {print $1; exit}')
[ -n "$SERIAL" ] || die "no serial number from ABL"
BK=$BACKUPS/$SERIAL
mkdir -p "$BK/logs"
LOG=$BK/logs/install-$(date +%Y%m%d-%H%M%S).txt
say "the phone: $SERIAL; this run's log: $LOG"
[ "$(getvar unlocked)" = yes ] || die "the boot loader is locked (fastboot flashing unlock first, which erases the phone)"
CUR=$(getvar current-slot)
case "$CUR" in a|b) ;; *) die "ABL gives no current slot ($CUR)" ;; esac

# --- 1. what the phone has, read twice; the backup, the first time --------------------------------------------------
to_loader
say "1. reading the partition table and boot, dtbo and vbmeta of both slots"
read_gpt "$T"
phone_config
for p in boot_a boot_b dtbo_a dtbo_b vbmeta_a vbmeta_b; do read_part "$T" $p; done
HAKIOS_IN=
for s in a b; do carries_hakios "$T/boot_$s.img" && HAKIOS_IN="$HAKIOS_IN$s"; done
if [ -n "${TARGET:-}" ]; then
	case "$TARGET" in a|b) ;; *) die "TARGET is a or b" ;; esac
elif [ -n "$(recorded_slot "$BK")" ]; then
	# installed before from this Mac: the slot it last went into, whatever its boot partition holds now
	TARGET=$(recorded_slot "$BK")
elif [ ${#HAKIOS_IN} -eq 1 ]; then TARGET=$HAKIOS_IN
elif [ "$HAKIOS_IN" = ab ]; then TARGET=$CUR
else TARGET=$(other_slot "$CUR"); fi
ANDROID=$(other_slot "$TARGET")
# never the slot the phone is using unless HakiOS is in it: after an Android update the slot recorded may hold Android
if [ "$TARGET" = "$CUR" ] && ! carries_hakios "$T/boot_$TARGET.img"; then
	die "slot $TARGET is the one in use and holds no HakiOS (Android, after an update?): nothing was changed.
TARGET=$ANDROID ./install.sh installs into the other slot (and is remembered: updates, switch.sh and uninstall.sh follow)"
fi
say "   HakiOS goes into slot $TARGET; slot $ANDROID is left as it is (current slot: $CUR; HakiOS in: ${HAKIOS_IN:-none})"
if [ ! -f "$BK/info.txt" ]; then
	cp "$T/head.bin" "$BK/gpt-head.bin"; cp "$T/tail.bin" "$BK/gpt-tail.bin"
	for p in boot_a boot_b dtbo_a dtbo_b vbmeta_a vbmeta_b; do cp "$T/$p.img" "$BK/$p.img"; done
	{
		echo "saved $(date '+%Y-%m-%d %H:%M:%S') by install.sh, before HakiOS was installed on this phone"
		echo "serial=$SERIAL unit=$UNIT blocks=$BLOCKS current_slot=$CUR target=$TARGET android=$ANDROID"
		for s in a b; do carries_hakios "$BK/boot_$s.img" && echo "boot_$s=hakios (NOT the phone's own: uninstall.sh needs STOCK_BOOT)"; done
		true
	} > "$BK/info.txt"
	(cd "$BK" && shasum -a 256 gpt-head.bin gpt-tail.bin boot_?.img dtbo_?.img vbmeta_?.img > SHA256SUMS)
	say "   kept in $BK (keep this folder: uninstall.sh puts the phone back from it)"
else
	(cd "$BK" && shasum -a 256 -c SHA256SUMS >/dev/null) || die "the backup in $BK does not check (SHA256SUMS)"
	say "   the backup from the first install is in $BK, and checks"
fi
table_of "$T"
[ "$COPIES" = same ] || mend_gpt "$T"
[ -z "${EXPECT_DARWIN:-}" ] || [ "$DW" = none ] || [ "$DW" = "$EXPECT_DARWIN" ] ||
	die "darwin is $DW, not $EXPECT_DARWIN: stopped"

# userdata made again for its new size (fastboot -w), once ABL has read the new table: the step after the table is
# written, and again if a run stopped between the two ($BK/wipe-pending says so)
wipe_userdata() {
	local want=$1 have ptype
	to_abl
	have=$(getvar partition-size:userdata)
	[ -n "$have" ] && [ $((have)) -eq "$want" ] ||
		die "ABL gives userdata $have bytes, not $want: it has not taken the new table; nothing erased"
	ptype=$(getvar partition-type:userdata)
	case "$ptype" in f2fs|ext4) ;; *) die "ABL gives userdata the type '$ptype': fastboot -w could not format it" ;; esac
	say "   ABL sees userdata of $((want / 1073741824)) GiB ($ptype): erasing and formatting it (fastboot -w)"
	fb -w >/dev/null || { echo "$FB_OUT" >&2; die "fastboot -w failed: Android cannot use userdata until it is made again: run ./install.sh again"; }
	printf '%s\n' "$FB_OUT" | grep -q "Writing 'userdata'" ||
		{ echo "$FB_OUT" >&2; die "fastboot -w did not format userdata: run ./install.sh again"; }
	rm -f "$BK/wipe-pending"
	say "   userdata made again"
	to_loader
	fbq oem darwininfo >/dev/null || die "the loader does not see darwin after the restart ($FB_OUT)"
}

# --- 2. the partition darwin ----------------------------------------------------------------------------------------
if [ "$DW" = none ]; then
	python3 "$GPTPLAN" carve "$T/head.bin" "$T/tail.bin" "$GIB" "$T/carve.stg" | tee -a "$LOG" > "$T/plan.txt" ||
		die "no partition table can be made for darwin: $(grep REFUSE "$T/plan.txt")"
	grep -q '^TABLE ' "$T/plan.txt" || die "no partition table can be made for darwin: $(grep REFUSE "$T/plan.txt")"
	NEW_DW=$(sed -n 's/^TABLE .* darwin=\([^ ]*\).*/\1/p' "$T/plan.txt")
	NEW_UD_LAST=$(sed -n 's/^TABLE userdata=[0-9]*\.\.\([0-9]*\).*/\1/p' "$T/plan.txt")
	[ -z "${EXPECT_DARWIN:-}" ] || [ "$NEW_DW" = "$EXPECT_DARWIN" ] || die "darwin would be $NEW_DW, not $EXPECT_DARWIN: stopped"
	echo
	sed -n '1,3p' "$T/plan.txt" | sed 's/^/    /'
	cat <<EOF

    2. The partition darwin is made of the last $GIB GiB of userdata.
       EVERYTHING ANDROID KEEPS ON THIS PHONE IS ERASED: apps, photos, accounts, files. Android starts as new.
       (Its table as it is now is saved in $BK; ./uninstall.sh puts it back.)

EOF
	if [ "${ERASE_ANDROID_DATA:-}" = yes ]; then answer=ERASE; else read -r -p "    Type ERASE to go on: " answer; fi
	[ "$answer" = ERASE ] || die "nothing was changed"
	say "2. writing the new partition table"
	# from here until fastboot -w is done, userdata's filesystem is larger than its partition: a run that stops in
	# between leaves this, and the next one makes userdata again
	echo $(( (NEW_UD_LAST - UD_FIRST + 1) * 4096 )) > "$BK/wipe-pending"
	fbq oem ramdisk >/dev/null || die "the loader would not take the table ($FB_OUT)"
	fb stage "$T/carve.stg" >/dev/null || die "sending the table failed"
	fbq oem gptcheck >/dev/null || die "the loader refuses the table: $FB_OUT"
	rc=0; fb oem gptwrite >/dev/null || rc=$?; GW_OUT=$FB_OUT
	loader_log "$T/gptwrite.log" || true
	cat "$T/gptwrite.log" >> "$LOG" 2>/dev/null || true
	[ $rc -eq 0 ] && printf '%s\n' "$GW_OUT" | grep -q "written" || {
		echo "$GW_OUT" >&2
		die "the table was not written whole. Do not start Android: run ./install.sh again (it mends the two copies and goes
on), or ./uninstall.sh. The table from before is in $BK (gpt-head.bin, gpt-tail.bin)"; }
	read_twice "$T/head.new" oem readunit "$UNIT" 0 8
	cmp -s <(dd if="$T/head.new" bs=4096 skip=1 count=1 2>/dev/null) <(dd if="$T/carve.stg" bs=4096 count=1 2>/dev/null) ||
		die "the primary header read back is not the one sent"
	say "   written and read back: userdata ends at $NEW_UD_LAST, darwin $NEW_DW"
	# ABL reads the table when it starts: only then does it know userdata's new size
	wipe_userdata "$(cat "$BK/wipe-pending")"
	DW=$NEW_DW
	FRESH_DARWIN=1          # a new darwin: whatever an earlier one left in its blocks is not this phone's data volume
elif [ -f "$BK/wipe-pending" ]; then
	say "2. the last run stopped after the new partition table, before userdata was made again: doing that now"
	if [ "${ERASE_ANDROID_DATA:-}" = yes ]; then answer=ERASE; else read -r -p "    Android's data is erased (it is not usable as it is). Type ERASE to go on: " answer; fi
	[ "$answer" = ERASE ] || die "nothing was changed (Android cannot use its data until ./install.sh makes userdata again)"
	wipe_userdata "$(cat "$BK/wipe-pending")"
	FRESH_DARWIN=1          # the rest of a carve a run did not finish: its data volume is still to be made
else
	first=${DW%..*}; last=${DW#*..}
	[ $(( (last - first + 1) * 4096 )) -ge $((12 * 1073741824)) ] || die "the phone's darwin ($DW) is smaller than 12 GiB"
	say "2. darwin is there already ($DW): nothing erased"
fi

# --- 2b. the data volume (Beta 0.5): /private/var, HFS Plus in darwin from 12 GiB --------------------------------------
# Made once, empty (tools/mkdatavol.py, 50 KB: everything outside it DONT_CARE), flashed by ABL; the first start moves
# /private/var's store into it. The system image's header and both var_store slots' headers must read the same after.
DW_FIRST=${DW%..*}; DW_LAST=${DW#*..}; DW_BLOCKS=$((DW_LAST - DW_FIRST + 1))
to_loader
if [ $(( DW_BLOCKS - DATA_FIRST )) -lt 1048576 ]; then
	# a darwin carved by Beta 0.4 with GIB under 16: no room past the system image and the store for a volume of 4 GiB
	# (asked before anything is read there: its 12 GiB may lie past darwin's end)
	say "2b. darwin ($(( DW_BLOCKS * 4096 / 1073741824 )) GiB) is too small for a data volume: /private/var stays kept as Beta 0.4 keeps it (./uninstall.sh, then ./install.sh with GIB=32, makes room)"
elif read_twice "$T/vol.bin" oem readunit "$UNIT" $((DW_FIRST + DATA_FIRST)) 1 &&
   [ -z "${FRESH_DARWIN:-}" ] && { [ "$(dd if="$T/vol.bin" bs=1 skip=1024 count=2 2>/dev/null)" = HX ] ||
   [ "$(dd if="$T/vol.bin" bs=1 skip=1024 count=2 2>/dev/null)" = H+ ]; }; then
	say "2b. the data volume is there already: left as it is"
else
	say "2b. making the data volume for /private/var ($(( (DW_BLOCKS - DATA_FIRST) * 4096 / 1073741824 )) GiB of darwin, empty)"
	python3 "$K/tools/mkdatavol.py" "$T/data.simg" --first $DATA_FIRST --darwin $DW_BLOCKS >> "$LOG" 2>&1 ||
		die "the data volume's image was not made (see the log)"
	for b in 0 $VAR_SLOTS_AT $((VAR_SLOTS_AT + VAR_SLOT_BLOCKS)); do
		read_twice "$T/before-$b.bin" oem readunit "$UNIT" $((DW_FIRST + b)) 1
	done
	to_abl
	have=$(getvar partition-size:darwin)
	[ -n "$have" ] && [ $((have)) -eq $((DW_BLOCKS * 4096)) ] || die "ABL gives darwin $have bytes, not $((DW_BLOCKS * 4096)): nothing flashed"
	fb flash darwin "$T/data.simg" >/dev/null || { echo "$FB_OUT" >&2; die "flashing the data volume failed"; }
	to_loader
	for b in 0 $VAR_SLOTS_AT $((VAR_SLOTS_AT + VAR_SLOT_BLOCKS)); do
		read_twice "$T/after-$b.bin" oem readunit "$UNIT" $((DW_FIRST + b)) 1
		cmp -s "$T/before-$b.bin" "$T/after-$b.bin" || die "darwin's block $b changed when the data volume was flashed"
	done
	read_twice "$T/vol.bin" oem readunit "$UNIT" $((DW_FIRST + DATA_FIRST)) 1
	[ "$(dd if="$T/vol.bin" bs=1 skip=1024 count=2 2>/dev/null)" = HX ] || die "no HFS Plus volume where it was flashed"
	say "   made; the system image and /private/var's store left as they were"
fi

# --- 3. the system image ----------------------------------------------------------------------------------------------
to_loader
# (2.6 GB over USB is not checked on its way and now and then arrives damaged: the loader's FNV-1a of what it got is
# compared with the file's before anything is written, and a damaged one is sent again, up to three times)
want=$("$D/scripts/image-fnv.sh" "$K/userland/system.apfs" 2>/dev/null || true)
img_bytes=$(wc -c < "$K/userland/system.apfs" | tr -d ' ')
# Since Beta 0.8.5 every 6T starts iOS from its storage (FLASHROOT=1: the system image is used where it lies in darwin,
# not read into memory at boot), and the image goes into darwin in pieces: one way for every configuration, the one a
# 6 GB phone needs (issue #4: its memory cannot hold the 2.6 GB whole), and 2.6 GB more of memory for iOS on the others.
# FLASHROOT=0 keeps Beta 0.8.1's way where the memory has room (the image written whole, read into memory at boot).
# (the room the loader has in RAM, "room N": checked for FLASHROOT=0 and said in the log)
fbq oem ramdisk >/dev/null || { why=$(remote_said); [ -z "$why" ] || loader_report
	die "the loader would not take the system image (${why:-$FB_OUT})"; }
room=$(printf '%s\n' "$FB_OUT" | sed -n 's/^(bootloader) room \([0-9]*\).*/\1/p')
FLASHROOT=${FLASHROOT:-1}
PIECES=1
if [ "$FLASHROOT" = 0 ] && [ "${SYSIMG_PIECES:-}" != 1 ]; then
	if [ -n "$room" ] && [ "$img_bytes" -gt "$room" ]; then
		loader_report
		die "FLASHROOT=0, but the system image is $((img_bytes >> 20)) MB and this phone has room for $((room >> 20)) MB of it in memory: install without FLASHROOT=0"
	fi
	PIECES=
fi
if [ -n "$PIECES" ] && ! LC_ALL=C grep -a -q "oem darwinpiece" "$K/xnuloader/loader.efi"; then
	die "this kit's loader cannot write the system image in pieces nor start iOS from storage: run ./setup.sh with this kit again"
fi

if [ -z "$PIECES" ]; then
	say "3. sending the system image (2.6 GB, about a minute) and writing it into darwin (about two)"
	for try in 1 2 3; do
		fbq oem ramdisk >/dev/null || { why=$(remote_said); [ -z "$why" ] || loader_report
			die "the loader would not take the system image (${why:-$FB_OUT})"; }
		fb stage "$K/userland/system.apfs" >/dev/null || { why=$(remote_said); [ -z "$why" ] || loader_report
			die "sending the system image failed${why:+ ($why)}"; }
		have=
		if fb oem ramdisk fnv >/dev/null; then
			have=$(printf '%s\n' "$FB_OUT" | sed -n 's/^(bootloader) fnv \([0-9a-f]*\).*/\1/p')
		fi
		[ -n "$want" ] && [ -n "$have" ] && [ "$have" != "$want" ] || break
		say "   it arrived damaged (FNV $have, not $want): sent again"
		[ "$try" -lt 3 ] || die "the system image arrived damaged three times: try another USB cable or port, then ./install.sh again"
	done
	[ -n "$have" ] && [ "$have" = "$want" ] && say "   it arrived whole (FNV $have)"
	rc=0; fb oem darwinput "$(date +%s)" >/dev/null || rc=$?
else
	# pieces of PIECE_MB (512 by default; less if the room is less), each cut out of the file in turn into one temporary
	# file, sent, checked, written and read back by the loader; its header last (oem darwinfinish)
	mb=${SYSIMG_PIECE_MB:-512}
	if [ -n "$room" ] && [ $(( (room >> 20) - 16 )) -lt "$mb" ]; then mb=$(( (room >> 20) - 16 )); fi
	[ "$mb" -ge 64 ] || { loader_report; die "this phone has room for only $((room >> 20)) MB in RAM: too little even for pieces"; }
	n=$(( (img_bytes + (mb << 20) - 1) / (mb << 20) ))
	say "3. the system image ($((img_bytes >> 20)) MB) into darwin in $n pieces of $mb MB, each read back (about three minutes)"
	fb oem darwinstart >/dev/null || { why=$(remote_said); die "the loader would not start writing pieces${why:+ ($why)}"; }
	piece=$T/piece.bin
	for i in $(seq 0 $((n - 1))); do
		rm -f "$piece" "$piece.fnv"
		dd if="$K/userland/system.apfs" of="$piece" bs=1048576 skip=$((i * mb)) count="$mb" 2>/dev/null ||
			die "cutting piece $((i + 1)) out of the system image failed"
		want_p=$("$D/scripts/image-fnv.sh" "$piece" 2>/dev/null || true)
		for try in 1 2 3; do
			fbq oem ramdisk >/dev/null || { why=$(remote_said); [ -z "$why" ] || loader_report
				die "the loader would not take piece $((i + 1)) (${why:-$FB_OUT})"; }
			fb stage "$piece" >/dev/null || { why=$(remote_said); [ -z "$why" ] || loader_report
				die "sending piece $((i + 1)) failed${why:+ ($why)}"; }
			have=
			if fb oem ramdisk fnv >/dev/null; then
				have=$(printf '%s\n' "$FB_OUT" | sed -n 's/^(bootloader) fnv \([0-9a-f]*\).*/\1/p')
			fi
			[ -n "$want_p" ] && [ -n "$have" ] && [ "$have" != "$want_p" ] || break
			say "   piece $((i + 1)) arrived damaged: sent again"
			[ "$try" -lt 3 ] || die "piece $((i + 1)) arrived damaged three times: try another USB cable or port, then ./install.sh again"
		done
		fb oem darwinpiece >/dev/null || { why=$(remote_said); loader_report
			die "piece $((i + 1)) was not written into darwin${why:+ ($why)}: run ./install.sh again"; }
		say "   piece $((i + 1)) of $n written and read back"
	done
	rm -f "$piece" "$piece.fnv"
	rc=0; fb oem darwinfinish "$(date +%s)" >/dev/null || rc=$?
	have=$(printf '%s\n' "$FB_OUT" | sed -n 's/^(bootloader) fnv \([0-9a-f]*\).*/\1/p')
	[ $rc -ne 0 ] || [ -z "$want" ] || [ "$have" = "$want" ] ||
		die "the image in darwin is not the file (FNV $have, not $want): run ./install.sh again"
fi
loader_log "$T/darwinput.log" || true
cat "$T/darwinput.log" >> "$LOG" 2>/dev/null || true
[ $rc -eq 0 ] && LC_ALL=C grep -a -q "written and read back" "$T/darwinput.log" ||
	die "the system image was not written whole into darwin: run ./install.sh again"
say "   written and read back"

# --- 4. the boot image, and the slot ----------------------------------------------------------------------------------
say "4. the boot image"
[ "${ISLAND:-0}" = 1 ] && say "   with the Dynamic Island (ISLAND=1)"
[ "${FLASHROOT:-0}" = 1 ] && say "   booting off the flash (FLASHROOT=1): the system image is not read into memory at boot"
HAKIOS_ROOT=$WORK FLASHROOT=${FLASHROOT:-0} EXTRA="${EXTRA:+$EXTRA }$([ "${ISLAND:-0}" = 1 ] && echo island=1)" "$D/scripts/mk-installimg.sh" >> "$LOG" 2>&1 ||
	die "the boot image was not made (see the log)"
IMG=$WORK/out/hakios-fajita-install.img
to_abl
# (only a real dtbo or vbmeta is copied: a phone had a dtbo of zeros in Android's slot, which went into HakiOS's and kept
# Android's kernels -- TWRP's too -- from starting there: their first stage takes the partitions from the dtbo's overlays)
part_magic() { head -c 4 "$1" | od -An -tx1 | tr -d ' \n'; }
part_ok() { case "$1" in dtbo) [ "$(part_magic "$2")" = d7b7ab1e ] ;; vbmeta) [ "$(part_magic "$2")" = 41564230 ] ;; esac; }
for p in dtbo vbmeta; do
	if ! cmp -s "$T/${p}_$TARGET.img" "$T/${p}_$ANDROID.img"; then
		if part_ok $p "$T/${p}_$ANDROID.img"; then
			say "   ${p}_$TARGET differs from slot $ANDROID's: flashing slot $ANDROID's"
			fb flash "${p}_$TARGET" "$T/${p}_$ANDROID.img" >/dev/null || die "flashing ${p}_$TARGET failed"
		else
			say "   ${p}_$ANDROID is no $p image (it begins $(part_magic "$T/${p}_$ANDROID.img")): ${p}_$TARGET is kept as it is"
		fi
	fi
	part_ok $p "$T/${p}_$TARGET.img" || part_ok $p "$T/${p}_$ANDROID.img" ||
		say "   NOTE: neither slot has a $p image (HakiOS does not need it, but Android and TWRP do not start without one)"
done
fb flash "boot_$TARGET" "$IMG" >/dev/null || die "flashing boot_$TARGET failed"
# read back through the loader, before the slot is made active
to_loader
read_part "$T" "boot_$TARGET"
same_prefix "$IMG" "$T/boot_$TARGET.img" || die "boot_$TARGET read back is not the image flashed"
to_abl
fb set_active "$TARGET" >/dev/null || die "fastboot set_active $TARGET failed"
[ "$(getvar current-slot)" = "$TARGET" ] || die "ABL did not make slot $TARGET active"
echo "$TARGET" > "$BK/slot"
say "   boot_$TARGET flashed and read back; slot $TARGET active"
if [ -n "${NO_REBOOT:-}" ]; then say "done; the phone stays in fastboot (NO_REBOOT): fastboot reboot starts HakiOS"; exit 0; fi
fbq reboot >/dev/null || true
cat <<EOF

$ME: done. The phone starts HakiOS now (the screen stays dark for about 20 seconds, then iOS; the first start takes a
few minutes). From now on it starts iOS by itself from the power button.
  ./switch.sh android    back to Android (slot $ANDROID); ./switch.sh hakios to come back
  ./uninstall.sh         HakiOS off the phone, the phone as it was ($BK)
  the log of this run:   $LOG
EOF
