# HakiReboot

Restart HakiOS into iOS again, into the phone's own boot loader (ABL's **fastboot**), or power it off — what Android's
`reboot bootloader` does, on the OnePlus 6T. Installed with TrollStore.

| Button | What happens |
|---|---|
| Restart | launchd's full restart (as `launchctl reboot`): iOS again |
| Fastboot (bootloader) | `kern.hakios.reboot_to=bootloader`, then the same restart: the kernel writes the PM8998's reboot reason (`0x88f`, 2 << 1) just before the reset, and ABL stays in fastboot |
| Power off | launchd's halt (as `launchctl reboot halt`) |

Back from fastboot: press the power key (START), or `fastboot reboot` on a computer.
Recovery is not offered: HakiOS's slot has no recovery of its own (Android's is in the other slot).

Fastboot needs a kernel with the `REBOOT8998` driver (`drivers/power/hakios.reboot8998.c` in hakios-xnu-kernel); on an
older one the button is greyed out and Restart / Power off still work.

## Build

```sh
./build.sh          # xcodegen generate + xcodebuild + ad hoc signing with the entitlements -> out/HakiReboot.tipa
```

It also makes `out/com.hakios.reboot_<version>_iphoneos-arm64.deb`, the same app as a rootless package for when TrollStore
cannot install it: `dpkg -i` it as root (it goes to `/var/jb/Applications/HakiReboot.app`; its postinst runs
`uicache -p`, as the TrollStore Persistence Helper was registered on this phone).

Or open `HakiReboot.xcodeproj` in Xcode (regenerate it from `project.yml` with `xcodegen generate`). Xcode builds it
unsigned; `build.sh` signs the app (`com.apple.private.persona-mgmt`) and its root helper.

## How it works

- `HakiReboot/` — SwiftUI app. It runs `hakireboot-helper` as root with TrollStore's persona override (`RootSpawn.c`).
- `Helper/main.c` — sets `kern.hakios.reboot_to`, then calls launchd's `reboot3` (`RB2_FULLREBOOT`, `| RB_HALT` for power
  off), the flags Procursus `launchctl reboot` uses. launchd stops every service first, so the data volume is saved
  and unmounted as for any restart.

## 中文說明

按鈕三個：**重新開機**（回 iOS）、**Fastboot（bootloader）**（停在手機原本的 fastboot 畫面）、**關機**。
從 fastboot 回 iOS：按電源鍵（START），或在電腦下 `fastboot reboot`。沒有 Recovery：HakiOS 那個 slot 沒有自己的 recovery。
用 TrollStore 安裝 `out/HakiReboot.tipa`；Fastboot 需要含 `REBOOT8998` 驅動的核心。
