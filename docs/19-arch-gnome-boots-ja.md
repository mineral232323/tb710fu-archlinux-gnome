# 19. Arch Linux ARM + GNOME が起動した（2026-11-02 深夜）

**結果: TB710FU で Arch Linux ARM（Arch ベース・pacman）+ GNOME 51.1（Wayland）が動作し、内蔵パネルにデスクトップが出た。**
SteamOS の検証で得た起動チェーン（kShimC + 7.2.6-tb710fu カーネル + 内蔵 initramfs）はそのまま使い、
**rootfs を Arch Linux ARM に差し替えた**。

---

## 1. 現在の構成（実測）

| 項目 | 状態 |
|---|---|
| OS | `Arch Linux ARM`（`/etc/os-release`）、pacman 7.1、gnome-shell 51.1 / mutter 51.1 / mesa 26.2.6 |
| セッション | `Type=wayland`, `Class=user`, `Active=yes`（GDM オートログイン → GNOME） |
| 表示 | `msm` + `panel_nt36532_wqhd_dual_dsi_dsc` + `dispcc_sm8550` + `sy7758` + `aw37503_regulator`、`DSI-1` 3200×2000、`/proc/fb = msmdrmfb`、`tb-native-display` の DRM off/on 成功 |
| 入力 | `/dev/input/event0..4`、NVT touch/pen 認識（ペンは libinput が「resolution 無し」で無視＝要 hwdb） |
| 音声 | PipeWire 稼働（ユーザーセッション） |
| WiFi | `wlp1s0` / `phy0` 出現（`ath12k_wifi7` + tb710fu オーバーライド）。接続は NetworkManager/GNOME 設定から |
| 遠隔 | USB NCM（`usb0` 172.16.42.1）+ sshd、`tb-usb-route` が ARP から PC を gateway に設定 |
| ストレージ | `/dev/sda15` 126 GiB（使用 6.4 GiB / 空き 120 GiB） |
| 失敗ユニット | **0** |

---

## 2. 道のりで踏んだ罠（重要）

1. **sparse flash が古いデータを残す** — `fastboot flash` はスパースイメージのゼロ領域を書かないため、
   過去の SteamOS の inode table が残り **`/etc` が "Bad message"** に。e2fsck で
   「inode 655361 以降が garbage」を確認。→ **`steamos` パーティションへ raw `dd` で全バイト書き直し**
   （diag シェル + HTTP + `wget | dd`）で解決。
2. **diag.sh の 600 秒自動再起動** — diag モードで長い書き込み中に reboot され中断。`touch /tmp/stay` が必須。
3. **ALARM のミラーが http→https リダイレクトで失敗** — `mirror.archlinuxarm.org` は TLS 証明書不一致。
   → `http://mirror.csclub.uwaterloo.ca/archlinuxarm/` に変更。
4. **pacman 7 のサンドボックスが Landlock 非対応カーネルで失敗** — `--disable-sandbox` が必要
   （`DownloadUser = root` だけでは不十分）。
5. **`gnome` グループは ARM ミラーに無い `webkit2gtk`（gnome-boxes 依存）で失敗** — GNOME を明示パッケージで導入。
6. **GNOME Shell がユーザーセッションで abort** — GDM グリーターが `/tmp/.X11-unix` を gdm-greeter 所有にし、
   ユーザーセッションの XWayland 起動が「Wrong ownership」で失敗 → Shell が落ちる。
   → **GDM オートログイン**（グリーターを挟まない）で解消。
7. KDE Plasma（SDDM）も試したが、**KWin が `Failed to find a working output layer configuration: Invalid argument`**
   で描画できず（msm DPU のプレーン制約）。GNOME の mutter は通る。
8. 初回は「Page flip failed: drmModeAtomicCommit: Invalid argument」が 1 回出るが、そのまま描画される
   （GNOME は表示されている）。

---

## 3. 焼き込み／変更点（ブートチェーンは据え置き）

- `boot_b` = `work/arch/boot/boot_b-arch-debug.img`
  （`Image-routing` + usb-peripheral DTB + `panic=15` + initramfs に「switch_root 後も残る NCM/telnet」を追加）
