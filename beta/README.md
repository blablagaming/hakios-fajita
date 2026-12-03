# OPiOS 16.5 (HakiOS) – OnePlus 6T: test kit (Beta 0.8.9)

OPiOS (OP for OnePlus): iOS 16.5 on a OnePlus 6T, two ways: **from the Mac** (`./run.sh`: everything in RAM, nothing flashed) or **installed**
(`./install.sh`: the phone starts iOS from its power button and keeps your data; Android stays in its other slot).

[繁體中文](#繁體中文) · [Release notes](https://github.com/kiwiiiii-eth/hakios-fajita/blob/main/releases/v0.8.9-beta.md) · [Issues](https://github.com/kiwiiiii-eth/hakios-fajita/issues)

## 1. What you need

- **Phone** — A **OnePlus 6T** (fajita; not the 6, not the T-Mobile 6T) with an **unlocked bootloader**, running OxygenOS; any of its configurations ([which 6T](#which-6t))
- **Mac** — Apple silicon (tested) or Intel (untried), with [Homebrew](https://brew.sh): `brew install python sevenzip zstd coreutils android-platform-tools ldid`
- **iOS** — Apple's **iOS 16.5 IPSW for iPhone X** (iPhone10,3/10,6, build 20F66, 6.2 GB), downloaded by you, e.g. from https://ipsw.me/iPhone10,3
- **Space** — About **15 GB** free, and a USB cable

### Which 6T

Every configuration installs the same way: `./install.sh` writes the system image into darwin in pieces of 512 MB, and
the phone starts iOS from its storage, as an iPhone does, without reading the 2.6 GB into memory first. It tells which
6T it is at its first step (`the phone: 8 GB RAM, 128 GB storage: ...`); nothing to choose.

| Configuration | Tested | Memory iOS has |
|---|---|---|
| 8 GB / 128 GB | ✅ on our phone | about 5.3 GB |
| 8 GB / 256 GB | ⚪ not yet | about 5.3 GB |
| 6 GB / 128 GB | ✅ starts iOS on a user's phone, Beta 0.8.7 ([#5](https://github.com/kiwiiiii-eth/hakios-fajita/issues/5)); its cameras not yet | about 3.3 GB |
| 10 GB / 256 GB (McLaren Edition) | ⚪ not yet | about 5.9 GB |

`./run.sh` (booting from the Mac) works on the 8 and 10 GB models; a 6 GB one has no room in memory for it: install it instead.

`FLASHROOT=0 ./install.sh` (not on a 6 GB phone) keeps Beta 0.8.1's way: the system image read into memory at each start
(iOS then has about 2.7 GB on an 8 GB phone). If yours is one we have not tried, please tell us how it went in an
[issue](https://github.com/kiwiiiii-eth/hakios-fajita/issues), with `~/HakiOS-6T-backup/<serial>/logs/`.

## 2. Set up (once)

```sh
./setup.sh ~/Downloads/iPhone10,3,iPhone10,6_16.5_20F66_Restore.ipsw   # 15–25 minutes
```

It asks for the phone once, in Android with USB debugging on, to copy its firmware; then it unpacks your IPSW and builds
the images. With a newer kit, `FW=<the old kit>/work/hakios-xnu-kernel ./setup.sh <IPSW>` takes the firmware from the old
kit instead of the phone.

## 3. Try it from the Mac

```sh
./run.sh                       # an hour (SECS=600 ./run.sh: ten minutes)
EXTRA="island=1" ./run.sh      # with the Dynamic Island; EXTRA="gnss=1": the modem's GPS (experimental)
```

(8 GB phones: a 6 GB one has no room in memory for the system image, so install it instead.) The phone can be in Android or fastboot. The lock screen comes up after about 4 minutes; when the time is up iOS stops
and the phone goes back to the fastboot screen. Nothing on the phone is kept: each run starts fresh.
`fastboot oem stop` ends a run early.

## 4. Install it

```sh
./install.sh              # ISLAND=1 ./install.sh for the Dynamic Island
```

> [!WARNING]
> **The first install erases Android's data** (apps, photos, accounts): you type `ERASE` first. Android itself stays.

| Step | What `install.sh` does |
|---|---|
| 1 | Reads the partition table and both slots' boot, dtbo and vbmeta (twice, compared) and keeps them in `~/HakiOS-6T-backup/<serial>/`. **Keep that folder**: `uninstall.sh` puts the phone back from it |
| 2 | The first time only: makes a partition `darwin` from the last 32 GiB of userdata (`GIB=20…64`) and an empty data volume in it from 12 GiB on, and erases Android's data. The loader writes the new table only if nothing but userdata's end and darwin changes, and reads it back |
| 3 | Sends the iOS system image (2.6 GB) in pieces of 512 MB, writes each into darwin and reads it back (about 3 minutes). From then on the phone starts iOS from it where it lies |
| 4 | Puts HakiOS's boot image into the slot Android does not use and makes that slot active. Android's slot is not touched |

Then the phone starts iOS from its power button, from the system image where it lies in darwin: the lock screen within a few minutes.
What iOS keeps (`/private/var`) is on the phone at once; shut down and restart from iOS work as on an iPhone, and a forced
restart is safe (the volume is journaled).

Options: `TARGET=a|b` the slot; `EXTRA="gnss=1"` more kernel arguments; `DEBUG=1` the loader's log on the boot screen, then the kernel's own text (`-v`): a photo of the screen where a start stops says why.

## 5. Update, switch, remove

| Command | What it does |
|---|---|
| `./install.sh` again | Updates an install: steps 3 and 4 only, nothing is erased |
| `./twrp.sh`, then TWRP | The same update from TWRP, with no Mac at the phone: below |
| `./switch.sh android` / `./switch.sh hakios` | Starts Android / HakiOS from then on |
| `./uninstall.sh` | HakiOS off the phone: its slot and the partition table put back, userdata made again (**Android's data and darwin are erased**; `KEEP_ANDROID_DATA=1` skips that, `KEEP_DARWIN=1` leaves the table) |


### Update from TWRP

For a phone HakiOS is installed on (the first install is `./install.sh`: it makes darwin out of userdata).

1. `./twrp.sh` makes `work/out/hakios-6t-v0.8.9-beta-twrp.zip` (about 2.5 GB). It holds **your** system image, made from your IPSW: keep it to yourself.
2. Start a TWRP made for **OxygenOS 11** from fastboot, e.g. `fastboot boot TWRP-3.6.2_11-OP6xT.img` (the [unified 6/6T build](https://sourceforge.net/projects/oneplus-6-series/files/TWRP/)); the official 3.7.0_9 does not start on OxygenOS 11's firmware.
3. Put the zip on the phone: a USB stick over OTG (FAT32 or exFAT; a hub that negotiates power can reset every few seconds), or `adb push hakios-6t-v0.8.9-beta-twrp.zip /tmp/`.
4. Install > the zip > swipe. Then the volume keys: **Vol+ twice** installs, **Vol-** previews (every step shown, nothing written); then the screen's top: the notch (Vol+) or the Dynamic Island (Vol-).
5. Reboot > System.

It writes what `./install.sh` run again writes (the system image into darwin, the boot image into HakiOS's slot), each read back, and keeps the boot partition it replaces next to the zip (`HakiOS-6T-backup/<serial>/`; after `adb push`, in `/tmp` until TWRP restarts: `adb pull /tmp/HakiOS-6T-backup`).

TWRP shows the boot logo and falls back to fastboot? HakiOS's slot may have an empty dtbo (an `install.sh` before 0.8.9 could copy one from Android's slot). Put yours back from the backup: `fastboot flash dtbo_a ~/HakiOS-6T-backup/<serial>/dtbo_a.img` (the slot HakiOS is in; only if the file begins `d7b7ab1e`: `xxd -l 4 FILE`). HakiOS starts with it as before.

## What to try

- **Wi‑Fi, SSH** — Settings → Wi‑Fi, then from the Mac on the same network: `ssh -i work/hakios-xnu-kernel/ssh/client_ed25519 root@<the phone's address>` (`neofetch` greets you)
- **Cellular data** — With a SIM and Wi‑Fi off; Settings → Cellular. Read the release notes' "Cellular data: before you use it": tested with one carrier only, and it uses your plan
- **Personal Hotspot** — Settings → Personal Hotspot → Allow Others to Join, or Control Center. Devices on it use your cellular data
- **Sound** — Ringtones, YouTube in Safari, the volume buttons; Voice Memos records (the speaker is limited to −20 dBFS)
- **Bluetooth** — Pair a Mac, AirPods or a BLE keyboard (Settings → Bluetooth). With `run.sh`, pair again every run
- **Cameras** — The Camera app: the main camera and the front one, photos and videos
- **TrollStore** — On the home screen; install an IPA from Files or Safari
- **HakiReboot** — On the home screen: restart into iOS, into the bootloader's fastboot, or power off (`HAKIREBOOT=0 ./setup.sh` leaves it out)
- **Location** — `gnss=1` (experimental): outdoors, Google Maps in Safari (Apple Maps needs an activated device)

## Known issues

- The second rear camera is not used; scrolling has about one late frame in 25.
- The hotspot runs 802.11g/a (up to 54 Mbps); cellular data is tested only with FarEasTone (Taiwan), roaming not at all.
- No calls; SMS are not kept; no App Store or Apple ID. `neofetch` says "iPhone X" (the user space believes it is one).
- `./run.sh` may stop right at the start now and then (the system image sent over USB arrived damaged): run it again.
- Files: "On My iPhone" is not available. A long press on a picture in Photos or Notes may still close them.

## When something goes wrong

- The logs: `work/out/logs/` for runs, `~/HakiOS-6T-backup/<serial>/logs/` for installs. Open an
  [issue](https://github.com/kiwiiiii-eth/hakios-fajita/issues) with the log, what you did and what you saw (a photo of
  the screen helps).
- **Stuck?** Hold Power + Volume Up until the fastboot screen, then `./switch.sh android` or `./install.sh` again.
  Holding Volume Down while the phone starts shows HakiOS's boot menu.

Support: [issues](https://github.com/kiwiiiii-eth/hakios-fajita/issues) · X [@0x718_718](https://x.com/0x718_718) · ETH `0xec1682e9f297f63407a43f2f29db39bb8f4c8946`

---

# 繁體中文

OPiOS（OP 是 OnePlus 的縮寫）讓 OnePlus 6T 跑 iOS 16.5，兩種用法：**從 Mac 開機**（`./run.sh`：全部在記憶體裡，不刷任何分區），或**安裝到手機**
（`./install.sh`：按電源鍵就進 iOS，資料存在手機上；Android 留在另一個 slot）。

[English](README.md) · [版本說明](https://github.com/kiwiiiii-eth/hakios-fajita/blob/main/releases/v0.8.9-beta.md#繁體中文) · [問題回報](https://github.com/kiwiiiii-eth/hakios-fajita/issues)

## 1. 需要準備

- **手機** — **已解鎖 bootloader 的 OnePlus 6T**（fajita，不是 6，也不是 T-Mobile 版 6T），系統是 OxygenOS；任何一種配置都可以（[機型配置](#機型配置)）
- **Mac** — Apple Silicon（已測）或 Intel（未實測），裝好 [Homebrew](https://brew.sh) 後執行 `brew install python sevenzip zstd coreutils android-platform-tools ldid`
- **iOS** — 自己下載的 **iPhone X iOS 16.5 IPSW**（iPhone10,3/10,6，20F66，6.2 GB），例如 https://ipsw.me/iPhone10,3
- **空間** — 約 **15 GB**，以及一條 USB 線

### 機型配置

每一種配置的安裝方式都一樣：`./install.sh` 把系統映像分成每段 512 MB 寫進 darwin，手機像 iPhone 一樣直接從儲存空間啟動 iOS，
不會先把 2.6 GB 讀進記憶體。它第一步就會說出這是哪一款（`the phone: 8 GB RAM, 128 GB storage: ...`），不用自己選。

| 配置 | 測試狀況 | iOS 可用的記憶體 |
|---|---|---|
| 8 GB／128 GB | ✅ 我們的手機實測 | 約 5.3 GB |
| 8 GB／256 GB | ⚪ 還沒有人測 | 約 5.3 GB |
| 6 GB／128 GB | ✅ 使用者實機可進 iOS，Beta 0.8.7（[#5](https://github.com/kiwiiiii-eth/hakios-fajita/issues/5)）；相機還不行 | 約 3.3 GB |
| 10 GB／256 GB（McLaren 版） | ⚪ 還沒有人測 | 約 5.9 GB |

`./run.sh`（從 Mac 開機）可用在 8 GB 和 10 GB 版；6 GB 版的記憶體放不下，請改用安裝。

`FLASHROOT=0 ./install.sh`（6 GB 版不行）維持 Beta 0.8.1 的做法：每次開機把系統映像讀進記憶體（8 GB 版的 iOS 約有 2.7 GB）。
如果你的配置我們還沒測過，歡迎開 [issue](https://github.com/kiwiiiii-eth/hakios-fajita/issues) 告訴我們結果，附上 `~/HakiOS-6T-backup/<序號>/logs/`。

## 2. 設定（只做一次）

```sh
./setup.sh ~/Downloads/iPhone10,3,iPhone10,6_16.5_20F66_Restore.ipsw   # 15～25 分鐘
```

中途會請你把手機開在 Android、打開 USB 偵錯，用來複製手機的韌體；接著解開 IPSW、建好映像。換新版套件時，
`FW=<舊套件>/work/hakios-xnu-kernel ./setup.sh <IPSW>` 會從舊套件拿韌體，不用再接 Android。

## 3. 從 Mac 開機試用

```sh
./run.sh                       # 一輪 1 小時（SECS=600 ./run.sh：10 分鐘）
EXTRA="island=1" ./run.sh      # 動態島；EXTRA="gnss=1"：數據機 GPS（實驗中）
```

（限 8 GB 版：6 GB 版的記憶體放不下系統映像，請改用安裝。）手機在 Android 或 fastboot 都可以。約 4 分鐘後出現鎖定畫面；時間到 iOS 會停下，手機回到 fastboot 畫面。手機上什麼都不會保留，
每一輪都是全新的。`fastboot oem stop` 可以提早結束。

## 4. 安裝到手機

```sh
./install.sh              # 要動態島：ISLAND=1 ./install.sh
```

> [!WARNING]
> **第一次安裝會清除 Android 的資料**（App、照片、帳號），要先輸入 `ERASE`。Android 系統本身會保留。

| 步驟 | `install.sh` 做什麼 |
|---|---|
| 1 | 把分區表與兩個 slot 的 boot、dtbo、vbmeta 讀兩次比對後備份到 `~/HakiOS-6T-backup/<序號>/`。**這個資料夾請留著**，解除安裝靠它 |
| 2 | 只有第一次：從 userdata 尾端切出 32 GiB 的 `darwin` 分區（`GIB=20…64`），在 12 GiB 之後建空白資料磁碟區，並清除 Android 資料。loader 只在「只改 userdata 結尾和 darwin」時才寫入，並讀回確認 |
| 3 | 把 iOS 系統映像（2.6 GB）分成每段 512 MB 送出，逐段寫進 darwin 並讀回（約 3 分鐘）。之後手機就直接從這份映像啟動 iOS |
| 4 | 把 HakiOS 的開機映像刷進 Android 沒在用的 slot，並設為使用中。Android 那個 slot 完全不動 |

之後按電源鍵就進 iOS（直接從 darwin 裡的系統映像啟動），幾分鐘內出現鎖定畫面。iOS 寫的資料（`/private/var`）直接存在手機上；
iOS 裡的關機、重新開機都能用，強制重開也安全（磁碟區有日誌）。

其他選項：`TARGET=a|b` 指定 slot；`EXTRA="gnss=1"` 加核心參數；`DEBUG=1` 在開機畫面顯示 loader 的紀錄，接著顯示核心自己的文字（`-v`）：開機卡住時拍下螢幕，就能看出原因。

## 5. 更新、切換、移除

| 指令 | 做什麼 |
|---|---|
| 再跑一次 `./install.sh` | 更新已安裝的版本：只做步驟 3、4，不清任何資料 |
| `./twrp.sh`，再用 TWRP | 同樣的更新改在 TWRP 裡做，手機不用接 Mac：見下方 |
| `./switch.sh android`／`./switch.sh hakios` | 之後開機進 Android／HakiOS |
| `./uninstall.sh` | 移除 HakiOS：還原它的 slot 與分區表、重建 userdata（**Android 資料與 darwin 都會清除**；`KEEP_ANDROID_DATA=1` 不清，`KEEP_DARWIN=1` 保留分區表） |


### 用 TWRP 更新

給已經裝好 HakiOS 的手機（第一次安裝要用 `./install.sh`，它會從 userdata 切出 darwin）。

1. `./twrp.sh` 產生 `work/out/hakios-6t-v0.8.9-beta-twrp.zip`（約 2.5 GB）。裡面是**你自己**用 IPSW 做的系統映像，請勿分享。
2. 從 fastboot 開一個 **OxygenOS 11 用**的 TWRP，例如 `fastboot boot TWRP-3.6.2_11-OP6xT.img`（[6／6T 通用版](https://sourceforge.net/projects/oneplus-6-series/files/TWRP/)）；官方 3.7.0_9 在 OxygenOS 11 的韌體上開不起來。
3. 把 zip 放進手機：OTG 隨身碟（FAT32 或 exFAT；會協商供電的 Hub 可能每幾秒重設一次），或 `adb push hakios-6t-v0.8.9-beta-twrp.zip /tmp/`。
4. 安裝 → 選 zip → 滑動。接著用音量鍵：**音量上按兩下**安裝，**音量下**預覽（每一步都跑、不寫入）；再選螢幕上緣：瀏海（音量上）或動態島（音量下）。
5. 重新開機 → 系統。

它寫入的東西跟再跑一次 `./install.sh` 相同（系統映像寫進 darwin、開機映像寫進 HakiOS 的 slot），每一樣都讀回比對；換掉的 boot 分區會備份在 zip 旁邊（`HakiOS-6T-backup/<序號>/`；用 `adb push` 的話在 `/tmp`，TWRP 重開前用 `adb pull /tmp/HakiOS-6T-backup` 拉回）。

TWRP 出現開機 logo 後又回到 fastboot？HakiOS 那個 slot 的 dtbo 可能是空的（0.8.9 之前的 `install.sh` 可能從 Android 那邊抄來空的）。用備份寫回：`fastboot flash dtbo_a ~/HakiOS-6T-backup/<序號>/dtbo_a.img`（HakiOS 所在的 slot；檔案開頭要是 `d7b7ab1e`：`xxd -l 4 檔案`），HakiOS 照常開機。

## 可以試什麼

- **Wi‑Fi、SSH** — 「設定 → Wi‑Fi」連上網路，再從同網路的 Mac：`ssh -i work/hakios-xnu-kernel/ssh/client_ed25519 root@<手機 IP>`（會看到 neofetch）
- **行動數據** — 插 SIM 卡、關掉 Wi‑Fi；「設定 → 行動服務」。使用前請先看版本說明的「行動數據：使用前請先看」：只測過一家電信商，而且會用到你的流量
- **個人熱點** — 「設定 → 個人熱點 → 允許其他人加入」或控制中心。連上的裝置會用到你的行動數據
- **聲音** — 鈴聲、Safari 裡的 YouTube、音量鍵；語音備忘錄能錄音（喇叭限制在 −20 dBFS）
- **藍牙** — 配對 Mac、AirPods 或 BLE 鍵盤（設定 → 藍牙）。用 `run.sh` 時每一輪都要重新配對
- **相機** — 相機 App 的主鏡頭與前鏡頭，能拍照、錄影
- **TrollStore** — 在主畫面上；可從「檔案」或 Safari 安裝 IPA
- **HakiReboot** — 在主畫面上：重新開機、重開到 bootloader 的 fastboot，或關機（`HAKIREBOOT=0 ./setup.sh` 可不裝）
- **定位** — `gnss=1`（實驗中）：到戶外用 Safari 開 Google 地圖（Apple 地圖需要已啟用的裝置）

## 已知問題

- 第二顆後鏡頭還沒用上；滑動約 25 幀有 1 幀晚到。
- 熱點是 802.11g/a（最快 54 Mbps）；行動數據只在遠傳（台灣）實測過，漫遊完全沒測。
- 不能打電話；簡訊不會保存；不能用 App Store、Apple ID。`neofetch` 顯示 iPhone X（使用者空間以為自己是 iPhone X）。
- `./run.sh` 偶爾會一開機就停（經 USB 傳過去的系統映像傳壞了）：再跑一次就好。
- 檔案：「我的 iPhone」無法使用。照片、備忘錄長按圖片仍可能閃退。

## 出問題時

- 記錄：從 Mac 開機在 `work/out/logs/`，安裝在 `~/HakiOS-6T-backup/<序號>/logs/`。到 [issues](https://github.com/kiwiiiii-eth/hakios-fajita/issues)
  回報，附上記錄、你做了什麼、看到什麼（拍下螢幕更好）。
- **卡住了**：按住「電源＋音量上」到 fastboot 畫面，再跑 `./switch.sh android` 或重跑 `./install.sh`。開機時按住音量下會出現 HakiOS 開機選單。

聯絡與支持：[issues](https://github.com/kiwiiiii-eth/hakios-fajita/issues)・X [@0x718_718](https://x.com/0x718_718)・捐款（ETH）`0xec1682e9f297f63407a43f2f29db39bb8f4c8946`
