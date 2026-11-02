# 14. SteamOS が起動して Steam UI がパネルに出た（2026-11-02 夜）

**結果: `TB710FU` で SteamOS がフル起動し、Steam の画面が内蔵パネルに表示された。**
カーネル → initramfs → SteamOS rootfs → systemd → `tb-native-display`（msm/DSI）→ gamescope → Steam client まで到達。

## 1. 何が効いたか（昨日からの差分）

| # | 打ち手 | 効果 |
|---|---|---|
| 1 | **埋め込み initramfs の busybox を aarch64 に修正**（`Image-fixed4`） | 真因。`/init` が exec できず停止していたのが解消（前日 13 番） |
| 2 | 作者 payload（モジュール 1653 + `tb-*` ユニット + `/etc` 下層） | display/UAC の素材が揃う |
| 3 | **vendor ファーム注入**（`qcom/sm8650/xiaoxin/gt/*`、zap、novatek、tplg= TDM 化） | **ADSP が起動**（`remoteproc`/`glink`/`GPR` が動き、TDM 音声設定ログも出る）。GPU も GPUCC/GMU が進む |
| 4 | **rootfs を 128 GiB に拡張**（`resize2fs /dev/sda15`） | 11.3 GB しか無く満杯だったため Steam 展開が失敗していた（`No space left on device`） |
| 5 | **Steam クライアント展開**（`/usr/lib/steam/steam.tar.zst` 705 MB → `~/.local/share/Steam`） | `select_steam.sh` が `steamrtarm64/steam` を見つけられず `steam.service` が失敗していたのを解消 |
| 6 | `sudoers.d/10-tb-dev`（steamos NOPASSWD） | 以降の root 作業（resize・ログ・設定）を ssh から行えるように |
| 7 | `wifi-on` の **実行権限付与** | `tb-wifi.service` が 203/EXEC で失敗していた。chmod +x で **`wlan0` 出現**（ath12k + tb710fu オーバーライド） |

## 2. 実測ステータス（再起動後も再現）

| 項目 | 状態 |
|---|---|
| kernel | `7.2.6-tb710fu` aarch64（`Image-fixed4`） |
| display | `msm` + `dispcc_sm8550` + `panel_nt36532_wqhd_dual_dsi_dsc` + `sy7758` + `aw37503_regulator` ロード。`/proc/fb = msmdrmfb`、`card1-DSI-1` 3200x2000@120 |
| 画面 | **Steam UI 表示（目視確認）**。`tb-native-display` の DRM off/on サイクル成功 |
| session | `sddm` → `gamescope-session` → `steam -gamepadui -steamos3` + `steamwebhelper` 群 |
| ADSP | `6800000.remoteproc` などが起動、`q6apm-lpass-dais` の TDM 設定ログあり |
| audio | PipeWire 1.6.8、sink = `alsa_output.platform-sound.pro-output-0`（2ch s16le 48 kHz） |
| touch/pen | `NVTCapacitiveTouchScreen` / `NVTCapacitivePen` 登録、`/dev/input/event*` あり |
| WiFi | `wlan0` 出現（`ath12k_wifi7`、`board_name` オーバーライド、MAC 生成）。NetworkManager から接続可能 |
| USB | NCM gadget（`a600000.usb`）、デバイス 172.16.42.1 / PC 172.16.42.x、ssh 可 |
| storage | `/dev/sda15` 126G（空き 114G） |
| bootlog | `/var/log/tb-boot/boot-00-early`, `boot-01-60s`, `boot-02-180s` … 自動保存 |
| 失敗ユニット | WiFi 修正後は **0 件**（修正前は `tb-wifi` のみ） |

## 3. 既知の問題・次の一手

1. **Steam ログインはこのネットワークでは不可**。ホスト（有線・無線の両方）からも
   `api.steampowered.com` / `store.steampowered.com` の TLS が **接続リセット**される（TCP は通る）。
   `example.com` / `google.com` は 200。→ ネットワーク側のフィルタ。**携帯のテザリング or VPN** で回避するのが早い。
