# 17. SteamOS のノウハウで Arch Linux ARM + GNOME/KDE を動かす計画

**目的**: 今回確立した「kShimC + 7.2.6-tb710fu カーネル + 内蔵 initramfs」の起動チェーンをそのまま使い、
**rootfs だけ Arch Linux ARM（ALARM）に差し替えて** GNOME（または KDE Plasma）を動かす。

SteamOS は検証用だったので消してよい（`work/steamos/steamos-root.ext4` にイメージ・手順・記録あり。
**Android スロット A は無傷**で、`fastboot --set-active=a` でいつでも戻せる）。

> **この文書は計画のみ。実機の書き換えはまだ実行していない**（ユーザー確認待ち）。

---

## 1. 方針（変えないところ／変えるところ）

| 層 | 方針 |
|---|---|
| ABL → kShimC → boot_b | **そのまま**（`boot_b-steamos-routing.img` = Image-routing + usb-peripheral DTB） |
| カーネル | **そのまま**（7.2.6-tb710fu、ポリシールーティング有効＝WARP 可、display/touch/wifi/audio パッチ入り） |
| 内蔵 initramfs | **そのまま**（aarch64 busybox。`PARTNAME=steamos` を探して ext4 をマウント → `switch_root /sbin/init`） |
| rootfs | **総入れ替え** → Arch Linux ARM（`steamos` パーティション = 128 GiB に配置） |
| パーティション名 | `steamos` のまま使う（initramfs が PARTNAME=steamos を探すため）。気になる場合は後で init を書き換えて改名可（カーネル再ビルド 3 分） |
| デスクトップ | 第一候補 **GNOME on Wayland (GDM)**。KDE Plasma 6 も同手順（パッケージ名だけ違う） |
| Android | 触らない（slot A に残す） |

---

## 2. 材料（実物確認済み）

| 物 | 場所 / バージョン |
|---|---|
| ALARM rootfs | `work/arch/ArchLinuxARM-aarch64-latest.tar.gz`（791 MB / 49,104 entries、linux-firmware 同梱、`/sbin -> usr/bin`、`/usr/bin/init -> ../lib/systemd/systemd`） |
| カーネル Image | `work/steamos/kernel-out/Image-routing`（policy routing 有効） |
| モジュール | `work/steamos/kernel-out/modules-7.2.6-tb710fu-routing.tar`（91 MB） |
| boot_b | `work/steamos/boot-routing/boot_b-steamos-routing.img`（`3cc5d967…`） |
| ファーム | `work/steamos/firmware/`（91 files: adsp/cdsp 分割、zap、NT36532、tplg=TDM、aw882xx）＋ SteamOS イメージの `qcom/gen70900_{sqe,aqe}.fw, gmu_gen70900.bin` |
| 表示スクリプト | `work/lichwang/steamos/rootfs/usr/local/sbin/{tb-native-display,tb-panel-cycle-py}` + `etc/modprobe.d/tb710fu-display.conf` |
| 遠隔操作 | `tb-usb-ncm`（NCM gadget + udhcpd + ssh、172.16.42.1）＋ 我々の鍵・sshd 設定 |
| WARP（任意） | `work/steamos/warp/{warp-svc,warp-cli}`、`tb-warp-up`、`tb-warp.service` |
| デスクトップ（ALARM extra で確認） | `mesa 1:26.2.6`（Adreno 7xx freedreno 対応）、`gnome-shell 51.1`、`gdm 51.1`、`mutter 51.1`、`plasma-desktop 6.8.2`、`kwin 6.8.2` |

---

## 3. 完成後の構成

```
ABL → kShimC(メニュー8秒) → Image 7.2.6-tb710fu（内蔵 initramfs）
  → init: PARTNAME=steamos を探す → /dev/sda15 を ext4 rw マウント
  → switch_root /sbin/init (= /usr/bin/init → systemd)
      ├─ tb-growfs      (初回: resize2fs で 126 GiB に拡張)
      ├─ tb-usb-ncm     (NCM + udhcpd + sshd で遠隔操作)
      ├─ tb-warp        (任意: ARP で PC を gateway → WARP 接続)
      ├─ tb-display     (waw37503→sy7758→dispcc→panel→msm を順に modprobe + DRM off/on)
      └─ gdm → gnome-shell (Wayland) ── /dev/dri/card1 (msm), DSI-1 3200x2000@120
```

---

## 4. 手順

### Phase 0（ホスト・オフライン、30 分）

1. ALARM tarball を展開（~3 GB）
2. カーネル周りを配置
   - `usr/lib/modules/7.2.6-tb710fu/` ← modules tar
   - `usr/lib/firmware/` に **SteamOS イメージの `qcom/` 等をコピー**（GPU の `gen70900_*.fw` 等）＋ `work/steamos/firmware/` を上書きコピー
3. ALARM の kernel/initramfs は使わない（`boot/Image*` は残しても無害。`usr/lib/modules/7.1.6-…` は削除）
4. rootfs の調整
   - `/etc/fstab`: `LABEL=arch-root / ext4 defaults,noatime 0 1`
   - `sshd` 有効化、`/root`・`/home/*` の `authorized_keys`（我々の鍵）、`sudoers.d` NOPASSWD
   - `tb-*` ユニット（display/usb-ncm/warp/growfs）とスクリプト、`modprobe.d/tb710fu-display.conf`
   - `python3` は Phase 2 で pacman 導入（display unit は `ConditionPathExists=/usr/bin/python3` 付きで遅延可）