- rootfs = Arch Linux ARM（`work/arch/rootfs-arch/` → 4 GiB イメージ → raw dd → 初回 `tb-growfs` で 126 GiB）
- rootfs に入れたもの: カーネルモジュール 7.2.6-tb710fu（1,653）、ファーム 3,595 ファイル、
  `tb-usb-ncm` / `tb-usb-route` / `tb-growfs` / `tb-wifi` / `tb-native-display`（+ `tb-panel-cycle-py`）、
  `modprobe.d/tb710fu-display.conf`、E2EE 用の静的 busybox、sshd + 鍵、sudo なしの root SSH
- 追加設定: GDM オートログイン（`/etc/gdm/custom.conf`）、`/etc/tmpfiles.d/x11-unix.conf`、
  pacman `--disable-sandbox` 前提、mirrorlist（uwaterloo）
- パーティション名は `steamos` のまま（initramfs の init が `PARTNAME=steamos` を探すため）

---

## 4. 復旧・切り替え

```bash
# Android に戻す（slot A は無傷）
fastboot --set-active=a
# SteamOS に戻す
fastboot flash steamos work/steamos/steamos-root.ext4
fastboot flash boot_b  work/steamos/boot-routing/boot_b-steamos-routing.img
```

---

## 5. 次にやること

1. **WiFi 接続**（GNOME 設定 → Wi-Fi。`wlp1s0` は出ている）
2. **音声**（AW882xx TDM + tplg + UCM の移植。SteamOS の `/usr/share/alsa/ucm2` 相当が必要）
3. **タッチ/ペン**（ペンの解像度 hwdb を入れる。`61-tb710fu-pen.hwdb` を Arch 用に `systemd-hwdb update`）
4. KWin/KDE を使いたい場合は **DRM プレーン制約**の回避（cursor plane 無効化 or msm 側の設定）を調査
5. バッテリー残量・電源・サスペンド・明るさ・画面回転の検証

---

## 6. 成果物

| 物 | 内容 |
|---|---|
| `work/arch/rootfs-arch/` | 調整済み Arch rootfs（ステージング） |
| `work/arch/img/arch-root-4g.img` | 4 GiB 起動用イメージ（raw dd で書き込み） |
| `work/arch/img/arch-root.img` | 12 GiB 版（sparse 問題のため使用せず） |
| `work/arch/boot/boot_b-arch-debug.img` / `boot_b-arch-diag.img` | デバッグ用 boot（背面 NCM/telnet 付き） |
| `work/arch/Image-archdbg` | 上記 initramfs 変更版カーネル |
| `work/arch/tb-{usb-route,wifi,growfs}` 相当 | ユニット/スクリプト |

---

## 7. 追記: 音声・ペン・タッチも動作（2026-11-02 23:20）

- **音声**: サウンドカード `0 [LenovoTB710FU]: sm8650 - Lenovo-TB710FU` を認識（`snd-soc-aw882xx` を
  `/etc/modules-load.d` で自動ロード）。SteamOS と同じ構成を移植:
  - `/etc/wireplumber/wireplumber.conf.d/56-tb710fu-audio.conf`（UCM を使わず **pro-audio** プロファイル、
    sink `alsa_output.platform-sound.pro-output-0` = 「TB710FU 扬声器」、S16LE 48 kHz、suspend 無効）
  - `57-tb710fu-noinput.conf`（内蔵マイクの pro-input を無効化）
  - `/usr/local/sbin/tb-audio-init`（`amixer` で `SECONDARY_TDM_RX_0 Audio Mixer MultiMedia1` と
    `aw882xx_rx_switch`、`aw_dev_*_switch`/`volume` を設定）+ `tb-audio-init.service` 有効
  - テスト: `pw-play` で 440 Hz → **アンプが `aw882xx_start_pa: start success` で鳴動（ユーザー確認）**
- **ペン**: 作者の `61-tb710fu-pen.hwdb`（`EVDEV_ABS_00/01 = 117 units/mm`）と
  `61-tb710fu-pen.rules` を導入 → `systemd-hwdb update` で
  `EVDEV_ABS_00=::117 / EVDEV_ABS_01=::117 / ID_INPUT_TABLET=1` が付与され、libinput が認識。
- **タッチ・ペンとも GNOME 上で反応を確認**（ユーザー確認）。
- **再起動テスト**: 再起動後も GNOME オートログイン、サウンドカード自動ロード＋シンク復帰、
  ペン hwdb 適用、`systemctl --failed` 0 を確認。

