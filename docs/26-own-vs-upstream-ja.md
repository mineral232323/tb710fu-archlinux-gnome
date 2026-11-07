# 26. 何が「上流（既存）」で、何が「我々の成果」か

TB710FU（Lenovo Xiaoxin Pad Pro GT / SM8650Q）で mainline Linux（Arch/GNOME）を動かすまでに
使った要素を、**出所ごとに区別**してまとめる。

- **A. ベンダー / ハードウェア** … 端末メーカー由来（ファームウェア、仕様）
- **B. コミュニティ上流** … 作者（lichwang / tb710fu-linux）、kShimC、mainline Linux、Arch Linux ARM
- **C. 我々（このプロジェクト）の成果** … 今回やった作業・発見・修正・ツール
- **D. 「上流にある機能を有効化/利用しただけ」** … コードは書いていないが、設定で引き出したもの

---

## A. ベンダー / ハードウェア由来

| 項目 | 内容 |
|---|---|
| デバイス | TB710FU（SM8650Q "pineapple"）、UFS LUNs `sda`..`sdf`、パネル NT36532 3200x2000 |
| ベンダーファーム | ADSP / CDSP（分割 mdt+segments）、`gen70900_zap.mbn`、`vpu33_4v.mbn`、`*.jsn`、Novatek NT36532 FW、`aw882xx_acf.bin`、`aw88461` FW、WCD939x 系 |
| オーディオ tplg | `Lenovo-TB710FU-tplg.bin`（作者が I2S→TDM に書き換えた版を使用） |
| パネル/タッチ仕様 | NT36532（Dual DSI + DSC 120Hz）、ペンは NVT digitizer（解像度未申告） |

> ファームの**抽出・配置**は我々（`tools/steamos/fetch_vendor_firmware.sh`,
> `map_vendor_firmware.py`, `inject_firmware.sh`）だが、中身はベンダー提供物。

---

## B. コミュニティ上流（既存の成果）

### B-1. 作者（lichwang / tb710fu-linux）のカーネル・ブート・スクリプト

| 要素 | 内容 |
|---|---|
| カーネルツリー | `linux 7.2.6-tb710fu`（`tb710fu-kernel-on-freedom.patch`、config-7.2.6-tb710fu） |
| 表示 | `tb-native-display`（aw37503→sy7758→dispcc→panel→msm の順次 modprobe + DRM off/on）、`tb-panel-cycle-py` |
| USB | `tb-usb-ncm` / `tb-usb-ncm-watch`（NCM gadget + ssh 172.16.42.1） |
| 音声 | `tb-audio-init`（TDM/AW882xx ルーティング）、`tb-adsp-audio-check`、WirePlumber ルール群（56/57）、`tb710fu-audio.conf` |
| WiFi | `wifi-on`、`tb710fu-wifi.conf`、ath12k の TB710FU パッチ（CE ポーリング、board_name オーバーライド） |
| 感知/ペン | `tb-touch-check`、`61-tb710fu-pen.hwdb`（解像度 117 units/mm） |
| modprobe | `tb710fu-display.conf`（blacklist + install /bin/false） |
| ブート | **kShimC**（ABL から mainline を起動するシム）、DTB ベース、boot イメージ梱包手順 |
| SteamOS | SteamOS ARM port の適用手順、初期ドキュメント |

### B-2. mainline Linux（カーネル本体）

| 要素 | 内容 |
|---|---|
| msm DP | `qcom,sm8650-dp` ドライバ（`msm_dp_desc_sm8650`）、コンボ PHY（`phy-qcom-qmp-combo`） |
| USB Type-C | UCSI（`ucsi_glink`）、`usb-role-switch`、`typec_displayport`（DP altmode） |
| USB ネット | `rndis_host`、`cdc_ether`、`cdc_ncm`、`usbnet`、xHCI/dwc3 dual-role |
| 電源 | `qcom_battmgr`（`qcom,battery-current-inverted` の仕組みを実装済み）、s2idle |
| その他 | `ramoops`、`ath12k`、`nvt_36xxx`、`aw882xx`、`rtc-pm8xxx` など |

### B-3. Arch Linux ARM / パッケージ

| 要素 | 内容 |
|---|---|
| rootfs | `ArchLinuxARM-aarch64-latest.tar.gz`（linux-firmware 同梱） |
| デスクトップ | GNOME 51.1 / mutter / gdm、Mesa 26.2.6 |
| IME/フォント | `fcitx5` + `fcitx5-mozc`、`ibus-kkc`、`noto-fonts-cjk` |
| その他 | `bluez`、`pipewire`、`seatd`、`weston`、`cage`、`greetd` ほか |