2. **root SSH は drop-in の順序**で無効のままだった（`10-konkr.conf` の `PermitRootLogin no` が先に読まれる）。
   → イメージでは `09-tb-root.conf` に改名済み（次回フラッシュで有効）。今回は `steamos` + sudo で運用。
3. **RTC が 1970** で起動し、NTP 同期後に正しくなる（`systemd-timesyncd` 動作）。ログの時刻が前後するのはこのため。
4. `/dev/fb0` は **gamescope が DRM を直接握ると更新されない**（黒のまま）。画面確認は目視か gamescope の状態で行う。
5. 未検証: サスペンド、ゲーム実行、Wi-Fi 実接続、Bluetooth、ペン、カメラ、スピーカ音量。

## 4. 再現手順（ゼロから）

```bash
# 1) オフライン: rootfs に payload + ファーム + 開発用設定を入れる（済）
bash tools/steamos/apply_payload.sh
bash tools/steamos/finalize_image.sh
python3 tools/steamos/map_vendor_firmware.py
bash tools/steamos/inject_firmware.sh
# 画像は work/steamos/steamos-root.ext4（sha256 64dc21ec…、初回起動の growfs と Steam 展開 unit 入り）

# 2) boot_b（kShimC + Image-fixed4 + usb-peripheral DTB）
#    work/steamos/boot-fixed/boot_b-steamos-fixed-normal.img

# 3) 実機へ
fastboot flash steamos work/steamos/steamos-root.ext4
fastboot flash boot_b  work/steamos/boot-fixed/boot_b-steamos-fixed-normal.img
fastboot --set-active=b && fastboot reboot

# 4) 初回起動後（自動化済み: tb-growfs / tb-steam-extract）
#    USB NCM が 172.16.42.1 で上がる
ssh -i work/steamos/keys/tb710fu_ed25519 steamos@172.16.42.1
#    WiFi: software 側は tb-wifi が済。SSID 接続は UI か nmcli で
sudo nmcli device wifi connect "<SSID>" password "<PASS>"
```

Android に戻す: `fastboot --set-active=a`（bootloader に入るには電源長押し → 音量下＋電源）。

## 5. 今夜の教訓（次に効く）

- **x86_64 ホストでのカーネルビルドは禁止**（initramfs の busybox が x86 になる）。`verify_boot_image.py` で必ず検証。
- **rootfs は 11.3 GB しかない**。初回に `resize2fs /dev/sda15` が必須（無いと Steam 展開が失敗し、症状は「Steam が無い」）。
- **Steam クライアントは同梱 tar の展開が必要**。`select_steam.sh` は `~/.local/share/Steam/steamrtarm64/steam` の存在だけ見る。
- **`/etc/ssh/sshd_config.d` は最初の値が勝つ**（`10-konkr.conf` の `PermitRootLogin no` が `99-*` を上書き）。
- 非 PID1 から `mount --move` すると telnet/ssh を壊す（前日）。`switch_root` は init に任せる。

## 6. 成果物

| 物 | 内容 |
|---|---|
| `work/steamos/steamos-root.ext4` | payload + ファーム + sudoers + 初回 growfs/Steam 展開 unit 入り（sha256 `64dc21ec…`） |
| `work/steamos/boot-fixed/boot_b-steamos-fixed-normal.img` | `Image-fixed4` + usb-peripheral DTB（`3fbdc690…`） |
| `work/steamos/diag/dmesg.txt`, `fb*.bin` | 実機から回収した dmesg / framebuffer |
| `tools/steamos/tb-telnet.py` | diag telnet シェル操作（telnetlib 不要） |
| 画像内の追加 | `tb-growfs.service`, `tb-steam-extract.service`, `09-tb-root.conf`, `wifi-on` の +x |