### 音声の要点（移植時に知っておくこと）

- このカードに **UCM プロファイルは無い**（SteamOS も UCM を使っていない）。`api.alsa.use-ucm=false` +
  `device.profile = "pro-audio"` で PipeWire に直接乗せる。
- 4 スピーカは **SECONDARY_TDM_RX_0 / MultiMedia1**（4ch を 8slot×32bit の TDM に載せる）。
  フロントエンドはステレオで、カーネル側の MFC マップが L/R を TDM スロット 0,2 / 1,3 に写す。
- **`session.suspend-timeout-seconds = 0` 必須**（レジュームのたびにアンプが TDM クロックに再ロックし、
  失敗すると無音になることがある）。
- ADSP が先に立ち上がらないとカードが出ないので `tb-adsp-audio-check.service` も有効化（25 秒以内に
  カードが無ければ ADSP を再起動）。

### ペンの要点

- NT36532 のペンは X/Y を 0–32000 / 0–20000 で出し、**解像度を申告しない**。libinput は解像度の無い
  tablet を無視するため、hwdb で `EVDEV_ABS_00/01` に 117 units/mm（12.7 型 16:10 = 273.5×171 mm）を設定する。

---

## 8. 追記: サスペンドは「ハードリセット」する（2026-11-02 23:30）

**症状**: 電源ボタン → ロック画面 → 画面消灯 → **そのまま再起動**。`systemctl suspend` でも同じ。

**確認したこと**

| 項目 | 結果 |
|---|---|
| `/sys/power/mem_sleep` | 既定は `s2idle [deep]`。`/etc/systemd/sleep.conf.d/10-tb-s2idle.conf` で `MemorySleepMode=s2idle` を指定したが同じ結果 |
| 直前のジャーナル（永久保存） | 最後の行は `PM: suspend entry (s2idle)`。`suspend exit` は無い |
| pstore（ramoops） | **空**。`CONFIG_PSTORE_CONSOLE` / `PSTORE_PMSG` が無効で、コンソールの常時記録が無い。かつカーネルパニックではなく **PSHOLD リセット**（前セッションの観測と同じ）なので dmesg も残らない |
| 同時刻の dmesg | `dsi_err_worker: MDP FIFO underflow, sw_reset skipped (TB710FU)`（表示の suspend 経路で DSI エラー） |
| 再現性 | `systemctl suspend` で 100%（1 回試行で再現） |

**見立て**: ディスプレイ（msm/DSI）の suspend 経路で DPU/DSI が FIFO underflow を起こし、
その後のハードウェア/ファームウェアが PSHOLD リセットをかけている（カーネルはパニックしていない）。
SteamOS でも `deep` は不安定で s2idle にしており、その s2idle でも本構成ではリセットする。

**当面の措置（済）**

- GNOME: `power-button-action=nothing`（電源ボタンで suspend しない）
- GNOME: `sleep-inactive-ac-type=nothing` / `sleep-inactive-battery-type=nothing`（自動サスペンド無効）
- 画面のブランク/ロックは通常どおり動く

**今後やるなら（未着手）**

1. `CONFIG_PSTORE_CONSOLE=y`（+ 必要なら `PSTORE_PMSG=y`）でカーネルを再ビルドし、suspend 直前の
   コンソールを pstore に残して原因を特定する
2. msm display の suspend を回避する実験: suspend 直前に DPMS off / msm を unbind する、
   `pm_test` で subsystem を絞る
3. ファームウェア/PSHOLD 要因なら mainline では解決困難（SteamOS でも deep 不安定の記録あり）

---

## 9. 追記: 認証情報・sudo・pacman（2026-11-03 00:30）

| 項目 | 設定 |
|---|---|
| `arch` | パスワード `arch`、`sudo` は **NOPASSWD**（`/etc/sudoers.d/10-arch`） |
| `root` | パスワード `tb710fu`（コンソール用。SSH は従来どおり **鍵のみ** = `PermitRootLogin prohibit-password`） |
| pacman | `/usr/local/bin/pacman` ラッパーが `--disable-sandbox` を常時付与（このカーネルは `CONFIG_SECURITY_LANDLOCK` 非対応で pacman 7 のサンドボックスが動かないため） |

