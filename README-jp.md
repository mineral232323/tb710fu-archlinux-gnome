# TB710FU Arch Linux ARM

[English](README.md) | 日本語版

Lenovo **Xiaoxin Pad Pro GT**（TB710FU / Snapdragon 8 Gen 3 `SM8650Q` "pineapple"）で
**mainline Linux + Arch Linux ARM + GNOME** を常用するためのプロジェクトです。
Android（ZUXOS）は `boot_a` に残したまま、kShimC メニューでデュアルブートします。

> Status: **実機でデイリードライバとして稼働中**（12 GB / 256 GB モデル）
> 対象は TB710FU のみ。他機種・非アンロック個体では使用しないでください。

---

## 概要

- **カーネル**: mainline ベースの `7.2.6-tb710fu`（QCOM/MSM パッチ + 本プロジェクトの修正）
- **ブート**: ABL → `boot_b` の kShimC メニュー → Image（内蔵 initramfs）→ `switch_root`
- **rootfs**: Arch Linux ARM（ext4、`sda15`）
- **デスクトップ**: GNOME 51（Wayland）+ GDM、日本語 UI / fcitx5-mozc
- **動画**: iris VPU のハードウェアデコード（H.264 / HEVC / VP9 / AV1）+ VA-API
- 本リポジトリは **ビルド/書き込みスクリプト・デバイス側の修正・ドキュメント**を管理します

---

## 動作状況

| ハードウェア | 状態 | 補足 |
|---|---|---|
| 内蔵ディスプレイ 3200×2000 | ✅ | Dual DSI + DSC、**120 Hz のみ**（60 Hz は黒画面） |
| タッチ / ペン | ✅ | NT36532。起動時 probe 失敗の自動復旧サービスあり |
| 音声 | ✅ | 4× AW882xx + TDM、スピーカ / ヘッドホン / BT |
| Wi-Fi 7（WCN7850 / ath12k） | ✅ | 実測 **下り 393 Mbps / 上り 347 Mbps**（Ookla、同一サーバー比較） |
| Bluetooth | ✅ | BLE HID（キーボード）含む |
| **USB ホスト（OTG）** | ✅ | USB-C ハブ・キーボード・有線 LAN（`dr_mode=otg` + role switch） |
| **USB テザリング（Android RNDIS）** | ✅ | スマホ接続で `enu1` として DHCP 接続 |
| **USB-C DP-alt（外部ディスプレイ）** | ✅ | 1080p 出力、本体+外部の拡張表示も可 |
| サスペンド | ✅ | s2idle（起動時に固定）。入り 23 ms / 復帰 13 ms / タッチ復帰 0.3〜0.5 s |
| 充電表示 | ✅ | 電流符号の修正済み |
| 画面回転 | ✅ | 表示は mutter、**ペンは libinput 補正**（タッチは自動追従） |
| **HW 動画デコード** | ✅ | iris（`/dev/video0`）。Thorium / Firefox で 4K まで確認 |
| HW エンコード（VA-API） | ⚠️ | ドライバは対応（OBS/VLC 想定）。本環境では未検証 |
| カメラ | ❌ | Linux ドライバ無し |

---

## 起動チェーンとパーティション

```
ABL
 └─ boot_b: kShimC メニュー（8 秒、既定 Arch）
     └─ Image 7.2.6-tb710fu（内蔵 initramfs）
         └─ PARTNAME=arch-root（ext4, rw）をマウント
             └─ switch_root /sbin/init → systemd → GDM → GNOME
```

| 領域 | 内容 |
|---|---|
| `sde11`（`boot_a`） | Android（ZUXOS）。**触らない** |
| `sde41`（`boot_b`） | kShimC + Arch カーネル |
| `sda15`（PARTLABEL `steamos` / LABEL `arch-root`） | Arch rootfs（126 GiB ext4） |

- Android に戻す: `fastboot --set-active=a` → `fastboot reboot`
- Arch に戻す: `fastboot --set-active=b` → `fastboot reboot`

