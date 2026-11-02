# 16. 黒画面から SteamOS 起動までの全記録（何が原因で、何をして、どう確認したか）

`11`〜`15` に散らばっていた「起動まで持ってきた経緯」を 1 本にまとめたもの。
**再現したい人向けの手順は §6**、**何が効いたかだけ知りたい人は §3 の表**へ。

---

## 1. 出発点（症状）

| 項目 | 状態 |
|---|---|
| 画面 | 黒（バックライトだけ点く） or kShimC のメニュー画像のまま固まる |
| USB | 一切列挙されない（`dwc3` の gadget が出ない） |
| pstore | 何も残らない |
| UART | 未接続 |
| カーネル | 起動しているのかどうかも分からない |

→ **観測チャネルが全部死んでいる**ので、まず「死因を可視化する」ことが課題だった。

---

## 2. 調査の流れ（時系列）

### 2-1. なぜ何も見えないのかを先に解明

作者 DTB を dtc で逆コンパイルして判明：

- `/chosen/framebuffer@d5100000`（simple-framebuffer）が **`status = "disabled"`** → `console=tty0` の出力先が無い
- `CONFIG_PANIC_TIMEOUT=0` → パニックしても**再起動せず停止**（= USB も再列挙されない）
- `CONFIG_PSTORE_RAM=m`（モジュール）→ userspace が ramoops をロードする前のパニックは**残らない**
- USB gadget は **userspace（`tb-usb-ncm` / diag.sh）が configfs で組む**もの → gadget が出ない＝USB スタック故障とは限らない

**結論: 画面・pstore・USB の沈黙は「失敗の証拠」ではなかった。**

### 2-2. 真因の発見（決定的）

起動に使っている `Image`（49,154,560 B）の**埋め込み initramfs を取り出して中身を検査**した
（`__initramfs_start` / `__initramfs_size` から gzip を厳密長で展開 → cpio を解析）：

```
bin/busybox   ELF machine = 62  →  x86_64  （!!!）
init          #!/bin/busybox sh
```

**arm64 カーネルは `/init`（busybox スクリプト）を exec できない** → `No working init found` で停止。
これが「黒画面・USB 無し・pstore 無し」のすべてを説明した。

原因は作者のビルドスクリプト：

```bash
# kernel/build.sh
mkdir -p ../initramfs; cp /bin/busybox ../initramfs/busybox     # ← ビルドコンテナの arch そのまま
# docker/kernel-build/Dockerfile: FROM debian:trixie + busybox-static
```

作者は Apple Silicon（arm64 コンテナ）なので正しく aarch64 busybox が入るが、
**x86_64 ホストでビルドすると x86_64 busybox が入る**。過去に焼いた kShimC 系イメージは全部これだった
（`tools/steamos/verify_boot_image.py` で全 `.img` を走査して確認）。

### 2-3. 修正版カーネルのビルド

- `kernel-build-x`（aarch64 クロスコンパイラ入り）+ `ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-`
- **旧 Image に埋め込まれた IKCONFIG から config を抽出して復元**（`config-good.txt`）。
  途中、クロスコンパイラ無しの `kernel-build` で `olddefconfig` を回して `CONFIG_DRM_MSM` 等が消えた
  30 MB の Image を作ってしまったので、それは破棄。
- `/build/initramfs/busybox` を **aarch64 静的 busybox**（Debian `busybox-static:arm64` から抽出）に差し替え
- `KBUILD_BUILD_TIMESTAMP` を固定 → **2 回ビルドで完全同一ハッシュ**（再現可能）
- 検証: arm64 magic、ヘッダ `image_size == _end-_text`、config 一致、initramfs busybox=183(aarch64)

### 2-4. kShimC ブートイメージの再梱包

`pack_boot_kshim.py`（kShimC 4 MiB + Image + DTB、`ramdisk_size=0`）で boot_b を再生成。
DTB は作者のものから**1 点だけ変更**: `usb-role-switch` を外して `dr_mode = "peripheral"` 固定
（ADSP/UCSI が無くても UDC を出し、USB NCM の ssh を確保するため）。

### 2-5. rootfs 側の整備（実は起動に必須だったもの）