---

## C. 我々（このプロジェクト）がやったこと

### C-1. SteamOS を起動させるまで（「なぜ起動しないか」の解明）

| 成果 | 内容 |
|---|---|
| 起動失敗の真因特定 | 内蔵 initramfs の `/bin/busybox` が **x86_64**（作者の `build.sh` がホスト依存の `cp /bin/busybox`）→ arm64 カーネルが `/init` を exec できず "No working init found" |
| 修正 | aarch64 静的 busybox で initramfs 再構築（`verify_boot_image.py` でアーキテクチャ検査を自動化） |
| 再現可能なビルド | Docker `kernel-build-x` + `ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-`、固定 `KBUILD_BUILD_TIMESTAMP/USER/HOST`。**`kernel-build`（x86）は使わない**（`olddefconfig` で `DRM_MSM` 等が消える） |
| 構成の正典化 | IKCONFIG から `config-good.txt` を抽出し、config 差分 0 を確認 |
| 起動チェーン確定 | kShimC → Image(内蔵 initramfs) → `PARTNAME=steamos` mount → `switch_root` → systemd → display → sddm/gamescope |
| 記録 | `12-why-not-booting-hypotheses-ja.md`（9 仮説と検証）、`16-how-we-booted-ja.md`（決定打 9 点） |

### C-2. SteamOS を動かすまで（検証環境）

| 成果 | 内容 |
|---|---|
| payload 適用 | `apply_payload.sh` / `finalize_image.sh` で rootfs へ反映 |
| ディスプレイ | `tb-native-display` の順序検証、パネルサイクルの効果確認 |
| 初回起動の修正 | rootfs 容量不足（11.3GB full で Steam が "valid Steam path" エラー）→ `resize2fs` + `steam.tar.zst` 展開（`tb-growfs`, `tb-steam-extract`） |
| WiFi/SSH | `wifi-on` の実行権限修正、sshd drop-in の順序（`10-konkr.conf` が先勝ち → `09-*`）、root 鍵配置 |
| ネットワーク | **ポリシールーティング**（`IP_ADVANCED_ROUTER`, `IP_MULTIPLE_TABLES`, `IPV6_MULTIPLE_TABLES`）を kernel に追加（Cloudflare WARP 公式クライアント arm64 を導入し Steam ログイン疎通。`wgcf`+`wireguard-go` は handshake のみで不採用） |
| 記録 | `11`, `13`, `14`, `15` |

### C-3. Arch Linux ARM へ移行（本体）

| 成果 | 内容 |
|---|---|
| 方式 | カーネル/kShimC/initramfs は据え置き、**rootfs だけ ALARM に差し替え**（`17`, `19`） |
| 書き込み | **fastboot の sparse flash が旧 SteamOS の inode を残して `/etc` が "Bad message"** → diag シェル + HTTP + `wget \| dd` で raw 書き込み（`18`） |
| rootfs 構成 | 4 GiB イメージ → 初回 `tb-growfs` で 126 GiB、カーネルモジュール 1,653 / ファーム 3,595 |
| パッケージ運用 | pacman 7 のサンドボックスが **Landlock 非対応カーネルで失敗** → `/usr/local/bin/pacman` ラッパー（`--disable-sandbox`）。ミラーは http（https は証明書不一致） |
| デスクトップ | GNOME 51.1 (Wayland) + GDM オートログイン（後述のログイン画面問題を回避） |
| 音声 | SteamOS と同じ **UCM 無し + pro-audio** 構成を WirePlumber ルールと `tb-audio-init` で再現（4 スピーカ TDM） |
| ペン | 作者の hwdb（117 units/mm）を Arch に導入し libinput に認識させる |
| BT キーボード | **`uhid` モジュール未ロード**で BLE HID が作れず `input-hog profile accept failed` → `uhid` を modules-load に追加 |
| 日本語 | `noto-fonts-cjk` + fontconfig ja 優先、UI は ja_JP、XDG フォルダ名は英語維持、IME は **fcitx5-mozc**（`ibus-mozc` は ALARM に無い）+ GNOME OSK は別途 |
| 記録 | `17`〜`23` |

### C-4. ハードウェア機能の有効化（我々が書いたコード/設定）