---

## セットアップ（概要）

> 破壊的操作を含みます。必ず **EDL でのフルバックアップ** と `boot_a` の退避を行ってください。

1. **ビルド環境**: Linux PC + Docker（`kernel-build-x` イメージ、`ARCH=arm64` クロスコンパイル）
2. **カーネル**: 作者ツリー + 本プロジェクトのパッチで `Image` とモジュールをビルド
   （`KBUILD_BUILD_TIMESTAMP` などを固定して再現性を確保）
3. **ブートイメージ**: kShimC + `Image` + DTB をパックし、`tools/steamos/verify_boot_image.py` で検証
4. **書き込み**: `fastboot flash boot_b`、または diag シェルから `dd`
5. **rootfs**: Arch Linux ARM の rootfs を ext4 に展開（sparse flash は使わず raw `dd`）
6. **初回設定**: ファームウェア注入、表示初期化順（`tb-native-display`）、
   タッチ復旧、Wi-Fi/動画/VA-API の設定適用

詳細手順は **[docs/16-how-we-booted-ja.md](docs/16-how-we-booted-ja.md)**、
**[docs/17-arch-gnome-plan-ja.md](docs/17-arch-gnome-plan-ja.md)**、
**[docs/19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md)** を参照。
スクリプトは [`tools/steamos/`](tools/steamos/) にあります。

---

## 運用コマンド

| やりたいこと | コマンド |
|---|---|
| 画面が黒い（描画されない） | `sudo tb-screen-reset`（rtcwake で suspend→resume、約 8 秒） |
| 回転後にペンの位置がずれる | `sudo tb-rotate-sync`（向き検出 → マトリクス適用 → セッション再起動） |
| 向きを手動指定 | `sudo tb-apply-matrix <0\|1\|2\|3>` |
| タッチが効かない（起動時 probe 失敗） | `sudo modprobe -r nvt_36xxx && sudo modprobe nvt_36xxx`（通常は自動復旧） |
| HW デコード対応ブラウザ | `thorium`（VA-API 入り Chromium）/ Firefox（prefs 適用済み） |
| パッケージ追加 | `pacman -S --needed --disable-sandbox <pkg>`（**`-Syu` は不可**） |

---

## 主な修正（上流との差分）

| 修正 | 内容 | 記録 |
|---|---|---|
| initramfs の busybox アーキテクチャ | x86_64 → aarch64（起動不能の真因） | [12](docs/12-why-not-booting-hypotheses-ja.md) / [16](docs/16-how-we-booted-ja.md) |
| sparse flash による rootfs 破損 | 古い inode 残留 → raw `dd` に変更 | [18](docs/18-arch-migration-status-ja.md) / [19](docs/19-arch-gnome-boots-ja.md) |
| ath12k の Oops | CE ポーリング競合 → `tb_poll_off=1` | [21](docs/21-ath12k-oops-ja.md) |
| **Wi-Fi 下り速度** | RX A-MPDU 拒否を解消（`tb_rx_ampdu=1`）で 30 → 393 Mbps | [29](docs/29-wifi-throughput-fix-ja.md) |
| 充電表示 | `qcom_battmgr` の電流符号反転 | [20](docs/20-charging-state-ja.md) |
| USB ホスト | DTB を `dr_mode=otg` + `usb-role-switch` に | [22](docs/22-usb-host-and-login-ja.md) |
| USB-C DP-alt | DP ノード有効化 + `typec_displayport` | [23](docs/23-dp-altmode-ja.md) |
| Android USB テザリング | `CONFIG_USB_NET_RNDIS_HOST` + `is_rndis()` 修正 | [22](docs/22-usb-host-and-login-ja.md) |
| 回転時のペン補正 | libinput 校正マトリクス + 切替ツール | [24](docs/24-rotation-ja.md) |
| 黒画面からの復帰 | suspend/resume を `rtcwake` で自動化 | [25](docs/25-display-recovery-ja.md) |
| HW 動画デコード | iris 有効化（`/dev/video0`） | [27](docs/27-hw-video-decode-ja.md) |
| VA-API / ブラウザ | qcom-va-driver + iris パッチ + Thorium / Firefox | [28](docs/28-vaapi-attempt-ja.md) / [30](docs/30-thorium-vaapi-success-ja.md) / [31](docs/31-firefox-vaapi-ja.md) |