```bash
# arch から
sudo pacman -Syu
sudo pacman -S <pkg>
```

動作確認済み: `sudo pacman -Q`（769 パッケージ）/ `sudo pacman -Sy` / `sudo pacman -S tree` → `tree` 起動 OK。

> パスワードは `passwd` で変更してください。`pacman` を直接 `/usr/bin/pacman` で呼ぶと
> サンドボックスエラーになるので、通常はラッパー経由（`pacman`）で使う。

---

## 10. 追記: ブラウザとオンスクリーンキーボード（2026-11-03 01:00）

| ブラウザ | 状態 | 備考 |
|---|---|---|
| **Epiphany (GNOME Web)** 51.2 | **OSK 入力 OK**（タッチだけで使える） | GTK4/WebKitGTK。`pacman -S epiphany`（webkit2gtk 込み ~40 MiB）。WebKit 系のため一部サイト互換は弱い |
| Chromium 156 | OSK 不可 | `--ozone-platform=wayland --enable-wayland-ime` でも OSK が出ない（Wayland text-input-v3 実装不足）。物理キーボードがあれば GPU レンダリングで快適 |
| Firefox 159 | OSK 不可 | 同上。物理キーボード用 |

- GNOME の OSK は `gsettings set org.gnome.desktop.a11y.applications screen-keyboard-enabled true` で有効化
  （GTK アプリでは動作確認済み）
- Chromium の起動フラグは `~/.config/chromium-flags.conf` に
  `--ozone-platform=wayland` / `--enable-wayland-ime` を記載（Arch の chromium ラッパーが読む）
- インストールは **NCM 経由**で行うこと（WiFi は ath12k クラッシュのリスク、21 を参照）
  - Chromium 156: 123.8 MiB / Firefox 159: 68.9 MiB / Epiphany: 3.6 MiB（+webkit2gtk 35 MiB）
- Bluetooth は `systemctl enable --now bluetooth` で有効化済み（`hci0` 認識）。
  キーボードはペアリング待ち（`bluetoothctl devices` 空）

---

## 11. 追記: Bluetooth キーボードが使えない件の修正（2026-11-03 01:05）

**症状**: BT キーボード（IQUNIX MQ80 KB）はペアリング済み・接続成功になるのに、`/proc/bus/input/devices` に
キーボードが現れず、文字入力できない。bluetoothd のログ:

```
bluetoothd: src/service.c:service_accept() input-hog profile accept failed for <MAC>
```

**原因**: `CONFIG_UHID=m` なのに **`uhid` モジュールがロードされておらず `/dev/uhid` が無い**ため、
BLE HID (HOGP) の入力デバイスを作れなかった。

**修正**:

```bash
modprobe uhid                      # /dev/uhid ができる
echo uhid > /etc/modules-load.d/uhid.conf   # 起動時ロード
# 再接続
bluetoothctl disconnect <MAC>; bluetoothctl connect <MAC>
```

→ `IQUNIX MQ80 KB BT3 Keyboard`（event6, kbd）+ `... Mouse`（event7）が出現し、**入力できることを確認**。

**状態**: `bluetooth` は `enable` 済み、キーボードは Paired/Bonded/Trusted、`uhid` は起動時ロード。
※ 再起動後に自動接続されるかは未検証（必要なら `bluetoothctl connect` を systemd で自動化）

---

## 12. 追記: サスペンドが動くようになった（2026-11-03 07:45）

**結論: §8 の「サスペンドで PSHOLD リセット」は、WiFi ドライバのポーリング競合（21 参照）が
サスペンド経路で踏まれていたのが原因だった。`tb_poll_off=1` で解決。**

| テスト | 結果 |
|---|---|
| CUI（GNOME 停止）で `systemctl suspend` | ✅ entry → exit（リセットなし） |
| GNOME 起動中、カーネル直接（`echo mem > /sys/power/state`） | ✅ entry → exit |
| GNOME 起動中、logind 経由（`systemctl suspend`） | ✅ entry → exit |
| **電源ボタンでスリープ → 復帰** | ✅ 3 回連続成功（07:41:38 / 07:42:45 / 07:44:09） |

設定は通常運用に戻した:
- `power-button-action = suspend`
- `sleep-inactive-battery-type = suspend`（1200 秒）/ `sleep-inactive-ac-timeout = 0`
- `/etc/systemd/sleep.conf.d/10-tb-s2idle.conf` の `MemorySleepMode=s2idle` は継続