| 機能 | 我々の作業 |
|---|---|
| **充電表示バグ** | `qcom_battmgr` が充電中に**負の current_now** を報告（power_supply 規約は正）→ UPower が放電と誤認。**モジュールに符号反転パッチ**（`patches/qcom-battmgr-current-inverted.patch`）+ 充電上限 80%→100%（`tb-charge-limit`） |
| **ath12k クラッシュ** | 作者のポーリング（20ms 遅延ワーク）が NAPI と競合して skb 破壊→Oops。作者が用意していた **`tb_poll_off=1`** を有効化（`/etc/modprobe.d/ath12k-tb710fu.conf`）し、1.28GB ソークで Oops 0 を確認 |
| **サスペンド** | 同じ ath12k 競合が原因で PSHOLD リセットしていた → 修正後 s2idle で安定（`10-tb-s2idle.conf`） |
| **USB ホスト（キーボード/ハブ）** | DTB の `dr_mode` を `peripheral` → **`otg` + `usb-role-switch`** に変更（`22`）。xhci が立ち USB HID/ハブが動作 |
| **USB テザリング（Android RNDIS）** | `CONFIG_USB_NET_RNDIS_HOST` 有効化 + `cdc_ether.c` の `is_rndis()` に **Android 型（class 224/1/3）** を追加（`patches/cdc_ether-android-rndis.patch`）→ `enu1` で DHCP/疎通 |
| **USB-C DP-alt 出力** | DTB の `displayport-controller@af54000` を `status="okay"` + `typec_displayport` を modules-load に追加（`23`）→ 外部ディスプレイ 1080p 出力 |
| **画面回転のペン補正** | 「タッチは mutter が自動追従 / **ペンだけ libinput 校正マトリクスが必要**」と特定。`tb-apply-matrix` + `tb-rotate-sync`（向き検出→適用→GDM 再起動）（`24`） |
| **黒画面復帰** | suspend/resume でディスプレイが再初期化されることを利用し、`rtcwake` でワンコマンド化（`tb-screen-reset`、約8秒・ログアウトなし）（`25`） |
| **GDM ログイン画面** | グリーターが `/tmp/.X11-unix` を chown してユーザーセッションの XWayland が失敗する問題を、`tb-x11unix.path`（所有者監視→root に戻す）で解決 |

### C-5. ツール・ドキュメント（すべて我々）

- `tools/steamos/`（payload/boot/flash/ログ採取/telnet/検証）
- `tools/steamos/patches/`（上記 3 パッチ）
- `tools/steamos/rotation/`, `tools/steamos/display/`
- 本リポジトリの `01`〜`26` のドキュメント

---

## D. 「上流の機能を有効化/利用しただけ」（コードは書いていない）

| 項目 | 上流の何を | 我々は何をした |
|---|---|---|
| DP-alt 出力 | mainline `qcom,sm8650-dp` + combo PHY + `typec_displayport` | DTB の `status` を okay にし、モジュールを load |
| ath12k クラッシュ回避 | 作者実装の `tb_poll_off` パラメータ | modprobe.d で有効化 |
| 充電上限 | `charge_control_end_threshold` sysfs | 100 に設定しサービスで永続化 |
| ペン認識 | 作者の `61-tb710fu-pen.hwdb` | 配置 + `systemd-hwdb update` |
| 4 スピーカ音声 | 作者の `tb-audio-init` / WirePlumber ルール | Arch へ移植・有効化 |
| 表示 | 作者の `tb-native-display` / `tb-panel-cycle-py` | 起動ユニットとして有効化 |
| サスペンド | mainline s2idle | sleep.conf で `MemorySleepMode=s2idle` |
| ブート | kShimC / 作者 DTB | ベースを利用し、DTB を部分的に変更 |
| デスクトップ/IME | GNOME, fcitx5-mozc, ibus-kkc | 設定（autologin, input sources, env） |
| パッケージ | ALARM リポジトリ | ミラー/ラッパー/方針のみ |

---

## まとめ（一言で）

- **上流（作者 + mainline + ALARM）は「起動の土台・ドライバ・デスクトップ」を提供**
- **我々は「起動しない原因の特定と修正」「Arch への移行」「実機で動かない機能の有効化・
  パッチ」「運用ツールとドキュメント」を担当**
- 特に我々の独自成果は:
  1. initramfs の busybox アーキテクチャ不一致の発見と修正
  2. sparse flash による rootfs 破損の発見と raw dd 手順
  3. qcom_battmgr の電流符号パッチ（充電表示）
  4. ath12k ポーリング競合の特定と `tb_poll_off` 有効化（WiFi/サスペンド両方に効いた）
  5. DTB の OTG 化（USB ホスト）と DP 有効化（外部出力）
  6. cdc_ether の Android RNDIS 対応
  7. 回転時のペン補正（タッチは自動、ペンのみマトリクス）
  8. 黒画面の suspend/resume 復帰（`tb-screen-reset`）
  9. GDM ログイン画面の `/tmp/.X11-unix` 問題の回避策