---

## 既知の問題・制限

- ~~サスペンド復帰が遅い / 復帰後にタッチが効かない~~ → **修正済み**。
  サスペンド前の FS 同期を省略（入り 4.24 s → 23 ms）、復帰後の NT36532 FW を
  RESX パルス + 再初期化で自動復旧（復帰後 0.3〜0.5 秒でタッチ復活）。
  詳細は [34](docs/34-suspend-resume-fix-ja.md)。
- **`deep` サスペンドは使用不可**（復帰せずハング）。起動時に `mem_sleep` を
  s2idle 固定済み。`/sys/power/state` に直接書き込むツール（`rtcwake` 等）も
  これで安全。
- ~~サスペンド中に PD 充電器を挿すと再起動~~ → **修正済み**（pmic_glink の通知遅延配信）。
  サスペンド中に充電器を挿しても**画面を点けずに充電**できる（`pmic_glink.tb_defer_wake=1`
  で即復帰に変更可）。詳細は [32](docs/32-suspend-charging-reset-ja.md) /
  [33](docs/33-suspend-charging-reset-fix-ja.md)。
- **GDM ログイン画面 → ログイン後の黒画面**（グリーター→セッションの DRM 引き継ぎ）。
  現在はログイン画面運用で、黒くなった場合は再起動で復帰（根本対策は調査中）。
- パネルは **120 Hz 固定**。60 Hz にすると黒画面／破綻。
- DP-alt の初回ホットプラグで内部パネルが黒くなることがある（再挿入または再起動で復帰）。
- 加速度センサーによる自動回転は未対応（手動回転 + ペン補正を使用）。
- 自動輝度・カメラは未対応。
- Chromium（Arch 純正）は VA-API 非対応。HW デコードは **Thorium** か **Firefox** を使用。
- `pacman -Syu` は不可（カーネルを上書きするため）。`IgnorePkg` 設定済み。

---

## リポジトリ構成

| パス | 内容 |
|---|---|
| [`docs/`](docs/) | ドキュメント（セットアップ、ハードウェア修正、上流調査、作業記録） |
| [`tools/steamos/`](tools/steamos/) | ビルド・書き込み・検証スクリプト、パッチ、回転/表示/Firefox ツール |
| [`packaging/`](packaging/) | 追加パッケージの PKGBUILD（例: `thorium-browser-raspi-bin`） |
| `fcc/` | FCC 提出書類の一次資料（PDF/画像、git 管理外） |
| `work/` | ローカルの作業データ・大容量バイナリ（git 管理外） |
| `tb710fu-hyperos-steamos/` | 作者リポジトリの参照用クローン（40 GB、git 管理外） |

---

## ドキュメント

### 全体像・はじめに
- [16-how-we-booted-ja.md](docs/16-how-we-booted-ja.md) — 起動までの全記録（決定的だった変更 9 点、再現手順）
- [26-own-vs-upstream-ja.md](docs/26-own-vs-upstream-ja.md) — 上流（作者/mainline/ALARM）と本プロジェクトの成果の切り分け
- [TB710FU-統合ドキュメント.md](docs/TB710FU-統合ドキュメント.md) — 初期の実機分析・調査の統合版
- 01〜03: 実機分析 / GitHub 調査 / 次の一手

### セットアップ
- [17-arch-gnome-plan-ja.md](docs/17-arch-gnome-plan-ja.md) / [18-arch-migration-status-ja.md](docs/18-arch-migration-status-ja.md) / [19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md)
- [22-usb-host-and-login-ja.md](docs/22-usb-host-and-login-ja.md)（USB ホスト / ログイン画面の試行）