### 復帰時の「カクつき」の正体（実測）

| 時刻 | 出来事 |
|---|---|
| +0 s | `PM: suspend exit` |
| +0〜4 s | **タッチコントローラの FW 死亡検知 → ファーム再書き込み**（`touch FW dead, re-flashing`、245 KB を SPI 転送）。この間タッチ無効 |
| +1 s | NetworkManager 起床処理、WiFi 再接続モードへ |
| **+9 s** | WiFi 接続開始（`auto-activating connection 'Buffalo-G-E228'`）→ 確立 |
| 以降 | BT キーボード再接続、PipeWire 復帰、GNOME アンロック/描画再初期化 |

＝「落ちたデバイス（タッチ・WiFi・BT）の復帰待ち」であり、異常ではない。
ロック画面を挟まない設定（`lock-enabled=false`）にすると体感は軽くなる（任意）。

---

## 13. 追記: 自動ログインを止めて GDM ログイン画面を出す（2026-11-03 07:55）

**設定**: `/etc/gdm/custom.conf`

```ini
[daemon]
AutomaticLoginEnable=False
AutomaticLogin=arch
WaylandEnable=true
```

これで起動時に **GDM のログイン画面**が出る（`arch` / `arch` でログイン）。

### ハマりどころ（以前オートログインにした理由）

グリーターのセッションが **`/tmp/.X11-unix` を `gdm-greeter` 所有に chown** してしまい、
ユーザーセッションの mutter が

```
gnome-shell: Failed to start X Wayland: Wrong ownership for directory "/tmp/.X11-unix",
             owned by 60578 but should be same as /tmp (owned by (0)) or 1001
```

で XWayland 起動に失敗 → そのまま **gnome-shell が core dump**（ログイン画面に戻る）。
mutter は「所有者が root(0) か自分」のときだけ受け付けるため。

### 修正（GDM のままログイン画面を使えるようにした）

`/tmp/.X11-unix` の所有者が変わったら **root:root 1777 に戻す**イベント駆動ユニット:

- `/usr/local/sbin/tb-fix-x11-unix`（root 以外なら chown、モードを 1777 に）
- `/etc/systemd/system/tb-x11unix.service`（oneshot で上記を実行）
- `/etc/systemd/system/tb-x11unix.path`（`PathChanged=/tmp/.X11-unix` → service を起動、enable 済み）
- 併せて `/etc/tmpfiles.d/x11-unix.conf`（起動時の初期作成）

### 検証

| 項目 | 結果 |
|---|---|
| 起動時の画面 | GDM ログイン画面（`gnome-shell --mode=gdm`）|
| `arch`/`arch` でログイン | ✅ `--mode=user` が起動しデスクトップへ |
| `Wrong ownership` / `Failed to start X Wayland` | 0 件（以前は毎回）|
| core-dump / SIGABRT | 0 件 |
| 失敗ユニット | 0 |

**注意**: ログイン画面でもパスワード入力が必要なため、オンスクリーンキーボードを使えるように
`/etc/dconf/db/gdm.d/00-a11y` で `screen-keyboard-enabled=true` を設定済み（GDM 用 dconf）。

---

## 14. 追記: 日本語フォント・日本語 UI・IME（2026-11-03 08:08）

### フォント

- `noto-fonts-cjk`（181.85 MiB DL / 298.79 MiB）を導入
- `/etc/fonts/local.conf` で **日本語優先**を設定:
  - `sans-serif:lang=ja` → Noto Sans CJK JP
  - `serif:lang=ja` → Noto Serif CJK JP
  - `monospace:lang=ja` → Noto Sans Mono CJK JP
  - ラテン文字の generic は従来どおり（`sans-serif` → Noto Sans）
- ※ `serif` 判定は `compare="eq"` にしないと `sans-serif` にもマッチする（ハマりどころ）

### 日本語 UI + フォルダ名は英語

