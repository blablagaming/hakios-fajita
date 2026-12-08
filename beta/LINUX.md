# HakiOS / OPiOS 0.9 on Linux: a CachyOS / Arch install guide

The kit is documented for macOS and Homebrew. It runs on Arch-based distros with little more than
the packages `setup.sh` itself names — this is the path we actually took, written down.

Companion to [issue #7](https://github.com/kiwiiiii-eth/hakios-fajita/issues/7): a **fresh install
cannot boot until `aks_restore` is signed**, see *§5 Known traps → Trap 1*. Upgrades over an existing
install are unaffected.

Verified on: OnePlus 6T (A6013, T-Mobile, converted to international), OOS 9.0.12, bootloader
unlocked, 8 GB / 128 GB · CachyOS · kit `hakios-6t-v0.9-beta` · iOS 16.5 (20F66) IPSW for
iPhone10,3 / iPhone10,6.

---

## 1. What the kit needs from the host

`setup.sh` checks its tools itself and tells you the Arch invocation:

```sh
sudo pacman -S python 7zip zstd coreutils android-tools android-udev e2fsprogs
paru -S ldid lzfse
```

- **`ldid` matters.** It signs the port's own programs, and one of them (`aks_restore`) cannot work
  unsigned. The kit also bundles a working copy at `linuxbin/ldid` (Procursus v2.1.5-procursus8) —
  a genuine build, and the one we ended up signing with.
- **`linuxbin/`** holds Linux-shaped replacements for the macOS tools the scripts call: `ldid`,
  `shasum`, `stat`, `df`, `7zz`, `compression_tool`. Nothing to install for those.
- `android-tools` + `android-udev` give you `fastboot`/`adb` with the right permissions. Both ABL and
  the HakiOS loader appear as ordinary fastboot devices; `fastboot getvar version` answers `0.5` for
  the loader, the ABL's own version otherwise. That is how you tell which one you're talking to.
- The run log contains NUL bytes, so `grep` needs `-a`:

```sh
grep -a 'keybagd\|SpringBoard' work/out/logs/run-*.txt
```

---

## 2. Build once

```sh
tar xzf hakios-6t-v0.9-beta.tar.gz && cd hakios-6t-v0.9-beta
LDID="$PWD/linuxbin/ldid" ./setup.sh ~/Downloads/iPhone10,3,iPhone10,6_16.5_20F66_Restore.ipsw
```

`LDID=` is honoured by `build.sh` (`${LDID:-ldid}`) and is worth passing explicitly: if signing fails
there, the build continues without telling you, which is Trap 1 below.

Sanity check when it finishes:

```sh
./linuxbin/ldid -e prebuilt/userland/aks_restore     # must print a plist, not an error
```

---

## 3. Try it without flashing anything

```sh
./run.sh
```

The system image (2587 MB) goes over USB into the phone's RAM; nothing is written to the phone's
storage, and `/private/var` is a memory filesystem, so **no Wi-Fi networks are remembered** between
runs and there is no ssh unless you join one from Settings on each boot.

Observed timings on our phone: image upload 74 s, then the kernel starts, then roughly four minutes
to the lock screen. The loader's budget is 3600 s (`loader_return_after`), and a run can be ended
early with `Ctrl-C`.

This loop is the whole reason Linux porting is tractable here — every experiment is four minutes and
touches nothing on the phone.

---

## 4. Install it

```sh
./install.sh        # erases Android's data to make room; it asks you to type ERASE and backs up
./switch.sh android # back to Android afterwards
./uninstall.sh      # phone as it was
```

The install writes the system image into a new `darwin` partition after Android's `userdata`, flashes
`boot_b` and makes slot b active; Android stays installed in slot a. Subsequent installs reuse the
carve ("darwin is there already: nothing erased").

Tested end to end on this phone: `./install.sh`, cable unplugged, cold boot from the power button to
the lock screen with no host attached. The installed path keeps the keybag on the real data volume,
so later boots skip `aks_restore` entirely.

---

## 5. Known traps

### Trap 1 — a fresh install cannot boot: `aks_restore` is unsigned

Reported in [issue #7](https://github.com/kiwiiiii-eth/hakios-fajita/issues/7). The kit as published
ships `prebuilt/userland/aks_restore` unsigned — sha256 `62b7b421…cffa8ad`, the very file the kit's
own `SHA256SUMS` lists — and that program is what creates iOS's system keybag on first boot. Without
a signature AppleKeyStore refuses it:

```
aks_restore[7]: region 0, not code signed
aks_restore: the bag is not made: 0xe00002c1 (aks_keys=1? the entitlement?)
MKB_INIT: FATAL KEYBAG ERROR: kb_load
REBOOTING INTO RECOVERY MODE.
```

Fix, from the kit's own sources:

```sh
ENT=work/hakios-xnu-kernel/userland/src/aks_restore.entitlements
for f in prebuilt/userland/aks_restore \
         work/hakios-xnu-kernel/prebuilt/userland/aks_restore \
         work/hakios-xnu-kernel/userland/obj/aks_restore \
         work/hakios-xnu-kernel/userland/root/bin/aks_restore; do
  ./linuxbin/ldid -S"$ENT" "$f"
  ./linuxbin/ldid -e "$f" | grep -q com.apple.keystore.device && echo "$f ok"
done
LDID="$PWD/linuxbin/ldid" ./setup.sh <IPSW>     # rebuild the image with it
```

`aks_restore` grows from 51024 to 52224 bytes when signed. Sign every copy — `build.sh:474` copies
`obj/` into `root/bin/`, and which copy the image build picks up depends on the path taken.

### Trap 2 — `setup.sh` refuses the kit once you edit it

`setup.sh` verifies every shipped file against `SHA256SUMS` and has no override. Any local change
(a signature, a patch) stops step 1 dead. Either keep your changes out of the manifest's reach, or
re-bless the exact lines and keep a backup:

```sh
cp SHA256SUMS SHA256SUMS.orig
# rewrite the hash for the paths you changed, preserving the original path text
shasum -a 256 -c SHA256SUMS        # must print only OK
```

Paths in `SHA256SUMS` carry a leading `./`. Re-blessing narrows the check to "everything except the
files I edited on purpose"; it still catches a corrupted download for everything else.

### Trap 3 — boot arguments append, and the last copy wins

`EXTRA="a=1 b=2"` appends to the boot line; the kernel honours the **later** occurrence (proved by
`var_store=1 … var_store=0` producing a memory filesystem). Measured while chasing Trap 1:

| boot line | `aks_restore` |
|---|---|
| shipped (`aks_keys=1`) | `0xe00002c1` `kIOReturnNotPrivileged` |
| `aks_keys=0` | `0xe00002c7` `kIOReturnUnsupported` |
| `privs=0` | `0xe00002c1`, unchanged |

`aks_keys` is not in the 350-argument catalogue; `privs` is, and does not help. Leave `aks_keys=1`
alone — it is the configuration `aks_restore` is written for.

### Trap 4 — Android firmware and `--base`

With the loader image as shipped, on the same phone:

- **OOS 11 ABL**: with `--base 0` the image fails with `Load Error` — and so does LineageOS's own
  `boot.img`, which is the tell that the ABL is at fault rather than the image. With
  `--base 0x80000000` it loads.
- **OOS 9.0.12 ABL**: loads with either.

If a fresh 11-based phone "can't load the image", that is where to look, not at the image.

### Trap 5 — a black screen after the logo is not a hang

On the RAM path there is a black gap between the boot logo and the lock screen while the compositor
comes up, and on a fresh `/private/var` the first SpringBoard is slow: `GradientPoster` may time out
and be killed by launchd. Give it ten minutes before concluding anything, and read the live log
instead of guessing:

```sh
grep -a 'SpringBoard\|backboardd\|quietboot' work/out/logs/run-*.txt.live | tail -20
wc -c work/out/logs/run-*.txt.live; sleep 30; wc -c work/out/logs/run-*.txt.live
```

A growing byte count and a `SpringBoard` pid mean it is still starting.

---

## 6. What a Linux host has to change today

Everything below is host-side; the phone and its firmware are untouched. Once issue #7 is fixed
upstream this section shrinks to nothing.

| Change | Why |
|---|---|
| `prebuilt/userland/aks_restore` + its three copies, signed with `com.apple.keystore.device` | Trap 1 |
| `SHA256SUMS`: the lines for those files | Trap 2 |

Keep `SHA256SUMS.orig`. It is the honest record of what you changed, and the answer if anyone asks.

---

## 7. Credits

The signing command, the entitlement and the failure message all already exist in the port's own
`userland/build.sh` and `src/aks_restore.entitlements`. This guide only documents using them, on a
distro the README does not cover, on a phone that had never booted HakiOS before.

Kit and port: [kiwiiiii-eth/hakios-fajita](https://github.com/kiwiiiii-eth/hakios-fajita).
The evidence behind Trap 1, with logs and hashes: [issue #7](https://github.com/kiwiiiii-eth/hakios-fajita/issues/7).
No Apple software or vendor firmware is included in the kit or in this guide.