### ハードウェア修正
- [20-charging-state-ja.md](docs/20-charging-state-ja.md) / [21-ath12k-oops-ja.md](docs/21-ath12k-oops-ja.md) / [29-wifi-throughput-fix-ja.md](docs/29-wifi-throughput-fix-ja.md)
- [23-dp-altmode-ja.md](docs/23-dp-altmode-ja.md) / [24-rotation-ja.md](docs/24-rotation-ja.md) / [25-display-recovery-ja.md](docs/25-display-recovery-ja.md)
- [32-suspend-charging-reset-ja.md](docs/32-suspend-charging-reset-ja.md) — サスペンド中の PD 充電器接続で再起動する問題（回避策と復旧）
- [33-suspend-charging-reset-fix-ja.md](docs/33-suspend-charging-reset-fix-ja.md) — **同問題の修正**（pmic_glink の通知をサスペンド中キューに貯めレジューム後に配信。実測で復帰・充電 OK）
- [34-suspend-resume-fix-ja.md](docs/34-suspend-resume-fix-ja.md) — **サスペンド復帰の高速化と復帰後タッチ復旧**（FS 同期スキップ + NVT 再初期化、deep ハングの注意）

### 動画 / VA-API
- [27-hw-video-decode-ja.md](docs/27-hw-video-decode-ja.md) / [28-vaapi-attempt-ja.md](docs/28-vaapi-attempt-ja.md) / [30-thorium-vaapi-success-ja.md](docs/30-thorium-vaapi-success-ja.md) / [31-firefox-vaapi-ja.md](docs/31-firefox-vaapi-ja.md)

### 上流調査・参考資料
- [06](docs/06-tb710fu-hyperos-steamos-ja.md) / [07a](docs/07a-tb710fu-linux-docs-ja.md) / [07b](docs/07b-tb710fu-linux-code-ja.md) — 作者リポジトリの調査
- [04](docs/04-abl-rpmb-unlock-ja.md) / [05](docs/05-fcc-filing-ja.md) — ABL/RPMB、FCC 提出書類
- [docs/fcc/](docs/fcc/) / [docs/sources/](docs/sources/) / [docs/issues/](docs/issues/)

### 過去の記録（SteamOS 移植）
- [08](docs/08-plan-arch-ja.md) 〜 [15](docs/15-steam-login-warp-ja.md) — SteamOS 起動までの経緯（現在は Arch 運用）

---

## クレジット

本プロジェクトは下記の上流成果の上に成り立っています。

- [lich-wang/tb710fu-hyperos-steamos](https://github.com/lich-wang/tb710fu-hyperos-steamos) — カーネルパッチ、kShimC 統合、ボードサポート
- [MeteoricmeteorLL/tb710fu-linux](https://github.com/MeteoricmeteorLL/tb710fu-linux) — DTS、パネル/タッチ/音声/Wi-Fi パッチ
- [sunflower2333/kShimC](https://github.com/sunflower2333/kShimC)、[Project-Aloha/DualBootKernelPatcher](https://github.com/Project-Aloha/DualBootKernelPatcher)
- [deinthoedoka/TB710FU-Archlinux](https://github.com/deinthoedoka/TB710FU-Archlinux) — VA-API ドライバ（v1.3）と Firefox prefs、Wi-Fi/RNDIS の知見の一部
- [radxa-pkg/qcom-va-driver](https://github.com/radxa-pkg/qcom-va-driver) — Qualcomm Iris 向け VA-API バックエンド
- Arch Linux ARM / GNOME / KDE / Thorium Browser / Linux mainline / Qualcomm

ファームウェアは各権利者のライセンスに従い、**各自の端末から抽出**して使用してください（本リポジトリには含めていません）。

## ライセンス

- 本リポジトリのスクリプト・ドキュメント: **MIT**（[LICENSE](LICENSE)）
- カーネルパッチ（`tools/steamos/patches/`、`docs/` 内のパッチ）: **GPL-2.0**
- 第三者コンポーネント: それぞれのライセンスに従います