- `/etc/locale.gen` に `ja_JP.UTF-8` を追加して `locale-gen`
- `/etc/locale.conf` → `LANG=ja_JP.UTF-8`
- `/var/lib/AccountsService/users/arch` に `Language=ja_JP.UTF-8`
- XDG フォルダ名は英語のまま:
  - `~/.config/user-dirs.dirs` に English の完全なエントリ（Desktop/Downloads/Documents/.../Projects）
  - `~/.config/user-dirs.locale` は `en_US.UTF-8`
  - ※ `xdg-user-dirs-update` がログイン時に `user-dirs.locale` を ja に書き戻すことがあるが、
    全エントリが書いてあれば**既存の英語ディレクトリはリネームされない**（不足分だけ日本語で作られる）

### IME（日本語入力）

- **重大な制約**: ALARM に `ibus-mozc` は無い（AUR 不可）。mozc は **`fcitx5-mozc` のみ**。
- GNOME Wayland (mutter 51) は `zwp_text_input_v3` はあるが **`zwp_input_method_v2` が無い**ため、
  fcitx5 のネイティブ Wayland IM は使えない。
  ただし **GTK の IM モジュール経由**なら動く（`GTK_IM_MODULE=fcitx`）。
- 構成:
  - `fcitx5 fcitx5-mozc fcitx5-configtool fcitx5-gtk fcitx5-qt`
  - `~/.config/environment.d/90-fcitx5.conf`:
    `GTK_IM_MODULE=fcitx` / `QT_IM_MODULE=fcitx` / `XMODIFIERS=@im=fcitx` / `SDL_IM_MODULE=fcitx`
  - `~/.config/autostart/fcitx5.desktop`（`fcitx5 -d --replace`）
  - `~/.config/fcitx5/profile`: `DefaultIM=mozc`、`keyboard-us` と `mozc` の 2 つ
- 使い方: **Ctrl+Space** で日本語入力 ON/OFF。GNOME のアプリ（端末・Epiphany 等）で入力できることを確認済み。
- 未検証: Chromium（Wayland の text-input 経路）での IME。必要なら Chromium を X11 モードで使う手がある。

---

## 15. 追記: スクリーンキーボード（OSK）で日本語は不可（2026-11-03 08:40）

**結論: GNOME の OSK では日本語入力できない。日本語は物理キーボード + fcitx5-mozc で使う。**

### 試したことと結果

| 試行 | 結果 |
|---|---|
| `ibus-kkc` 導入 + 入力ソースに `('ibus','kkc')` を追加 | ソースは保持されるが、OSK の地球儀キーには**英語しか出ない** |
| `ibus engine kkc` で直接エンジン切替 | 成功（`ibus engine` が kkc を返す）が OSK には反映されない |
| GNOME の ibus サービス / 手動 ibus-daemon / stale lock 掃除 | ibus 自体は起動できたが OSK の言語一覧は英語のまま |
| `GTK_IM_MODULE=ibus` に切替（GNOME の IM 連携を優先） | 変化なし |
| Chromium を X11 (XWayland) + XIM で起動 + 常時 OSK | 英字のまま（Chromium は XIM 非対応の可能性）|
| Epiphany を X11 で起動 | GTK4 の X11 バックエンドで起動失敗 |

### 構造的な理由

- GNOME の OSK は **compositor の IM（GNOME 内蔵 ibus 連携）** を経由する。
  OSK の地球儀キーは GNOME Shell の入力ソース一覧を表示するが、**ibus エンジン（kkc）が
  その一覧に現れない**（GNOME Shell の検証/連携の問題）。
- mutter 51 は `zwp_text_input_v3` のみ実装で **`zwp_input_method_v1/v2` 非対応**。
  そのため squeekboard / wvkbd / maliit などの Wayland OSK は Wayland アプリでは動かない。
  X11 専用 OSK（onboard 等）は XWayland アプリ限定。
- したがって **OSK で日本語**は、この構成では現実的な解がない。
  （mozc を ibus 用にビルドしても、kkc と同じ「ibus エンジンが OSK に出ない」壁に当たる）

### 現在の運用（動作確認済み）

- 日本語入力: **BT キーボード + fcitx5-mozc**（`Ctrl+Space`、`~/.config/environment.d/90-fcitx5.conf`
  で `GTK_IM_MODULE=fcitx` 等、`~/.config/autostart/fcitx5.desktop` で自動起動）
- OSK: 英字のみ（日本語が要る場面はキーボードを使う）
- `ibus-kkc` はインストール済みだが未使用（不要なら削除可）