5. ext4 イメージ作成（**12 GiB から**。初回起動で 126 GiB に拡張）
   ```
   mkfs.ext4 -L arch-root -d rootdir -F arch-root.img 12G
   ```
6. **焼く前に** イメージを `e2fsck -fn` と `debugfs` で検査（`sbin/init`→systemd、モジュール・FW の有無）

### Phase 1（実機、10 分）

```bash
fastboot flash steamos work/arch/arch-root.img      # 12 GiB / 約4分
# boot_b は既に正典（Image-routing + usb-peripheral DTB）。変えない。
fastboot --set-active=b && fastboot reboot
```

### Phase 2（実機・初回起動、20〜40 分）

```bash
# NCM が 172.16.42.1 で上がる → ssh
ssh -i work/steamos/keys/tb710fu_ed25519 root@172.16.42.1
sudo resize2fs /dev/sda15                      # 126 GiB に（tb-growfs が自動でも可）
pacman-key --init && pacman-key --populate archlinuxarm
pacman -Syu --noconfirm
# GNOME の場合
pacman -S --noconfirm --needed python mesa gnome gdm
# KDE の場合
pacman -S --noconfirm --needed python mesa plasma-meta plasma-workspace sddm
systemctl enable gdm            # または sddm
# 遠隔の維持: tb-usb-ncm / tb-display / tb-warp を enable
reboot
```

### Phase 3（表示の確認・調整）

- `systemctl status tb-display` と `/run/tb-native-display.log`
- `journalctl -b -k | grep -iE 'msm|dpu|dsi|panel|smmu'`
- 画面が出ない場合の順:
  1. **simpledrm でまず出す**（msm を blacklist のまま gdm → ソフトウェア描画で GNOME が出る。遅いが動作確認になる）
  2. msm を手で `modprobe` して DSI-1 にモードが出るか確認（`modetest` は libdrm 同梱）
  3. `tb-panel-cycle-py` の off/on を実行
  4. それでもダメなら dispcc のロード順・blacklist を見直し（SteamOS で実績のある並びに固定）

### Phase 4（ネットワーク、任意）

- WiFi: `nmcli device wifi connect <SSID> password <PASS>`（ath12k は `tb-wifi` 相当の modprobe で `wlan0` 出現を確認済み）
- WARP: 既存の `tb-warp-up` / `warp-svc` をそのまま使う（カーネルは routing 有効版なので動く）

### Phase 5（後回し）

音声（AW882xx TDM + tplg + UCM: SteamOS の `/usr/share/alsa/ucm2` 相当を移植する必要あり）、BT、ペン、カメラ。

---

## 5. リスクと対策

| リスク | 対策 / フォールバック |
|---|---|
| **画面が出ない** | simpledrm で GNOME を出す → msm 順序調整。SteamOS で実績のある `tb-native-display` をそのまま使う |
| **GPU/GL が動かない** | Mesa の freedreno が a7xx を掴めば GPU、ダメなら llvmpipe（ソフトウェア）。GNOME はどちらでも起動する |
| **pacman の鍵/ミラー不通** | ALARM の mirror は **http**（https は証明書で失敗するのを実測）。NCM 経由で到達可。必要なら WARP を先に入れる |
| **音声が出ない** | 最初は USB/BT 音声。内蔵 4 スピーカは TDM/UCM 移植後 |
| **壊した/起動しない** | SteamOS イメージを再フラッシュ（`fastboot flash steamos work/steamos/steamos-root.ext4`）、または Android（`fastboot --set-active=a`） |
| **Android の /data** | 触らない（slot A のまま）。Arch 側の作業では userdata を書かない |

---

## 6. 検証項目（合格基準)

- [ ] NCM 復帰 + ssh が通る（headless 制御）
- [ ] `systemctl --failed` が 0（または既知のみ）
- [ ] `/dev/dri` に msm の card、`/sys/class/drm/card*-DSI-1/status = connected`
- [ ] gdm（または sddm）+ GNOME（または Plasma）が起動し、**パネルに UI が出る**
- [ ] タッチで操作できる（NVT touch/pen）
- [ ] `resize2fs` 後 `/` が 126 GiB
- [ ] （任意）WARP 経由で外に出られる、Steam を入れるなら起動する

---

## 7. 所要時間の目安

| 工程 | 時間 |
|---|---|
| Phase 0（ホストで rootfs 組み立て） | 30〜40 分 |
| Phase 1（flash） | 5 分 |
| Phase 2（初回起動 + pacman でデスクトップ導入） | 20〜40 分 |
| Phase 3（表示調整） | 10〜30 分 |
| 合計 | **1〜2 時間** |

---

## 8. 確認したいこと（ここが決まったら実行）

1. **デスクトップは GNOME / KDE Plasma / 最小（sway 等）のどれにするか**（推奨: GNOME。タブレット+タッチで素直、Wayland 既定）
2. **SteamOS を消してよいか**（Android は残す前提）
3. 実行タイミング（今すぐ / 後で）

決まれば Phase 0 から進めます。