| やったこと | 理由 |
|---|---|
| 作者 `install_payload.sh` を Docker+loop でオフライン適用 | モジュール 1,653 個 + `tb-*` ユニット + `/etc` 下層設定。**作者スクリプトは `/home/steamos` 不在の `chown` で `set -e` 停止する**ので `finalize_image.sh` で補完 |
| `home.mount` / `steamos-sm8550-expand-home` を mask | 無いと全ログインがデバイスタイムアウトで黒画面（作者 lessons #6） |
| vendor ファーム注入 | ADSP/CDSP/zap/NT36532/tplg。**これで ADSP が起動**し、display/audio/USB PD が動く |
| `gamescope-session` パッチ | タッチモード |
| `sshd` + 鍵、sudoers（NOPASSWD） | ログ回収と作業用 |
| **`resize2fs /dev/sda15`** | rootfs が 11.3 GB しかなく**満杯で Steam 展開が失敗**していた（症状は「Steam が無い」） |
| **Steam クライアント展開** | `/usr/lib/steam/steam.tar.zst`（705 MB）→ `~/.local/share/Steam`。`select_steam.sh` は `steamrtarm64/steam` の存在だけ見る |
| `wifi-on` の `+x` | 0644 で `203/EXEC` → WiFi が上がらなかった |

### 2-6. 画面が出るまで

正常起動では initramfs の `init` が（PID 1 として）`PARTNAME=steamos` を見つけ、ext4 を rw マウントして
`switch_root` → systemd → `tb-native-display.service` が
**aw37503 → sy7758 → dispcc → panel → msm** の順に modprobe し、`tb-panel-cycle-py` で DRM を 1 回 off/on
（NT36532 の冷起動ラッチ競合対策）→ **内蔵パネルに Steam UI が出た**。

途中の重要な学び:

- **非 PID1 から `switch_root` はできない**（"PID must be 1"）。しかも先に `mount --move /dev ...` すると
  その起動の telnet/ssh が壊れる → **switch_root は init に任せる**。
- gamescope が DRM を直接握ると **`/dev/fb0` は更新されない**（黒のまま）。画面確認は目視で。
- 逆に、msm が入る前は simpledrm + fbcon が動いており、dmesg に
  `Console: switching to colour frame buffer device 400x125` が残っていた。

### 2-7. ネットワーク（Steam ログイン）

回線が **Steam ドメインの TLS をリセット**する（有線/無線・ホストからも再現、`example.com` は 200）。
→ Cloudflare WARP が必要。ただしこのカーネルは `CONFIG_IP_ADVANCED_ROUTER`（→`IP_MULTIPLE_TABLES`）が
無効で `ip rule` が使えず、WARP の振り分けができない。**config-good に 3 項だけ足して再ビルド**
（`Image-routing`）し、`sde41 = boot_b` へ **SteamOS 上から `dd`**（fastboot 不使用）で更新。
公式 WARP クライアント（arm64 deb の `warp-svc`/`warp-cli`）で MASQUE 接続 → **Steam ログイン成功**。
`units` は **lower `/etc`** に置く必要がある（`/etc` は overlay で systemd は overlay 前に読む）。
詳細は `15-steam-login-warp-ja.md`。

---

## 3. 決定的だった変更（まとめ）

| # | 変更 | 効いた理由 |
|---|---|---|
| 1 | **initramfs の busybox を aarch64 に** | 真因。`/init` が exec できず停止していた |
| 2 | `dr_mode="peripheral"`（DTB） | ADSP 無しでも UDC/gadget が出る → ssh の観測路 |
| 3 | 作者 payload 適用（modules / `tb-*` / 下層 `/etc`） | display と audio の部品 |
| 4 | vendor ファーム注入 | ADSP 起動 → GPU/TDM/USB PD |
| 5 | rootfs を 126 GiB に拡張 | Steam 展開に必要（11.3 GB では満杯） |
| 6 | Steam クライアント展開 | `select_steam.sh` の前提 |
| 7 | sudo + root SSH（鍵・drop-in 順序） | 遠隔からの作業 |
| 8 | `wifi-on` の `+x` | `wlan0` 出現 |
| 9 | ポリシールーティング有効カーネル | WARP の必須条件 |

---

## 4. 現在の起動チェーン

```
ABL
 └─ kShimC（メニュー 8 秒 → 自動選択）
     └─ Image 7.2.6-tb710fu（+ 内蔵 initramfs: init / diag.sh / nbdroot.sh / aarch64 busybox）
         └─ init: PARTNAME=steamos を探す → ext4 rw マウント → switch_root /sbin/init
             └─ systemd（graphical.target）
                 ├─ tb-native-display  (aw37503→sy7758→dispcc→panel→msm + DRM off/on)
                 ├─ tb-usb-ncm         (NCM gadget 172.16.42.1 / ssh)
                 ├─ tb-warp            (ARP で PC を gateway に → warp-cli connect)
                 ├─ tb-audio-init / tb-adsp-audio-check / tb-touch-check / tb-wifi
                 ├─ tb-bootlog         (/var/log/tb-boot に診断を残す)
                 └─ sddm → gamescope-session → Steam (-gamepadui)
```

---

## 5. 現在の実測状態（再起動後も同じ）

根拠ログ: `work/steamos/diag/dmesg.txt`（1,376 行）、`work/steamos/diag/telnet-0*.log`、
`journalctl -b`（端末上）、`/var/log/tb-boot/`（自動保存）。

- kernel `7.2.6-tb710fu` aarch64、`/proc/fb = msmdrmfb`、`card1-DSI-1` 3200×2000@120
- `tb-native-display` の DRM off/on サイクル rc=0、Steam UI 表示、Steam ログイン済み（ライブラリ画面）
- ADSP 起動（`remoteproc`/`glink`/GPR、`TB710FU TDM … rc=0`）、PipeWire sink、NVT touch/pen、`wlan0` 出現
- `/dev/sda15` 126G（空き 114G）、失敗ユニット 0
- WARP: クリーン再起動の **約 45 秒後に自動で healthy**、`curl https://store.steampowered.com` = 200
  （実測: reboot 20:46:38 → NCM 復帰 +43 秒 → 20:47:27 に steam=200）

---

## 6. ゼロから再現する手順

```bash
# ---- オフライン（PC 側）----
bash tools/steamos/apply_payload.sh            # 作者 payload（modules/units/下層 /etc）
bash tools/steamos/finalize_image.sh           # /home, sshd, mask, hwdb, gamescope, bootlog
python3 tools/steamos/map_vendor_firmware.py   # vendor ファームを DTB のパスに配置
bash tools/steamos/inject_firmware.sh          # rootfs へ注入
# 画像: work/steamos/steamos-root.ext4（現在 sha256 cd5e5b21…、初回 growfs/Steam 展開/WARP 入り）

# カーネル（現在の正典）:
#   work/steamos/kernel-out/Image-routing  … ポリシールーティング有効（WARP 用）
#   work/steamos/kernel-out/modules-7.2.6-tb710fu-routing.tar
# boot イメージ:
#   work/steamos/boot-routing/boot_b-steamos-routing.img  （sha256 3cc5d967…）
#   または work/steamos/boot-fixed/boot_b-steamos-fixed-normal.img（WARP 前の版）

# ---- 実機（fastboot）----
fastboot flash steamos work/steamos/steamos-root.ext4
fastboot flash boot_b  work/steamos/boot-routing/boot_b-steamos-routing.img
fastboot --set-active=b && fastboot reboot

# ---- 初回起動後の一度だけ ----
ssh steamos@172.16.42.1 'sudo warp-cli --accept-tos registration new'   # WARP 端末登録
# （tb-growfs / tb-steam-extract は初回起動で自動実行）
```

**fastboot が使えない場合**（SteamOS 上で root が取れるとき）:

```bash
scp boot_b.img root@172.16.42.1:/tmp/
ssh root@172.16.42.1 'dd if=/tmp/boot_b.img of=/dev/sde41 bs=1M conv=fsync; sync; systemctl reboot'
# boot は sda ではなく sde。boot_a=sde11 / boot_b=sde41 / init_boot_b=sde56
```

---

## 7. 落とし穴（同じ轍を踏まないため）

1. **x86_64 ホストで kernel/build.sh を回さない**（busybox が x86 になる）。`verify_boot_image.py` で必ず検査。
2. rootfs は 11.3 GB で満杯になる。**初回に `resize2fs /dev/sda15`**。満杯時の症状は「Steam が無い」。
3. Steam クライアントは **同梱 tar の展開が必須**（`steamrtarm64/steam` の存在だけ見られる）。
4. `/etc/ssh/sshd_config.d` は**最初の値が勝つ**（`10-konkr.conf` の `PermitRootLogin no` が `99-*` を潰す）→ `09-*` に置く。
5. **`/etc` は overlay**。units と wants リンクは **lower `/etc`**（`mount --bind / /mnt` して書く）。
6. **非 PID1 から `mount --move` / `switch_root` をしない**（その起動の通信路が死ぬ）。
7. gamescope 使用中は `/dev/fb0` が黒でも**画面は出ている**ことがある（目視で確認）。
8. `tb-wifi` の `wifi-on` に実行権限を付ける（作者レイアウトは 0644）。

---

## 8. まだ残っていること

- WiFi の SSID 接続（`wlan0` は出ている。NCM 無しで WARP/Steam を使うため）
- サスペンド/復帰、ゲーム起動（Proton ARM64/FEX）、音声出力、ペン、Bluetooth、カメラ
- WARP の自動再接続は NCM（PC）前提。WiFi 接続後は route 無しでも動くので `tb-warp-up` を
  WiFi でも成立するよう調整する余地あり
- `pacman -Syu` はしない（この port の整合が崩れる）
