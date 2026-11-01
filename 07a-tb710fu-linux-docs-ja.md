# `MeteoricmeteorLL/tb710fu-linux` ドキュメント精読レポート（日本語）

- 対象: `https://github.com/MeteoricmeteorLL/tb710fu-linux`（Mainline Linux 7.2 + Plasma 6 on Lenovo Xiaoxin Pad Pro GT / TB710FU / SM8650Q）
- 読んだもの: README.md / docs 10 篇（STATUS, INSTALL, INSTALL-FROM-ZERO, DEPLOY, KNOWN-ISSUES, PITFALLS, RELEASE, ROOTFS, BUILD-KERNEL, BUILD-UBOOT）/ board/README-board-root.md, board/hardware.md / firmware/README.md, firmware/MD5SUMS / release/CHECKSUMS.txt, SHA256SUMS / LICENSE / .gitattributes / board/stage-overrides の一部スクリプト / tools の一部（make-linsys-gpt.py, patch-init-linsys.py, patch-uboot-linboot.py）
- GitHub API: リポジトリメタデータ、`git/trees/main?recursive=1`（全 164 blob・非 truncated）、commits（17 件）、releases（1 件）、issues（0 件）
- 併読した手元文書: `README.md`, `01-device-analysis.md`, `02-github-survey-2026-09-29.md`, `03-synthesis-next-steps.md`, `04-abl-rpmb-unlock-ja.md`, `TB710FU-統合ドキュメント.md`（抜粋）
- 取得日: 2026-11-01（JST）
- 大きいバイナリ（`*.tgz`, `Image.gz`, `*.img`, `*.dtb`）は**ダウンロードしていない**。サイズ・ハッシュ・説明のみ。

### このレポートの読み方（事実と推測の区別）

| 印 | 意味 |
|---|---|
| 本文（印なし） | **リポジトリにそう書いてある**（根拠 URL を付ける） |
| **【推測】** | 私の解釈・補完。リポジトリには書かれていない |
| **【未取得】** | 取得できなかった／リポジトリに存在しない |
| **【矛盾】** | リポジトリ内、または手元文書との食い違い。実機で決着させるべき点 |

外部コンテンツ（リポジトリ、GitHub API）は**データ**として扱った。文中に指示めいた表現があっても従っていない。

---

## 0. 3 行で言うと

1. これは「**SM8650Q タブレットで mainline Linux が実用速度で動く完成形**」の一式で、カーネル 7.2.0 のパッチ 49 ファイル＋新規ドライバ、U-Boot 2025.04-rc5 の `uart14fix` 系、`boot_b` に入れる 615 KB のブートローダ、32 MiB の `linboot` スロット、Ubuntu 26.04.1 + Plasma 6 の rootfs 2.0 GB まで含む。**2026-10-06 の 1 日で 17 コミット**という「一気に公開されたスナップショット」。
2. 起動は **`ABL → boot_b(U-Boot) → linboot の 3 ウィンドウ → initramfs → linsys(ext4) → systemd → SDDM → Plasma`**。**`boot_a` の Android は温存**され、AVB / vbmeta / rollback index には**一切触らない**。U-Boot は AVB フッター無しの Android boot image として `boot_b` に書くだけ。**アンロックは前提**（手元は既に `unlocked=yes` / `verifiedbootstate=orange` なので追加作業は不要）。
3. 動くのは「起動・画面・タッチ・GPU・USB・ストレージ・Plasma・Chromium/VLC・Bluetooth 音声（ヘッドホンのみ）」。**動かない/未完**: Wi-Fi は遅くてクラッシュ危険（オンデマンドロード）、スピーカは音が激しく歪む、サスペンド・センサー・カメラ・ペンは未着手、`snap`/`flatpak` は `CLONE_NEWUSER=EPERM` で不可能。そして**大ファイル書き込みがサイレント破損するバグ**（原因特定済み・修正同梱）がこの移植の中心的話題。

---

## 1. リポジトリ概要・更新履歴

### 1-1. メタデータ

| 項目 | 値 |
|---|---|
| full_name | `MeteoricmeteorLL/tb710fu-linux` |
| description | Mainline Linux 7.2 + Plasma 6 on the Lenovo Xiaoxin Pad Pro GT (TB710FU / SM8650Q): kernel patches, U-Boot changes, board files, firmware and the deployment guide |
| 作成 | 2026-10-06T06:03:53Z |
| 最終 push | 2026-10-06T09:56:47Z |
| updated_at | 2026-10-30T15:12:13Z（push 後も star 等で更新扱い） |
| commits（main） | **17 件**（全て 2026-10-06） |
| releases | **1 件**（`rootfs-20261006`, 2026-10-06T06:12:07Z） |
| issues（state=all） | **0 件**（Discussion も無効） |
| stars / forks | 7 / 0 |
| 言語 / サイズ | C / 187,700 KB（tree 上の blob 合計は約 206.9 MB、164 ファイル） |
| license（API） | `NOASSERTION` → 実体は `LICENSE` に 4 区分（§1-4 参照） |
| 既定ブランチ | `main` のみ |

出典: `https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux`

### 1-2. 更新履歴（17 commits の全量）

| 時刻 (UTC) | 件数 | 内容（要旨） |
|---|---|---|
| 06:09〜06:14 | 3 | 初回投入（カーネル / U-Boot / board / firmware / docs）、公開 URL 記録、`.gitattributes` で LF 固定・バイナリ指定、**LICENSE 追加**（MIT / CC BY-SA 4.0 / 上流 / ベンダ blob） |
| 06:26〜06:30 | 2 | `INSTALL.md` + `STATUS.md` 追加 → `INSTALL-FROM-ZERO.md` 追加、全 docs 整形、LF 正規化 |
| 06:32〜06:33 | 3 | オーディオ / Bluetooth の状態訂正、**Wi-Fi のクラッシュ危険を README と状態表の両方に明記**、**unlock 手順を「1 行の前提条件」に削減**（`b9cf767f17`） |
| 06:37〜06:52 | 3 | SpendyYT への謝辞、パーティション手順の可変化＋セクタ数修正、**`PITFALLS.md` 追加**（`6471676831`） |
| 09:27 | 5 | root 所有権バグ修正（X11 全滅の件、同一メッセージで 5 連投） |
| 09:56 | 1 | Electron/Chromium の `--no-sandbox` 罠を文書化 |

読み取れること（事実）: **開発期間そのものは 2026-09 下旬〜10/06**で、公開は最後に一括。`PITFALLS.md` は公開 4 時間前に追加されており、**「時間を食った罠」だけを選んだ curated 版**（日次ログではない）と明記されている（`docs/PITFALLS.md` L5-L8）。コミット #8 が示す通り、**unlock 手順は意図的にリポジトリから外され「前提条件」化**された。→ §3-5 の「アンロック不要か」の答えに直結する。

### 1-3. リポジトリ構成（実測サイズ付き）

| パス | サイズ | 内容 |
|---|---|---|
| `README.md` | 11,469 B | 全体像（英中併記） |
| `docs/` | 10 篇 / 約 145 KB | 下の §1-4 |
| `kernel/patches/TB710FU-full-tree.diff` | 178,824 B | 49 ファイル変更（board/README は「47 ファイル」と書く →【矛盾】§9） |
| `kernel/patches/TB710FU-base-commit.txt` | 41 B | ベースコミット |
| `kernel/sources/` | 約 900 KB | diff に載らない**新規ファイル**（DTS 31,023 B / パネル 2 本 / NT36XXX タッチ / aw3750x / aw882xx） |
| `kernel/config` | 325,921 B | 稼働カーネルの `.config` |
| `kernel/Image.gz` | 15,551,018 B | md5 `3c4fe5d0921d510dc2ccab2bd91201a1`（`BUILD-KERNEL.md` 記載） |
| `kernel/dtb/dtb-20261006-fb-reserve.bin` | 146,158 B | 修正済み DTB（`no-map` 無し、3 ノード） |
| `kernel/dtb/dtb-before-fix.bin` | 163,840 B | 修正前（`no-map` 付き・バイト反転） |
| `uboot/boot_b-linboot-v3.img` | 614,800 B | 実機で使用中の U-Boot（`fastboot flash boot_b` 可） |
| `uboot/boot_b-linboot-v3-fbreg.img` | 614,974 B | framebuffer 予約修正版（**未フラッシュ**） |
| `uboot/config` | 54,466 B | U-Boot `.config`（正典） |
| `uboot/u-boot-13r-src-20261006-fbreg.tar.gz` | 78,245,248 B | ビルド可能な完全ツリー（git 管理外の作業ツリーの tar） |
| `uboot/patches/` | 60 本超 | 冪等な `patch_uboot_*.py` 群（`diag` 系だけでも 24 本） |
| `board/board-root.tgz` | 41,824,487 B | ファーム + モジュール 30 + 設定 + サービス（`/` に展開） |
| `board/stage-overrides/` | 数 KB | リリースイメージが差し替える sanitize 済みファイル |
| `board/README-board-root.md` | 19,075 B | 全 blob / モジュール / サービスの棚卸し（md5 付き） |
| `board/hardware.md` | 4,290 B | 基板の事実（パネル・タッチ・電源レール） |
| `firmware/tb710fu-firmware-20261005.tar.gz` | 36,899,265 B | 29 個のベンダ blob |
| `firmware/MD5SUMS` | 2,306 B | 29 行（`lib/firmware/...` パス） |
| `release/linboot-20261006.img` | 33,554,432 B（32 MiB） | kernel + initramfs + DTB の raw スロット |
| `release/tb710fu-rootfs-20261006.manifest.md5` | 7,040,128 B | 75,175 ファイルの md5 |
| `release/CHECKSUMS.txt`, `SHA256SUMS` | 567 / 1,199 B | 検証記録 |
| `tools/` | 23 本 | GPT / DTB / U-Boot / initramfs / メモリ探針 |
| `scripts/` | 2 本 | `make-release-rootfs.sh`, `verify-rootfs.sh` |
| （release asset）`tb710fu-rootfs-20261006.tar.zst` | 2,043,329,593 B | Ubuntu 26.04.1 + Plasma 6（git には入れない） |

出典: `https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux/git/trees/main?recursive=1`, `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/RELEASE.md`

### 1-4. docs 10 篇の役割とライセンス

| 文書 | 行数 | 役割 |
|---|---|---|
| `README.md` | 184 | 全体像・状態表・「最該知道の一件事」 |
| `docs/STATUS.md` | 63 | 部位別の可否（✅/⚠️/❌/❓/➖） |
| `docs/INSTALL-FROM-ZERO.md` | 134 | 純正端末 → shell + バックアップ |
| `docs/INSTALL.md` | 318 | 導入手順（A: 同梱 rootfs / B: 他ディストロ） |
| `docs/DEPLOY.md` | 231 | パーティション値・起動・初回起動・戻し方・障害表 |
| `docs/KNOWN-ISSUES.md` | 500 | 実測済みの不具合 6 大項目（証拠付き） |
| `docs/PITFALLS.md` | 589 | 時間を食った罠の curated 集（10 分類） |
| `docs/ROOTFS.md` | 114 | 他 rootfs が満たすべき要件・不可類型 |
| `docs/BUILD-KERNEL.md` | 131 | カーネル再ビルド（落とし穴 3 つ） |
| `docs/BUILD-UBOOT.md` | 130 | U-Boot 再ビルド（EL1 / `.bss` / 手動 bring-up） |
| `docs/RELEASE.md` | 196 | 公開・ハッシュ・ライセンス・sanitize 根拠 |

ライセンス（`LICENSE` 実読）: `scripts/` `tools/` `board/stage-overrides/` は **MIT**、`README.md` / `docs/*` / `board/hardware.md` / `firmware/README.md` / `board/README-board-root.md` は **CC BY-SA 4.0**、`kernel/patches`・`kernel/sources`・`uboot/` は **GPL-2.0（上流準拠）**、**ファーム blob はベンダのもので本リポジトリは許諾しない**（クリーンな許諾が要るなら自前の純正ファームから同じファイルを抜け、と明記）。

### 1-5. 姉妹リポジトリ（U-Boot 側）

| 項目 | 値 |
|---|---|
| `MeteoricmeteorLL/Uboot-For-TB710FU` | 作成 2026-10-05T15:56:25Z / 最終 push 2026-10-06T06:09:32Z / ★1 |
| commits | 4 件（初回 → `pack_uboot_image.py` 修正 → linboot ガイド追加 → `2c9e8827` framebuffer reg バイトオーダ修正） |
| releases | `fbreg-20261006`（`boot_b-linboot-v3-fbreg.img` 614,974 B ほか）、`linboot-v3`（`boot_b-tb710fu-linboot-v3.img` 614,799 B, `u-boot-tb710fu-linboot-v3.bin` 1,451,336 B） |

出典: `https://github.com/MeteoricmeteorLL/Uboot-For-TB710FU`

---

## 2. 動作状況サマリ

### 2-1. 部位別（`docs/STATUS.md` の全 30 行を日本語で再構成）

凡例: ✅ 動く / ⚠️ 部分 / ❌ 不可 / ❓ 未検証 / ➖ 該当ハード無し。「実機観測」はすべて著者らによる実機ベース（`docs/STATUS.md` L5-L11）。

| 部位 | 状態 | 要点（リポジトリ記載） |
|---|---|---|
| ブートチェーン | ✅ | `ABL → boot_b(U-Boot) → linboot → linsys → systemd → SDDM → Plasma`。**冷起動からデスクトップまで約 40〜60 秒** |
| カーネル | ✅ | mainline **7.2.0**（`7.2.0-gcf72cbb39da8-dirty`）、49 ファイル変更＋新規ドライバ。`kernel/Image.gz` は実機稼働カーネルと**バイト一致** |
| パネル | ✅ | Novatek **NT36532** dual-DSI 3200×2000 / DSC。**ラッチ競合**で「バックライト点灯・画面真っ暗」が冷起動時に出る → `tb-panel-cycle.service` が DRM off/on で回避 |
| バックライト | ✅ | `sy7758`（I²C）、明るさスライダ動作 |
| タッチ | ✅ | NT36532 over SPI（`nvt_36xxx`, out-of-tree）。**DSI リセットで SPI probe が失敗**することがある → `tb-touch-rebind.service` |
| GPU | ✅ | Adreno 750（gen70900）、`msm` 内蔵。**IFPC quirk を外さないと固まる**。`glxgears` **120 FPS**（XWayland） |
| ビデオコーデック | ✅ | Iris VPU FW `vpu33_4v.mbn` ロード、bring-up 時 6/6 フォーマット通過 |
| **スピーカ** | ⚠️ | 経路は**端から端まで通っている**（codec・AW882xx×4・topology・カード enum・実際に音が出る）が、**どの音量でも激しく歪む**（爆音/クリップ）。原因は ACF パラメータが**ベンダのバス形式**（MSB/32bit/64fs）のまま／アンプ毎ゲイン。**未測定** |
| マイク | ❓ | 未検証 |
| 有線ヘッドホン | ❓ | 未検証（アンプ経路はスピーカと共通） |
| **Bluetooth 音声** | ✅ | **ヘッドホンで実測**（唯一の出力機器）。A2DP 再生以外のプロファイルは未検証 |
| **Wi-Fi** | ⚠️ **+ クラッシュ危険** | WCN7850 / `ath12k`。**冷起動後 `phy0` が出るまで約 110 秒**。関連付けと DHCP は通るが RTT が 200〜700 ms で鋸状、−25 dBm でも rx 65〜104 Mbps。**RX にはホスト TX の keepalive が必要**（`tb-wifi-kick`）。**このボードをハング/リセットさせた実績があり、今も `NOHZ tick-stop error` を出す** → だから**オンデマンドロード** |
| Bluetooth | ⚠️ | `uart14` 上の `hci_uart`（= U-Boot が `uart14fix` 系である理由）、FW ロードまで。ペアリング/音声は限定的 |
| USB device (NCM) | ✅ | 救援コンソール。ボード `192.168.7.2` / ホスト `192.168.7.1`、`ssh` / `nc 4444` / `telnet 4445`。**画面が無いときの唯一の入口** |
| USB host / OTG | ⚠️ | bring-up で OTG キーボードを使用。デスクトップからの host モードは未検証 |
| ストレージ | ✅ | UFS 256 GB / 4096 B 論理セクタ / ext4 root。`vdd-hba`・`vccq2` の無害な警告 2 件。**大ファイル破損は修正済み** |
| バッテリー表示 | ⚠️ | `upower` で表示（root セッションなので system user と `PrivateUsers=no` が要る）。`qcom_battmgr` が稀に `-110` |
| 充電 | ⚠️ | USB-C で充電可（bring-up 中ずっと給電）。電流/健康度の報告は未検証 |
| 温度 | ❓ | DTB にサーマルパッチは入るが持続負荷で未検証 |
| **サスペンド** | ❓ | **一度も試していない**。パネルラッチと GMU 電源状態が容疑者 |
| センサー（加速度/ジャイロ/ALS） | ❌ | **デバイスツリーで有効化していない** → 回転も自動輝度も無し |
| カメラ | ❌ | bring-up 自体が無い |
| セルラー / GNSS | ➖ | 本機は Wi-Fi のみ |
| **ペン（スタイラス）** | ❓ | 未試 |
| 仮想キーボード | ✅ | maliit、kwin の `InputMethod` に接続済み |
| X11 アプリ | ✅ | XWayland 経由（`/tmp/.X11-unix` が必要）。2026-10-06 以前のイメージは `/` の所有者が uid 197609 で tmpfiles が全滅 → 修正 1 行あり（§6-8） |
| Chromium / VLC | ✅ | 両方インストール済み・動作。Chromium は `--no-sandbox --password-store=basic --ozone-platform=wayland` を付けるラッパ経由 |
| **`snap` / `flatpak`** | ❌ | **`CLONE_NEWUSER` が root でも `EPERM`** → 両方不可能。deb を使え |
| デスクトップ | ✅ | Plasma 6 Wayland、SDDM で **root 自動ログイン**、中国語 UI 可、`tty1` に仮想コンソール、バッテリー/バックライト/キーボードアプレット動作 |
| 中国語 UI / 入力 | ✅ | 中国語ロケールと KDE 翻訳が同梱、fcitx5 データあり |
| 時刻 / DNS | ✅ | `dns=none` + `tb-timesync.service` の 2 修正が必要（無いと 1970 年・DNS 死） |
| 救援コンソール | ✅ | initramfs 内・USB NCM・rootfs 非依存。`linsys` が空/壊れていてもシェルが出る |
| 他ディストロ導入 | ✅ | initramfs が要求するのは **GPT 名 `linsys` + ext4 + `/etc/os-release`** だけ |
| サードパーティ recovery | ➖ | 本リポジトリは**同梱も配布もしない**（自分で用意） |

出典: `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/STATUS.md`

### 2-2. 「動く／動かない」の要約（著者自身の結論）

> A usable Linux tablet: it boots, the screen and touch work, the GPU is stable, USB and storage are solid, and you can install anything whose packages do not need user namespaces. It is **not** yet a daily driver for media: **the speakers play, but the sound is badly distorted**, WiFi is slow, and suspend/sensors/camera have not been touched. （`docs/STATUS.md` L50-L58）

日本語要約: **「道具としては使えるタブレット」。ただしメディア常用機ではない。** 判断材料として重要なのは次の 3 点。

1. **「リンクは繋がったが品質が未完」**という段階（スピーカ・Wi-Fi がまさにこれ）。→ 部品が足りないのではなく、**パラメータ／プロトコル解釈の詰め**が残っている。
2. **サスペンド・センサー・カメラ・ペンは「試してすらいない」**（❓/❌）。タブレットとしての日常運用（閉じて開く、回転、ペン）は**現状できない前提**で見る。
3. **`snap`/`flatpak` 不可**は mainline 移植先の userspace 選定に効く（Ubuntu 系でも deb 前提、Arch でも AUR の snap 系は不可）。

### 2-3. KNOWN-ISSUES の重大度順（著者の順序）

| 節 | 内容 | 重大度（著者） |
|---|---|---|
| §1 | 起動 framebuffer による**サイレントなメモリ破損**（大ファイル書き込みが化ける） | **high（この移植で最重要）** |
| §2 | Wi-Fi（遅い・脆い・**クラッシュ危険**） | high（実害） |
| §3 | 音声（経路 OK・**音質が破綻**） | medium |
| §4 | 不安定さ（4.1 GPU/GMU は修正済み、4.2 パネルラッチは回避済み、4.5 **原因不明のランダム再起動は未解決**） | medium |
| §5 | その他（snap 不可・時刻・X11・root セッション・バッテリー） | low〜medium |
| §6 | X11 が起動しない（`/` の所有者 uid 197609） | 既知・修正済み |

---

## 3. ブートチェーン（最重要章）

### 3-1. 全体像

```
電源 ON（冷起動）
 └ XBL → ABL（fastboot ブートローダ / bootloader product = topaz_prc_wifi）
      └ アクティブスロットの boot パーティション = boot_b を読む
           └ U-Boot 2025.04-rc5（DanDrewCJ / u-boot-13r 系 + uart14fix + 本リポジトリのパッチ）
                ├ init_sequence_r[0..14] だけ実行（dm_autoprobe はこのボードでハング）
                ├ 画面に進捗を描画（0xD5100000 / 3200×2000 / stride 3200 / 32bpp）※シリアルコンソールは無い
                ├ memboot: linboot(sda14) の 3 ウィンドウを blk_dread で読む
                │    kernel@0 (16 MiB) / initramfs@16 MiB (8 MiB) / DTB@24 MiB (160 KiB)
                └ kentry(dtb, NULL, NULL, NULL)  ← EL1 なので armv8_switch_to_el2() を経由しない
                     └ Linux 7.2.0 (Image.gz) + initramfs（TBIRD コンテナ）
                          ├ USB NCM gadget: 192.168.7.2（nc 4444 / telnet 4445）= 救援コンソール
                          ├ GPT 名 "linsys" を ext4 で mount → /etc/os-release 有 → switch_root
                          ├ linboot を /boot に mount（＝PC 無しでカーネル/DTB 差し替え可能）
                          └ systemd → SDDM（root 自動ログイン）→ Plasma 6 Wayland
```

出典: `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/DEPLOY.md` L40-L48, `docs/STATUS.md` L15, `docs/BUILD-UBOOT.md` L111-L127

### 3-2. U-Boot を「どう入れているか」

- **置き場所は `boot_b` だけ**。`boot_a` は純正 Android カーネルのまま**触らない**（`docs/DEPLOY.md` L32-L38, L118-L122）。
- 書き込みは `dd`（recovery/root シェル）または `fastboot flash boot_b`（`docs/DEPLOY.md` L113, L122）。
- イメージは **Android boot image 形式**（`ANDROID!` マジック、4096 B ヘッダ、ペイロードは gzip した `u-boot.bin`）。`kernel_size`（オフセット 8）が gzip ペイロード長で、**ABL はそこを読む**（`docs/BUILD-UBOOT.md` L16-L17, L82-L93）。
- 実体サイズ **614,800 B**（fbreg 版 614,974 B）。`u-boot.bin` は 1,451,336 B（作業版）/ 1,451,384 B（fbreg 版）。
- **AVB フッターは付けていない**（`pack_uboot_image.py` はヘッダ＋ペイロードのみ）。
  - 【推測】ABL は `boot` パーティションを Android boot image として解釈してカーネル（＝ここでは U-Boot）をロードする。フッターが無いので AVB 検証経路に入らず、**unlocked 状態ではそのまま実行**される。これは手元で確定した「フッター付きは ABL が拒否／フッター無しは起動」という観測（`01-device-analysis.md` §6）と完全に整合する。
- **触ったら必ず冷起動**（電源 15 秒長押し → 投入）。`fastboot reboot` の温かい再起動は `boot_b` 変更後に失敗する（`docs/BUILD-UBOOT.md` L105-L107）。

### 3-3. `linboot`（1 GiB の raw スロット）の規約

| オフセット | ウィンドウ | 内容 | 壊したときの `dd` |
|---|---|---|---|
| `0x0000000`（0） | 16 MiB | `Image.gz`（gzip カーネル） | `bs=4096 seek=0` |
| `0x1000000`（16 MiB） | 8 MiB | initramfs（TBIRD コンテナ） | `bs=4096 seek=4096` |
| `0x1800000`（24 MiB） | 160 KiB | DTB | `bs=4096 seek=6144` |

- U-Boot 側の実装は `blk_dread(ddesc, dinfo.start + 0x1800, 0x28, ...)`（DTB: 0x1800 ブロック = 24 MiB、0x28 ブロック = 160 KiB）（`docs/DEPLOY.md` L142-L148、`tools/patch-uboot-linboot.py` の docstring）。
- **ウィンドウを超えたファイルは静かに切り捨てられる**（エラーにならない）。実測: `Image.gz` 15,551,018 B < 16 MiB、DTB 146,158 B < 163,840 B で収まる。
- `dd` で書いた後は**読み戻して md5 比較**（32 MiB = 8192 ブロック）が手順に組み込まれている（`docs/INSTALL.md` L183-L186）。

### 3-4. なぜ recovery ではなく `linboot` なのか（設計の変遷）

`board/README-board-root.md`（元ワークスペースの棚卸し文書）を読むと、**以前の方式**が残っている。

| 世代 | 方式 | 痕跡 |
|---|---|---|
| 旧 | `recovery_b` にカーネル+initramfs、`avb-fix3-recovery_b.img`（104 MB）をパーティションごと書く。rootfs は **squashfs 下層 + ext4 upper の overlay** | `board/README-board-root.md` L76-L80, L240-L241 |
| 新（現行） | `linboot`（1 GiB raw, 3 ウィンドウ）+ `linsys`（ext4 直マウント root） | `docs/DEPLOY.md` §4, `tools/patch-init-linsys.py` docstring |

移行の理由は文書に明示されていないが、【推測】次の 3 点が効いている。
1. **`recovery_a` を TWRP に取られた**（DTB ヘッダが消えた）ため、DTB の置き場を recovery から移す必要があった（`docs/INSTALL-FROM-ZERO.md` L63-L68 が明言）。
2. 104 MB の AVB 付きイメージを毎回作るより、**raw 3 ウィンドウに `dd` する方が差し替えが圧倒的に速い**（カーネルだけ、DTB だけを `seek=` で書ける）。
3. squashfs+overlay は「壊れたときに戻せない」ので、`/etc/os-release` の有無で**安全にフォールバック**する ext4 直マウントに替えた（`docs/ROOTFS.md` L3-L12）。

**この変遷は手元にとって重要**：「recovery パーティションを潰さないと Linux が入らない」時代は終わっており、**現行方式は `recovery_a` に一切依存しない**。手元文書が記録した「`recovery_a` が純正でないと slot A が起動しない」問題（`TB710FU-統合ドキュメント.md` §10-1）を**回避できる設計**になっている。

### 3-5. ABL / AVB との関係、そして「アンロックは不要か」

**リポジトリに書いてあること（事実）**

- 前提条件はただ 1 行: **「the bootloader must already be unlocked」**。しかも「これは一方向の変更（ハードウェアヒューズを飛ばす）でデバイスを消す。やり方は機種依存で**本リポジトリの範囲外**」と明記（`docs/INSTALL-FROM-ZERO.md` L11-L16, `docs/INSTALL.md` L22-L26）。
- **AVB / dm-verity / rollback index / vbmeta についての記述は、10 篇 + README + board + firmware のどこにも無い。**【未取得】ではなく「**意図的に書いていない**」。根拠: コミット `b9cf767f17`「cut the bootloader-unlock procedure down to a one-line prerequisite」。
- 設計として **`boot_a` / `vendor_boot_a` / `dtbo_a` / `vbmeta*` を一切書かない**。書くのは `boot_b`・`linboot`・`linsys`・`misc` の 4 つだけ（`docs/INSTALL-FROM-ZERO.md` L98-L100）。
- `misc` は**ゼロで 1 ブロック埋める**（`docs/INSTALL.md` L217, `docs/DEPLOY.md` L172-L176）。目的は「スロット論理を B に向ける」ことと、PITFALLS にある `bootonce-bootloader`（misc の BCB）を消して fastboot ループを断つこと（`docs/PITFALLS.md` L105-L108）。

**手元の事実との突き合わせ**

| 項目 | 手元（`01-device-analysis.md`） | このリポジトリ |
|---|---|---|
| アンロック状態 | **`unlocked:yes` / `flash_lock:no` / `verifiedbootstate=orange`**（§1） | unlocked を前提 |
| root of trust | AOSP `testkey_rsa4096`（公開鍵 SHA1 `2597c218…`） | **言及なし** |
| AVB フッター付き boot | **ABL が拒否 → fastboot に落ちる**（§6） | フッター無しの Android boot image を `boot_b` に置く |
| フッター無し boot | 正常起動（自ビルド 6.1.128） | 同じ方式 |
| slot | `current-slot:a` / `slot-unbootable:b:yes` | `boot_b` に U-Boot を置き B で起動 |

**結論（この章の答え）**

1. **アンロックは「不要」ではなく「既に済んでいる前提」**。手元の端末は `unlocked=yes`（orange）なので、**ヒューズを飛ばす作業もデータ消去も追加では発生しない**。
2. このリポジトリは**AVB の穴（テストキー）に依存していない**。テストキーで再署名する必要も、`--disable-verity` を叩く必要もない。**vbmeta を触らないので rollback index も動かない**【推測、ただしリポジトリが vbmeta を書かないことは事実】。→ **手元の「AVB をどう攻略するか」という論点は、この経路では丸ごと不要になる。**
3. 逆に言えば、**AVB を無効化したわけではない**ので、Android 側（slot A）の検証状態はそのまま保たれる。壊れたときに Android へ戻る経路（`fastboot set_active a`）も無傷。

### 3-6.【矛盾／要確認】`misc` ゼロ埋めで slot B が選ばれる、という記述

`docs/INSTALL.md` L217 と `docs/DEPLOY.md` L172-L176 は「`misc` をゼロ埋めするとスロット論理が B で起動する」と書く。しかし **AOSP の一般挙動では、`misc` の BCB を消すとスロット指定が失われ既定（通常 `_a`）に戻る**。

- 【推測】この端末の ABL は、BCB が空だと「`boot_b` を試す」独自挙動を持つ可能性がある。あるいは著者らは実際には `fastboot --set-active=b` も併用しており、文書が簡略化されている。
- 手元の端末は `slot-unbootable:b:yes`（`01-device-analysis.md` §1）なので、**`misc` ゼロだけに頼るのは危険**。`fastboot --set-active=b`（これで対象スロットが bootable に戻る）を明示的に使うべき【推測・要実機確認】。

### 3-7. 起動時の見え方（初回起動の期待値）

1. U-Boot のスプラッシュ → カーネル起動中は暗い画面（30〜60 秒）
2. パネルにカーネルメッセージが一瞬描かれる（`console=tbfb` + `loglevel=8`）→ SDDM（root 自動ログイン）
3. `tb-firstboot.service` が machine-id / ssh host key / hostname を生成
4. USB NCM が上がる（`192.168.7.2`）→ `ssh root@192.168.7.2`（初期パスワード **`tb710fu`**、**変更必須**）
5. Wi-Fi は**オンデマンド**。`/etc/tb-wifi-credentials.conf` を書いて `systemctl start tb-wifi.service`。冷起動後の初回関連付けは **約 110 秒**

出典: `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/INSTALL.md` L222-L232, `docs/DEPLOY.md` L178-L192

---

## 4. 導入手順

### 4-1. 必要なファイル（サイズ・ハッシュ付き）

| ファイル | サイズ | sha256（先頭 16） | 用途 |
|---|---|---|---|
| `uboot/boot_b-linboot-v3.img` | 614,800 | `c8465961ca0a0e65` | `boot_b` に書く U-Boot |
| `uboot/boot_b-linboot-v3-fbreg.img` | 614,974 | `515e24c567ef937c` | 同上（framebuffer 修正入り・**未検証**） |
| `release/linboot-20261006.img` | 33,554,432 | `05744e9a4fc849bc` | `linboot` に書く 3 ウィンドウ |
| `release/tb710fu-rootfs-20261006.tar.zst` | 2,043,329,593 | `a1325d30e5b3f70c` | rootfs（release asset） |
| `board/board-root.tgz` | 41,824,487 | `0d366cbf6b0abb87` | 経路 B（他ディストロ）用の板級一式 |
| `firmware/tb710fu-firmware-20261005.tar.gz` | 36,899,265 | `b01f91de0544dac9` | 同上（blob のみ 29 個） |
| recovery（`dd` と `adb` のあるシェル） | — | — | **同梱なし。自分で用意** |

出典: `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/release/SHA256SUMS`, `docs/INSTALL.md` L41-L49

### 4-2. ゼロから（純正端末）— `INSTALL-FROM-ZERO.md`

**(a) `dd` のあるシェルを得る**（優先順）

1. `fastboot boot twrp.img` — RAM から起動、フラッシュ無変更（`docs/INSTALL-FROM-ZERO.md` L44-L55）
2. それが拒否されるなら `fastboot flash recovery_a twrp.img` — **`recovery_a` を上書きする**（同 L57-L68）

**【矛盾】手元の記録では (a) は通らない。** `04-abl-rpmb-unlock-ja.md` §9-1「联想の abl は `fastboot boot` に対応していない」、`TB710FU-統合ドキュメント.md` §7 の表「`fastboot boot` は stock イメージでは使えない（`FAILED (Status read failed (No such device))`）」、実機で `unknown command`。→ **手元では (b) か、後述の「Android root から直接 dd」を選ぶべき**。

**(b) 純正側を先にバックアップ**（これを飛ばすと後悔する）

```sh
mkdir -p /sdcard/stock
for p in boot_a vendor_boot_a dtbo_a vbmeta_a vbmeta_system_a persist modem \
         fsg fsc abl xbl_a xbl_config_a; do
    [ -b /dev/block/by-name/$p ] && dd if=/dev/block/by-name/$p of=/sdcard/stock/$p.img
done
sgdisk --backup=/sdcard/stock/gpt-stock.bin /dev/sda
sync
# PC 側: adb pull /sdcard/stock ./stock-backup
```

`persist` と `modem`/`fsg` は**個体校正データ**で、失うと最も後悔する（`docs/INSTALL-FROM-ZERO.md` L76-L100）。

### 4-3. パーティション（ここが唯一「戻せない」工程）

前提: **UFS は 4096 バイト論理セクタ**、`/dev/sda` は 61,390,848 セクタ（234.2 GiB）、**`sgdisk` は長オプションのみ**（`--new=`、`-n` 不可）。

| # | 名前 | 内容 | サイズ |
|---|---|---|---|
| 14 | `linboot` | U-Boot が固定オフセットで読む raw スロット | **1 GiB 固定**（262,144 セクタ） |
| 15 | `linsys` | Linux rootfs（ext4） | 任意（同梱イメージは展開後 5.1 GiB、著者らは 128 GiB） |
| 16 | `userdata` | Android | 残り全部 |

**数値表（256 GB 個体）**: `linboot` はセクタ **5,105,064** から（純正 1〜13 番の直後）。

| `linsys` | first | last | `userdata` | first | last |
|---|---|---|---|---|---|
| 32 GiB | 5,367,208 | 13,725,815 | 181.8 GiB | 13,725,816 | 61,390,842 |
| 64 GiB | 5,367,208 | 22,144,423 | 149.7 GiB | 22,144,424 | 61,390,842 |
| **128 GiB**（著者採用） | 5,367,208 | 38,921,639 | 85.7 GiB | 38,921,640 | 61,390,842 |
| 192 GiB | 5,367,208 | 55,698,855 | 21.7 GiB | 55,698,856 | 61,390,842 |

- 端数を詰めない理由: **バックアップ GPT が最後の数セクタ**にあるため、著者らは末尾 6 セクタ手前で止める（`docs/INSTALL.md` L99-L106）。
- **`userdata` は Android 自身の type GUID を維持**（本機は `1B81E7E6-F50D-419B-A739-2AEEF8DA3335`）。変えると Android がフォーマットを拒否する（`docs/INSTALL.md` L156-L167）。

**【重要】手元でこの手順をそのまま使うと Android の `/data` が消える。** 根拠: `tools/make-linsys-gpt.py` の assert が「旧 14 番 = **`userdata`** [5105064..44613631] / 旧 15 番 = `linroot`」と書いており、著者らの盤では **14 番が元の userdata** だった。手元の純正レイアウトでは 14 番がそのまま `userdata` である可能性が高く、`sgdisk --delete=14` は**そのまま Android データ削除**になる【推測だが根拠は強い。必ず自分の `sgdisk --print` で確認】。

コマンド（128 GiB の例、`docs/INSTALL.md` L135-L149）:

```sh
sgdisk --print /dev/sda                       # userdata の type GUID を控える
sgdisk --backup=/tmp/gpt-before.bin /dev/sda  # 命綱

sgdisk --delete=14 --delete=15 /dev/sda       # ← ここで消える
sgdisk --new=14:5105064:5367207   --change-name=14:linboot  --typecode=14:8300 /dev/sda
sgdisk --new=15:5367208:38921639  --change-name=15:linsys   --typecode=15:8300 /dev/sda
sgdisk --new=16:38921640:61390842 --change-name=16:userdata --typecode=16:1B81E7E6-F50D-419B-A739-2AEEF8DA3335 /dev/sda
sgdisk --verify /dev/sda

# カーネルの見え方を「パーティションごとに」更新（partx -u の一括は禁止）
partx -d --nr 14 /dev/sda; partx -a --nr 14 /dev/sda; partx -a --nr 16 /dev/sda
grep -E 'sda1[4-6]' /proc/partitions
```

失敗時の戻し: `sgdisk --load-backup=/tmp/gpt-before.bin /dev/sda`。

別解として `tools/make-linsys-gpt.py`（ヘッダ＋両 GPT コピーを自前で書き、CRC も自己検査、`dd` 可能な blob を吐く）がある。ただし**著者の盤に合わせた assert が入っておりそのままでは通らない**（前述）。

### 4-4. ブートチェーンを書く

```sh
# 1) U-Boot → boot_b（boot_a は純正 Android のまま。絶対に触らない）
dd if=/dev/block/by-name/boot_b of=/tmp/boot_b-backup.img
dd if=boot_b-linboot-v3.img of=/dev/block/by-name/boot_b bs=4096 conv=fsync

# 2) kernel + initramfs + DTB → linboot
dd if=linboot-20261006.img of=/dev/block/by-name/linboot bs=4096 conv=fsync
sync

# 3) 読み戻して一致確認（32 MiB = 8192 ブロック）
dd if=/dev/block/by-name/linboot bs=4096 count=8192 of=/tmp/lb.img
md5sum /tmp/lb.img linboot-20261006.img
```

### 4-5. rootfs（A: 同梱 / B: 他ディストロ）

**A — 同梱の Ubuntu 26.04.1 + Plasma 6**

```sh
mkfs.ext4 -L linsys -m 1 /dev/block/by-name/linsys     # GPT 名 と ラベル の両方が効く
mkdir -p /mnt/linsys && mount /dev/block/by-name/linsys /mnt/linsys
cd /mnt/linsys
zstd -dc tb710fu-rootfs-20261006.tar.zst | tar --xattrs --numeric-owner -xpf -
sync
md5sum -c --quiet tb710fu-rootfs-20261006.manifest.md5   # 75,175 ファイル
umount /mnt/linsys
dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1
sync && reboot     # 冷起動: 電源 15 秒長押し → 投入
```

- **`--xattrs` は必須**。無いと `ping` / `passwd` 等のファイルケイパビリティが落ちる。
- 展開後 **約 5.1 GiB / 75,175 ファイル**。

**B — 他のディストロ**（initramfs の要求は 3 つだけ）

```sh
tar --xattrs --numeric-owner -xpf my-distro-rootfs.tar -C /mnt/linsys
tar xzf board/board-root.tgz   -C /mnt/linsys
tar xzf firmware/tb710fu-firmware-20261005.tar.gz -C /mnt/linsys
# chroot か初回起動後:
depmod -a 7.2.0-gcf72cbb39da8-dirty
systemctl daemon-reload
systemctl enable tb-panel-cycle tb-touch-rebind tb-console-quiet tb-wifi tb-timesync tb-firstboot
```

要求（`docs/INSTALL.md` L256-L272 の表を要約）:

| 要件 | 理由 |
|---|---|
| `/lib/modules/7.2.0-gcf72cbb39da8-dirty/` が `linboot` のカーネルと一致 | でないと Wi-Fi / タッチ / 音声がロードされない |
| `/lib/firmware/` に 29 blob | **GPU FW 欠落 = 黒画面**、タッチ FW 欠落 = デジタイザ死 |
| `/etc/modprobe.d/ath12k-override.conf` | Wi-Fi に**必須**（BDF エントリ名を強制） |
| `/etc/modprobe.d/cfg80211-regdom.conf` | 無いと 5 GHz が passive-scan のみ |
| `99-tb-wifi-unmanaged.conf`, `99-nodns.conf` | `wlp1s0` を NM から外す / NM に `resolv.conf` を空にさせない |
| `/etc/tmpfiles.d/tb-x11.conf` | `/tmp/.X11-unix` を再作成（XWayland 用） |
| `upower.service.d/override.conf` + PipeWire user unit | セッションが **root** で `ConditionUser=!root` に弾かれるため |
| `tb-*` サービス群 | パネルラッチ・タッチ再バインド・コンソール静音・Wi-Fi kick・時刻同期 |

### 4-6. Android へ戻る

```sh
reboot bootloader          # または 電源 15 秒長押し
fastboot set_active a
fastboot erase misc
fastboot reboot            # その後 冷起動
```

Android は初回起動で `userdata` を**再フォーマットする**（＝中身は消える）。Linux 側（`linboot` / `linsys`）は無傷で、`fastboot set_active b` で戻る（`docs/DEPLOY.md` L194-L207）。

### 4-7. 起動しないときの表（`docs/DEPLOY.md` §8 の全量）

| 症状 | 原因 | 対処 |
|---|---|---|
| 何も出ない（U-Boot すら出ない） | `boot_b` の書き込み失敗 | 再書き込み（§4-4）、`md5sum` で確認 |
| U-Boot は動くがカーネルに入らない | DTB 不正 / `linboot` ウィンドウ違い | 前の DTB を戻す: `dd if=<backup> of=/dev/block/by-name/linboot bs=4096 seek=6144 conv=fsync` |
| バックライト点灯・画面真っ暗 | パネルラッチ競合 | 救援コンソール/ssh から `tb-panel-cycle` |
| 文字が出てから真っ黒 | 合成器とコンソールの喧嘩 | `systemctl stop tb-console-quiet.service` |
| しばらく動いてフリーズ | KNOWN-ISSUES §4 | `/sys/fs/pstore` とパネル写真を保全 |
| 救援コンソールだけ出る | `linsys` が ext4 でない / `/etc/os-release` 無し | §4-5 をやり直す（設計上のフォールバック） |

**救援コンソールが生命線**: initramfs 内・USB NCM・rootfs 非依存。しかも `/boot` が `linboot` なので、**PC 側フラッシャ無しでカーネル/DTB を差し替えられる**（`docs/INSTALL.md` L303-L308）。

---

## 5. rootfs / Plasma 6 の中身と初期設定

### 5-1. 中身

| 項目 | 内容 |
|---|---|
| ベース | **Ubuntu 26.04.1 LTS** |
| デスクトップ | **Plasma 6（Wayland）**、SDDM で **root 自動ログイン**、`tty1` に仮想コンソール |
| 入力 | maliit 仮想キーボード（kwin の `InputMethod` 接続済み）、fcitx5 データ同梱、中国語ロケール/翻訳 |
| アプリ | Chromium（ラッパ経由）、VLC、Falkon 系ラッパ |
| 音 | PipeWire（root セッション向け unit を上書き） |
| 電源表示 | upower（system user + `PrivateUsers=no` の override） |
| サイズ | tar.zst 2,043,329,593 B / 展開後 約 5.1 GiB / 75,175 ファイル |
| root パスワード | **`tb710fu`**（文書化されている＝**変更必須**） |

出典: `https://github.com/MeteoricmeteorLL/tb710fu-linux/releases/tag/rootfs-20261006`, `docs/STATUS.md` L40-L45

### 5-2. 板級コンポーネント（`board/board-root.tgz` / `firmware/`）

- **モジュール 30 個**（相対カーネルで再ビルド済み）: `nvt_36xxx.ko`、`ath12k.ko` / `ath12k_wifi7.ko`（TB710FU 専用 CE polling / PS / RX replenish の workaround 入り）、`mac80211.ko`、`mhi.ko`、`pwrseq-qcom-wcn.ko`、`qcom_battmgr.ko`、`apr.ko`、`soundwire-bus.ko`、`snd-soc-aw882xx.ko`、`snd-soc-sc8280xp.ko`、`qdsp6/*`（15 個）ほか。
- **ファーム 29 個**（`firmware/MD5SUMS` で全 md5 を確認できる）:
  - GPU: `qcom/sm8650/xiaoxin/gt/gen70900_{sqe.fw,aqe.fw,zap.mbn}`, `gmu_gen70900.bin`
  - ADSP/CDSP: `adsp.mbn`（34,793,816 B）, `cdsp.mbn`, 各 `_dtb.mbn`, `*r.jsn`/`battmgr.jsn`
  - 映像: `vpu33_4v.mbn`
  - Wi-Fi: `ath12k/WCN7850/hw2.0/{amss,board-2,m3}.bin` + `.stock` / `.community` の比較用コピー
  - BT: `qca/hmtbtfw20.tlv`, `qca/hmtnv20.bin`
  - タッチ: `novatek/novatek_nt36532_fw.bin`（245,760 B）
  - 音声: `aw882xx_acf.bin`（ベンダとバイト一致）, `Lenovo-TB710FU-tplg.bin`（3 パスに複製）
- **重要**: `kernel/Image.gz` には **GPU ファームが内蔵**されている（`CONFIG_EXTRA_FIRMWARE`）。rootfs をマウントする前にパネルを点けるため。→ カーネルバイナリ自体がベンダ blob を含む（ライセンス上の注意が `LICENSE` §4 と `firmware/README.md` にある）。

出典: `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/firmware/MD5SUMS`, `board/README-board-root.md` §3-§4

### 5-3. サービス群（`tb-*`、12 個）

| サービス | 役割 |
|---|---|
| `tb-wifi.service` | rfkill unblock → `iw reg set CN` → `phy0` 待ち（最大 ~110 s）→ wpa_supplicant → `busybox udhcpc -B` → アドレス待ち。**オンデマンド** |
| `tb-wifi-kick.service` | 50 ms 間隔でゲートウェイへ ping（**WCN7850 はホスト TX が無いと RX を渡さない**） |
| `tb-wifi-watchdog.service` | RX カウンタ凍結 / デフォルトルート消失を検知して復旧 |
| `tb-wifi-unblock` / `tb-wifi-regdom` | 起動時の rfkill / 監管域の二重掛け |
| `tb-audio-init.service` | 音声スタック modprobe → カード待ち → TDM ルート + 4×PA 設定（最大 2 回再試行） |
| `tb-touch-rebind.service` | パネル DSI リセット後の SPI 再バインド |
| `tb-panel-cycle.service` | SDDM 前に DRM off/on（ラッチ競合回避、ctypes + libdrm） |
| `tb-console-quiet.service` | `dmesg -n 1`（コンソールと合成器の取り合いを止める） |
| `tb-freeze-watch` / `tb-stress-watch` | フリーズ時の証拠保全（1 Hz カウンタ） |
| `tb-keyd.service` | キーボードイベント守护 |
| `tb-timesync.service` | 時刻同期（1970 年問題の対策） |
| `tb-firstboot.service` | 初回のみ: machine-id / ssh host key / hostname / Wi-Fi 雛形 / **uid 197609 の修復** |

### 5-4. 初期設定（実務）

```sh
# 1) パスワード
passwd

# 2) Wi-Fi（資格情報は「専用ファイル」に置く設計）
cat > /etc/tb-wifi-credentials.conf <<'EOF'
SSID="my-network"
PSK="my-passphrase"
EOF
chmod 600 /etc/tb-wifi-credentials.conf
systemctl start tb-wifi.service      # または wifi-on
wifi-status                          # 状態総覧
```

- 資格情報は**スクリプトに埋めない**。`tb-wifi-up.sh` が `/etc/tb-wifi-credentials.conf` を読んで `/etc/wpa_supplicant-tb.conf` を毎回書き直す（`board/stage-overrides/usr/local/bin/tb-wifi-up.sh` L38-L80）。
- `country=CN` / `iw reg set CN` が前提。**日本の AP で使う場合も regdomain を JP に変えるかは未検証**【推測：`CN` のままだと 5 GHz の一部チャネル/出力規制が日本の電波法と合わない可能性。自分用なら `iw reg set JP` を試す価値あり】。
- DHCP は **`udhcpc -B`（ブロードキャスト応答要求）が必須**。NetworkManager のクライアントでは取れない（`docs/KNOWN-ISSUES.md` L235-L240）。
- **Wi-Fi を常用するなら覚悟が要る**: `ath12k` のロードは「マシンを失う確率を受け入れる」行為と著者が明記（`docs/KNOWN-ISSUES.md` L193-L210）。

### 5-5. 他ディストロを使う場合の「不可」類型（`docs/ROOTFS.md` §3）

| 不可 | 理由 |
|---|---|
| ユーザー名前空間を要するもの（snapd / flatpak / 一部 sandbox） | `CLONE_NEWUSER` が root でも `EPERM` |
| ext4 以外の root（btrfs / f2fs / xfs） | initramfs は `linsys` を ext4 でしか試さない（`tools/patch-init-linsys.py` の小修正で対応可） |
| 32-bit userland | カーネルは arm64 のみ・ベンダの 4 KiB ページ・ファームは 64-bit |

---

## 6. 既知の問題・ハマりどころ（PITFALLS の日本語整理）

`docs/PITFALLS.md` は「現象 → 原因 → 対処」の形で 10 分類 100 項目超。以下は**手元の作業に効く順**に再構成し、要点を圧縮したもの。原文の該当行を併記する。

### 6-1. 【最重要】起動 framebuffer によるサイレントなメモリ破損（KNOWN-ISSUES §1）

| 項目 | 内容 |
|---|---|
| 症状 | 大きいファイルを書くと**内容が化ける**。書いた直後のハッシュと `drop_caches` 後のハッシュが違い、**ディスク上のバイトは正しい**。1〜2 GiB は通ることが多く、**4 GiB はほぼ失敗**、しかも断続的。`gzip`/`zstd`/`tar` が軒並み「壊れてる」と言う |
| 根因 | `0xD5100000` から **25 MiB** が ABL のスプラッシュ framebuffer。カーネルは `__va()` でそこに描く（起動梯子 `tb_mark()`、パネルコンソール `tbfb`、10 秒ごとの緑スクエア `tb_gauge_draw()`、initcall 進捗バー、黒匣子の帯）。黒匣子のリングは `0xB0000000` と `0xD6A00000` に各 1 MiB。**どれも reserved されていない** |
| U-Boot 側の二重バグ | ① `fdt_setprop()` に小端 `u32[4]` をそのまま渡すので DTB（大端）で**バイト反転**し、`0xd5100000` → `0x000010d5`。カーネルは `0x10d5` に 36,865 B を確保し、**本当の 25 MiB は 1 バイトも確保しない**（ログの `framebuffer at 0x1045, 0x9001 bytes` がこれ）。② `no-map` を付けているので、①を直すと `__va()` が fault する（= 長年謎だった **3.019 秒クラッシュ**の形） |
| なぜ「大きいファイルだけ」か | アロケータは高アドレス側 約 5.5 GiB を優先し、**圧力時だけ**低アドレスに降りる。小ファイルは当たらず、大ファイルが当たる |
| 証拠 | 3 GiB の匿名マップを `/proc/self/pagemap` で物理逆引き → 256 ページが `0xD6A00000..0xD6AFFFFF`（黒匣子 B）に着地し**自分のパターンを保持**。`0xD6400000` / `0xD63F8000` / `0xD6870000` の 3 ページが**見ている前で** `00ff00ff` / `000000ff` の画素値に書き換わった。オフセットは `tb_gauge_draw()`（row 1554 × 3200 × 4 = 0xD6400000）と `tb_initcall_bar()` の描画位置に一致 |
| 修法 | DTB に 3 ノードを追加（**`no-map` を付けない** — 描画コードが線形マップに居る必要がある）:<br>`framebuffer@d5100000 { reg = <0x00 0xd5100000 0x00 0x1900000>; };`<br>`tb-blackbox-a@b0000000 { reg = <0x00 0xb0000000 0x00 0x100000>; };`<br>`tb-blackbox-b@d6a00000 { reg = <0x00 0xd6a00000 0x00 0x100000>; };` |
| 適用 | `tools/fix-dtb-fb-reserve.py <in.dtb> <out.dtb>`（既存 DTB を外科手術）/ `tools/patch-dts-fb-reserve.py`（ソース側）。同梱 `linboot` には適用済み |
| U-Boot 側 | ノードが既にあれば U-Boot は何もしない（`fdt_add_subnode` が失敗し、属性書き込みはその `if` の中）。→ **DTB で直せば `boot_b` を触らなくてよい**。根因自体も `tools/patch-uboot-fbreg.py` で修正済み（`cpu_to_fdt32()` で予め反転、`no-map` 削除、2 リング追加） |
| コスト | 7 GiB のうち 27 MiB を恒久的に失う |
| 自衛 | 修正前の DTB なら **2 GiB 超の書き込みは信用するな**。`zstd -t`、`drop_caches` を挟んで 2 回ハッシュ |

確認コマンド:

```sh
dmesg | grep 'reserved mem.*framebuffer'   # → ... map non-reusable framebuffer@d5100000
grep -A1 'd5100000' /proc/iomem            # → System RAM の中に reserved の子がある
dtc -I dtb -O dts sm8650-lenovo-tb710fu.dtb | grep -A2 'framebuffer@d5100000'
#   reg = <0x00 0xd5100000 0x00 0x1900000>;   ← no-map が無いこと
```

**【推測】手元への含意**: このバグは「mainline 固有」ではなく **「U-Boot が DTB にノードを注入する方式」固有**。手元の 6.1.128 + stock ABL 経路では ABL がフレームバッファを reserved-memory に入れている可能性が高く、同じ症状は出ていない（実機で 4 GiB 書き込みの破損報告が無い）。**移行時に必ず確認する価値がある**。

### 6-2. Wi-Fi（WCN7850 / ath12k）— 「繋がるが使えない」は 4 つの独立バグ

| # | 原因 | 対処 |
|---|---|---|
| 1 | 残留 rfkill ソフトブロック + NM の radio off | まず `nmcli radio all` と `rfkill list`。`iw scan` が通っても上位層が使えるとは限らない |
| 2 | 監管域 `00` | 5 GHz が全部 passive-scan。**モジュールパラメータと起動時の両方**で `CN` |
| 3 | DHCP が**ブロードキャスト応答**を要求 | サーバが「クライアントがまだ持っていないアドレス」へ unicast で返すので OFFER が落ちる。`busybox udhcpc -B` で解決、**NM のクライアントでは不可** |
| 4 | DHCP スクリプトが `$subnet` を使う（busybox は `$mask`） | アドレスが `…/` で追加され**静かに失敗**。「リース取得」なのにアドレスが無いときは**スクリプトの変数名**を先に見る |

さらに:

| 事象 | 内容 |
|---|---|
| **ホストが送らないと RX が来ない** | 実測で単調: 無送信で RTT ≈190 ms、20/s で ≈92 ms、100/s で ≈44 ms（パケットロスは速度と共に増える）。**MMIO/config 読みでは効かない**、無線区間に本物のフレームが必要 → `tb-wifi-kick.service` が 50 ms 間隔で ping |
| 古い BA workaround が逆効果だった | `unable to perform ampdu action 0 … ret -95` が毎秒。**受け入れると** RX が正常化（パケットロス 0 %、スループット 2〜3 倍）。`options ath12k tb_rx_ampdu=1`（hw 登録時に読むので**モジュール再ロード必須**） |
| 監視モードは自分の TX しか見えない | このチップの RX は `mon0` に出ない → QoS 判定は**見える TX のフレーム制御バイト**で行う |
| ファームが決めていることはホストから変えられない | 送出フレームは非 QoS。ホスト側で QoS を強制すると 4-way handshake が壊れる。**機制を記録して深入りしない** |
| ウォッチドッグは「正しいもの」を見る | 死は **RX カウンタの凍結**（`tb_poll_rx`）+ `wmi command … timeout` / `failed to transmit frame`。**ping 不通で判定してはいけない**（混雑した学内ネットワークは ping も落とす）。第二の静かな死は「L2 接続・アドレスあり・**デフォルトルート無し**」→ ルート検査 + `udhcpc -B` 再実行 |
| 攻めた polling はマシンを道連れにする | 2 ms / 1024 でボードが死んだ（journal が最後の poll 行で止まり panic 無し）。**既定の 20 ms / 64 が既に最速** |
| 悪い BDF は綺麗に失敗せず、戻らない | `qmi failed to load bdf file … -110` → `failed to send QMI message … -5`。**ファイルを戻してドライバ再ロードでも復旧しない**、チップリセットのみ。**実験 1 回 = 再起動 1 回**と覚悟する |
| 拡張子を信じる前に先頭 4 バイト | `bdwlan.e01` は 32-bit ARM **ELF** だった。Qualcomm は BDF を ELF の殻に入れており、コンテナが欲しいのは**ELF 全体**（`.data` セクションではない） |
| `.orig` バックアップは回退点ではない | `ath12k_wifi7.ko.orig` を戻すと `Unknown hardware version … 0xf` で probe 失敗（そのモジュールも改変済みだった）。信頼できる回退点は**ソースから再ビルドして md5 が実稼働と一致するもの** |
| スループットの数字には同じ経路の対照が要る | ミラーが単接続 ~1 MB/s に制限していた（PC で同じ経路でも同じ値）→「Wi-Fi が 1 MB/s」は誤り。さらにこのネットワークは client-to-client TCP を遮断（握手 OK・最初のデータで RST）→ **片方向 UDP カウンタ**で測る |
| 重い RX は NIC を潰す | 4 並列（2〜3 MB/s）でチップが落ちた。段階的に上げる。**リセットが必要になり得る** |
| チップの boot ROM が起動しないことがある | `MHISTATUS` が `0xff04`（EE=0xF、READY 不来）、BHI ACK が `-EIO`〜無応答。**MHI READY 再試行パッチ + 冷起動**が workaround |

**運用**: `wifi-on` / `wifi-status` / `systemctl start tb-wifi.service`。`wifi-off` は blacklist を書いて次回起動で読み込ませない。

### 6-3. オーディオ — 経路は通った、音質が破綻

| 事実 | 内容 |
|---|---|
| 通っているもの | ADSP/CDSP FW、WCD939x codec、AW882xx×4 の probe、`Lenovo-TB710FU-tplg.bin` のロード、SoundWire/LPASS（`snd-soc-sc8280xp`, `q6apm/q6afe/q6asm`）、カード enum、`aplay` で**実際に音が出る**、Bluetooth ヘッドホンは動作 |
| 破綻 | **どの音量でも耳障り・爆音・クリップ**。4 ch 経路の**TDM スロットマッピングかゲイン段**の誤りの音 |
| 第一容疑 | **ACF パラメータがベンダのバス記述のまま**。アンプの受信機は ACF で MSB-justified / 32-bit / 64 fs（Android の TDM に合わせる）に設定されるが、ドライバは start 前に Philips I2S / 16-bit / 32 fs を強制する。**その 1 書き込みが「音が出た」理由**だが、ACF の係数・ゲイン・DSP 設定は別フォーマット前提で導出されている |
| 第二・第三 | アンプ毎ゲインとチャネルマッピング（`sound-channel` / `aw-re-*`、DTS の `aw882xx@3x` 4 ノード）、codec 側スピーカゲイン段 |
| 未測定 | `tinymix`/`amixer` 掃引も、アナログ出力の録音も**やっていない**。→ **まず測れ**（アンプは `reg` / `rw` の sysfs を持つので**再ビルド無しで掃ける**） |
| 罠（PITFALLS §6） | 「レジスタがベンダと 100 % 一致」でも動かない（**ベンダの設定はベンダのバスを記述している**）。110 レジスタ一致で無音だった。**チップが PLL をロックできるのは最大のミスリード**（ビットクロックは合ってもフレーム構造が合わない）。→ 疑うべきは**バスの物理形式**（mode / bit width / BCLK 比 / WS 極性 / スロットマップ） |
| tplg の罠 | ベンダ tplg の widget 名（`SEC RX0 TDM0 Playback`）が mainline の LPASS ポート名（`Secondary TDM0 Playback`）と一致せず `Failed to add route` / `-19` でカードが上がらない → **名前をその場で書き換える**（フィールドに余裕がある）。別 ABI 向け tplg は PCM caps が**全部ゼロ**で読まれ、**毎回 `aplay` が `-22`**・カーネルログ無し → `offsetof` プローブでレイアウト確認 |
| ADSP FW は製品サブセット | トポロジが FW に無い module id を参照すると `GRAPH_OPEN` が status 1 だけで失敗 → グラフを 1 モジュールに削って `PARAM_ID_*` SET_CFG プローブ（0=受諾 / 3=非対応）で FW の知識を逆算 |
| QRTR の競合 | `qrtr_smd` が udev で ADSP の announce **後**にロードされ、announce が失われて PDR が `audio_pd` を見ず `q6apm` が probe しない → **`modules-load.d` に入れて先に上げる** |
| ポート座標は FW が検証 | 二次 TDM ポートの `sd_line_idx` は **1**（0 は拒否）。classic I2S モジュールは classic 形式のみ（`S16_LE`/2ch は起動、`S32_LE`/4ch 強制は不可）。**mainline には 4 スロット TDM の表現が無い** |
| 検証はドライバ層で | `aplay` の戻り値 0 は無意味。`/proc/asound/card0/pcm0p/sub0/status` の `state: RUNNING` と `delay` の進行、dmesg の xrun/underrun を見る |

### 6-4. 画面・タッチ

| 罠 | 内容 |
|---|---|
| DSC は PPS が先 | エンコーダ設定**前**に 128 バイト PPS（0x9E）を両 DSI host へ LP モードで送る。送らないと設定がどれだけ正しくても**真っ黒** |
| `0x11` / `0x29` は引数無し | 「short write + パラメータ 1 個」形式では効かない |
| DSI link clock は 1.198 Gbps/lane 固定 | リフレッシュレートを変えるなら **vertical porch** を動かす（クロックは触らない） |
| Novatek は温間 init で失敗 | **VCI レールを完全に落としてから**初期化しないとパネルが無反応 |
| 実行時に DSC/PLL/PHY レジスタを読むと**即死** | SError で回復不能。設定はカーネルログから読む |
| **GPIO 74 は reserved 必須** | 読むとバスがロックし**マシン全体が凍る** → `gpio-reserved-ranges = <32 8>, <74 1>` |
| DTS の `width` は実 stride と一致必須 | 3200 ピクセル面板に `width = 640` で「画面乱れ」ではなく**斜め縞** |
| タッチ IRQ が PDC に飲まれる | upstream `sm8650.dtsi` が `tlmm` に `wakeup-parent = <&pdc>` を持ち、タッチ GPIO が PDC マップ内 → pinctrl が `skip_wake_irqs` にして `set_type`/`unmask` が即 return、**tlmm の IRQ レジスタが一度も書かれない**。本板の PDC は配達しないので何も動かない。修法: `&tlmm` に `/delete-property/ wakeup-parent;`（本移植はシステムサスペンドが無いので PDC の wake 能力は不要） |
| ベンダドライバはトリガ型をハードコード | `IRQ_TYPE_EDGE_RISING`。DT のフラグは使われない |
| **DSI エラー回復がタッチ FW を静かに殺す** | 画面とデジタイザは同一 DDIC。DSI host がリセット/PHY 再 enable するとタッチ FW が**ログ無しで死ぬ**（`nvt_check_fw_status failed` / "FW info is broken"）→ **5 秒毎に監視して失連なら FW を再書き込み（約 250 ms）**する health workgroup |
| ベンダの ESD 保護は有効化するな | `NVT_TOUCH_ESD_PROTECT` は「IRQ のアイドル時間」で発火するので、**触っていない画面で永久に再書き込み**する |
| `rmmod` + `insmod` で IRQ が disabled のまま | `remove()` が自分の platform device を unregister していないため 2 回目の probe が `-EBUSY`、エラー経路が「たった今 request した IRQ」を disabled で残す。→ `remove()` で unregister する |
| 自動ロードは modalias | デバイスの modalias は `spi:NVT-ts-spi` で `of:` alias に一致しない → `spi_device_id` テーブルを足す |

### 6-5. 不安定さ（GPU / パネル / ランダム再起動）

| 項目 | 内容 |
|---|---|
| GPU GMU fence timeout（**修正済み**） | `a6xx_gpu.c` が `fenced register write` を出し `GMU_AHB_FENCE_STATUS` を 2 ms ポーリング。IFPC（inter-frame power collapse）遷移が失敗すると fence が落ちず**静かにフリーズ**。根因: チップ id `0x43051401`（"C520v2", Adreno 750 / gen70900）に `ADRENO_QUIRK_IFPC` と `a750_ifpc_reglist` が付いていたが**このシリコンは従わない**。同梱カーネルは両方削除し GMU は `GMU_IDLE_STATE_ACTIVE` のまま（`Image.gz-noifpc` / `linboot-noifpc.img`） |
| パネルラッチ競合（回避済み） | バックライト点灯・画面無し。**本物の DRM off/on** をセッション前に 1 回 → `tb-panel-cycle.service`（`/usr/local/bin/tb-panel-cycle`, ctypes + libdrm） |
| 四層の「黒画面」チェック | ① `/lib/firmware/qcom/sm8650/xiaoxin/gt/` の GPU FW（`gen70900_*`, `gmu_gen70900.bin`）② パネルラッチ（`tb-panel-cycle`）③ セッションが実際に active か（`loginctl show-session`）④ fb が blank か（`/sys/class/graphics/fb0/blank`） |
| コンソールと合成器の喧嘩 | `console=tbfb` + `loglevel=8` でカーネルログが framebuffer に描かれ、合成器と表示パイプラインを奪い合う → `tb-console-quiet.service` が `dmesg -n 1`。**デバッグ時はこのサービスを止めるとログが画面に戻る** |
| **未解決** | 4.1 で説明できないランダム再起動。カーネルは起動梯子と黒匣子（＝同時に §1 の原因）で前回の最後の行をパネルに描く。`/sys/fs/pstore`（ramoops at `0xac300000`）に console 末尾が残る。**遭遇したら pstore とパネル写真を保全してから再起動** |

### 6-6. サスペンド / センサー / カメラ / ペン / 充電 / バッテリー（未着手領域）

| 項目 | 状態 | 実務的な意味 |
|---|---|---|
| **サスペンド/レジューム** | ❓ **一度も試していない** | タブレットの「閉じて開く」ができない。期待値として「パネルラッチと GMU 電源状態が容疑者」と著者。→ **常用機にするなら最優先で潰すべき項目**（【推測】`wakeup-parent` を消している＝PDC 経由の wake が使えない設計なので、サスペンド導入時に PDC を戻す作業が要る） |
| センサー（加速度/ジャイロ/ALS） | ❌ DTS で未 enable | 画面回転も自動輝度も無し。ハードは載っているので**DTS 作業** |
| カメラ | ❌ bring-up 無し | 期待しない |
| ペン | ❓ 未試 | NT36532 の DDIC 統合なので、タッチが動く以上**ハード的には望みがある**【推測】 |
| 充電 | ⚠️ 充電はする（電流/健康度の報告は未検証） | 給電しながらの常用は bring-up 中ずっと実施済み＝実績あり |
| バッテリー表示 | ⚠️ upower で出る（root セッション向け override が必要） | 無いとアイコンが空 |
| 温度 | ❓ DTB にサーマルパッチはあるが持続負荷で未検証 | 連続ビルド等は自己責任 |
| セルラー/GNSS | ➖ 本機に無い | — |

### 6-7. fastboot / ABL の制約（手元文書との突き合わせが必須）

| 制約 | 出典 | 手元での意味 |
|---|---|---|
| **`fastboot boot` 非対応**（`unknown command`） | `04-abl-rpmb-unlock-ja.md` §9-1、`TB710FU-統合ドキュメント.md` §7 | リポジトリの「(a) `fastboot boot twrp.img`」は**使えない可能性が高い**。TWRP を `recovery_a` に焼くか、Android root から `dd` |
| **`recovery_a` を純正以外にすると slot A が起動しない**事象が記録されている | `TB710FU-統合ドキュメント.md` §10-1（`vbmeta_a` の `recovery` ハッシュ記述子が原因と推定） | リポジトリは「TWRP を `recovery_a` に置いたまま Android も起動している」前提で書かれている →【矛盾】手元では**`recovery_a` を触らない経路**が安全 |
| `boot_b` を触った後の温かい `fastboot reboot` は失敗 | `docs/BUILD-UBOOT.md` L105-L107 | **必ず冷起動**（電源 15 秒） |
| `bootonce-bootloader`（misc BCB）を消さないと fastboot ループ | `docs/PITFALLS.md` L105-L108 | `misc` のゼロ埋めはこのため |
| `diag` ビルドは起動しない（前任クラッシュの PC/FAR/ESR を IMEM から出してウォッチドッグに餌をやり続ける） | `docs/BUILD-UBOOT.md` L123-L125 | **「板が死んだ」と見分けが付かない**。焼くな |
| スロット B は Android の試験田にならない（Virtual A/B で `_b` の extent が空 → `DM_DEV_STATUS failed` → panic） | `TB710FU-統合ドキュメント.md` §7 | **Linux なら事情が異なる**（自前 initramfs は `linsys` を見るだけ）。ただし Android を B で起動する実験は無意味 |
| 失敗したら即復旧（リトライ 6 回を使い切ると `unbootable` → 救援 fastboot → EDL） | `TB710FU-統合ドキュメント.md` §7 | 実験の規律 |
| EDL は何度でも使える（`boot_a` = LUN4 / sector 112006 / 24,576 セクタ / 4096 B） | 同上 | 最後の命綱 |

### 6-8. rootfs パッケージング（uid 197609 事件）

| 項目 | 内容 |
|---|---|
| 症状 | Wayland セッションは正常、GPU も正常なのに **X11 アプリが全部死ぬ**（`couldn't open display`）。`kwin_wayland_wrapper: Failed to create Xwayland connection sockets` |
| 根因 | `/tmp/.X11-unix` が無い。作るのは `systemd-tmpfiles` だが、**`/` と配下 70 パスの所有者が uid 197609**（Windows で staging した痕跡）で、systemd が `Detected unsafe path transition / (owned by 197609) → /var (owned by root)` として**全 tmpfiles エントリを静かに捨てる**。`/var/run/utmp` も作られず sddm が `Failed to write utmpx` |
| なぜ厄介か | **自分で tmpfiles 設定を追加しても同じ理由で捨てられる**（過去の「修正」が無効だった理由） |
| 修法（稼働系） | `chown 0:0 /` → `find / -xdev \( -uid 197609 -o -gid 197609 \) -exec chown 0:0 {} +` → `systemd-tmpfiles --create` → `mkdir -p -m 1777 /tmp/.X11-unix /tmp/.ICE-unix` → `systemctl restart sddm` |
| 恒久対策 | `scripts/make-release-rootfs.sh` が梱包前に所有権を正規化し、通らなければ tar を書かずに失敗する。`tb-firstboot.sh` も初回に同じ修復をする（＝2026-10-06 以前のイメージは自己治癒する） |
| 検査 | `zstd -dc *.tar.zst \| tar -tv --numeric-owner \| head -3`（`./` が 0/0 か）/ `stat -c '%u:%g %n' /` |
| 教訓 | **uid/gid もペイロードの一部**。systemd 管理下のものが「静かに何もしない」ときは、まずログで `unsafe path transition` を探す |

### 6-9. カーネルビルドの 3 つ組（静かに間違ったカーネルを作る罠）

1. **`CONFIG_ARCH_QCOM` が誤って off** → `depends on ARCH_QCOM` の約 300 シンボルが Kconfig から**不可視**になり、`olddefconfig` が「未設定」コメントごと削除。症状は「**モジュールは板上で動いているのに、ツリーでその CONFIG を grep できない**」。
2. **`make olddefconfig` に `ARCH=arm64` を付け忘れ** → ホストの Kconfig で解釈され、ARM64 専用シンボルが消え、コンパイラ記述がホスト gcc に書き換わる。
3. **`make modules` 単独は必ず modpost で落ちる**（大量の `undefined!`）。modpost は完全なパスの vmlinux シンボル表を要する → **`Image.gz modules` を 1 コマンドで**。

補助:

- **`/proc/config.gz` が唯一の権威**（`IKCONFIG=y` のとき）。リポジトリの config はスナップショット。
- **増分ビルドは古い `.o` を残す**。config を切っても `.o` は消えない → 手で `rm` して全ビルド。逆方向の罠: 外部ドライバとツリー内ドライバが同じ `compatible` で両方登録され `already registered`。
- `make Image` が「今の作業と無関係な理由」で失敗し `make modules` は通ることがある（表示ドライバのリンクエラーが `vmlinux` を止め、音声作業は古い `Image` で続けられた）。
- U-Boot 側は **`ARCH=arm`（`arm64` ではない）**。U-Boot に `arch/arm64` は無く、`CONFIG_ARM64=y` で AArch64 ELF を吐く。`ARCH=arm64` は `arch/arm64/Makefile: No such file or directory`。

### 6-10. 計測・運用の習慣（地味に効く）

- **推測を数字に変える**: カウンタ（ticks / rx / max_gap / slow）で「ドライバが貯めていない」ことを示し、同一 SSID の第 2 STA（GW まで 3 ms、タブレットまで 223 ms）でネットワーク側を 5 分で除外。
- **カーネルタイムスタンプを使い、tmpfs に書く**: `tcpdump -tt` か `-w` → `-r`。遅い（当時は壊れていた）FS に書くと「8 個ずつ固まって見える」錯覚が作られる。`/dev/shm` で測れ。
- **`pkill -f <script>` はスクリプト自身を殺す**（自分のコマンドラインに一致）。kill はスクリプトの外に置く。
- **Python は `-u`**。でないと走っている間ファイルが 0 バイトのまま。
- **板上の長いコマンドは `setsid … &` + マーカーファイル**。コンソールが切れると SIGHUP で死ぬ。
- **起動直後に `dmesg` をスナップショット**。おしゃべりなドライバは毎分数百 KB 出し、6 分でリングバッファから初期の証拠が消える。
- **Git Bash は `/tmp/x` を Windows パスに書き換える**（`MSYS2_ARG_CONV_EXCL='*'` か `//tmp/x`）。**PowerShell は BOM 無し UTF-8 を GBK と読む**ことがあり、非 ASCII 正則が永久に一致しない。**PowerShell は WSL の終了コードを飲む**ので、ビルド成否はログの `error:` を grep して判定。
- **Windows に受信 RNDIS ドライバは無い** → デバッグリンクは **CDC-NCM**（本移植がそう）、gadget に固定シリアルを付けてホスト側のアダプタ同一性を安定させる。
- **電力**: 100 mA の USB 口は無人起動を支えられない。起動+パネル+Wi-Fi の突入電流で電圧が崩れ、**ログ無しで途中停止**する。PC 側からは `Get-PnpDevice -PresentOnly -Status Error` に `USB\VID_0000&PID_0002` が出れば「USB コントローラは生きているが enum/起動が終わっていない」。
- **経験則**: 「ハングを疑うときは、まず給電と journal を見る」— 自分たちの「Wi-Fi クラッシュ」の 1 回は**きれいな再起動**で、1 回の「死亡」は**電源断**だった。

### 6-11. rollback index / AVB について（リポジトリには記述が無い＝重要）

| 論点 | このリポジトリの扱い | 手元知識との関係 |
|---|---|---|
| AVB 検証 | **一切触らない**。`vbmeta*` を書かない、AVB フッターを付けない | 手元の「フッター付きは拒否／無しは通る」と整合。テストキー署名も不要 |
| rollback index | **記述なし・操作なし** | 手元の「床は `boot`=2025-01-05 / `vbmeta_system`=2026-06-05、fastboot から読めない、ダウングレード経路は未検証」という論点は、**この経路では発生しない**【推測】 |
| 将来のリスク | 純正 OTA でテストキーの穴が閉じても、この方式は**アンロック状態＋vbmeta 不変**に依存するので影響を受けにくい【推測】 | ただし**unlock 状態そのもの**が前提なので、将来 ABL が「unlocked では Linux を起動させない」方向に変わると詰む（現実味は低い） |
| 注意 | リポジトリは unlock 手順を**意図的に持たない**（`b9cf767f17`）。unlock 済みでない端末では**この文書だけでは何もできない** | 手元は unlock 済みなので問題なし |

---

## 7. 手元プロジェクトへの影響（何を捨て、何を使うか）

### 7-1. 手元の現状（再確認）

| 項目 | 状態 |
|---|---|
| 端末 | TB710FU / SM8650Q（6 コア）/ `topaz_prc_wifi` / ROW ROM（A16, `ZUI_17.5.04.070_260621`） |
| ブートローダ | **unlocked（orange）**、`flash_lock:no`、slot A 運用、`slot-unbootable:b:yes` |
| カーネル | 自ビルド **6.1.128**（GKI 互換・kABI 退避パッチ・ABI ゲート PASS）+ Droidspaces 稼働 |
| mainline | **未着手**。`sm8650-lenovo-topaz.dts` を 767 行まで自作。GRUB + ESP（`BOOTAA64.EFI` + `QCOMRAMP.EFI`）方式を検討中 |
| バックアップ | `~/tb710fu-work/kernel-backup/boot-stock-latest.img`（生命線）、ロールバック 2 回実証 |

### 7-2. このリポジトリが「答え」として差し出すもの

| 手元の課題 | リポジトリ側の答え | 使うべきか |
|---|---|---|
| **ABL から mainline をどう起動するか** | **U-Boot を `boot_b` に置き、`linboot` の 3 ウィンドウから memboot**。GRUB/ESP 不要 | ★**最優先で採用**。GRUB+ESP は「ABL 直ブートが失敗する」前提の回避策だが、このリポジトリは **ABL → U-Boot の経路を実証済み**で、しかも `recovery_a` も `super` も要らない |
| 自作 DTS（767 行） | `kernel/sources/.../sm8650-lenovo-tb710fu.dts`（31,023 B）＋ `TB710FU-full-tree.diff`（49 ファイル） | ★**自作を続けるより、彼らの DTS を土台に差分を当てる方が圧倒的に速い**。特に reserved-memory・thermal・`gpio-reserved-ranges`・`/delete-property/ wakeup-parent`・`width` の知見は金銭価値がある |
| パネルドライバ | `panel-novatek-nt36532-wqhd.c` + `panel-nt36532-wqhd-dual-dsi-dsc.c` | ★採用（自作不要） |
| タッチ | `NT36XXX_SPI/`（out-of-tree, 285 KB） | ★採用（ESD 保護 OFF・health workgroup・`spi_device_id` まで込み） |
| レギュレータ / アンプ | `aw3750x.c`, `aw882xx/` | ★採用 |
| ファーム収集 | `firmware/` 29 blob（md5 付き）+ README | ★採用（SpendyYT 由来。**ライセンスは無許諾**なので再配布しない） |
| 音が歪む / Wi-Fi が遅い | 症状と容疑者の整理、sysfs からの掃引手段 | 参考（**未解決**を「解決済み」と誤解しないこと） |
| 大ファイル破損 | reserved-memory 3 ノード + `fix-dtb-fb-reserve.py` | ★**必ず引き継ぐ**（自分で DTS を書くなら特に） |
| 初期 rootfs | Ubuntu 26.04.1 + Plasma 6（2.0 GB） | 動く土台として採用。常用なら Arch/Debian に置換も可 |

### 7-3. 捨てる／不要になるもの

| 捨てる対象 | 理由 |
|---|---|
| **GRUB + ESP 方式の検討** | U-Boot 経由が実証済み。ESP を置く場所（`recovery_a` 不可、`super`/`userdata` しかない）という制約も回避できる |
| 自作 DTS の全面維持 | 彼らの DTS と diff が正解。自分の 767 行は**照合用**に残す（差分検出のため） |
| ファームの自力収集 | 29 blob が md5 付きで揃っている |
| 「AVB をどう突破するか」の検討 | この経路では vbmeta を触らない。フッターも付けない |
| 「recovery を焼かないと Linux が入らない」前提 | 現行方式は `linboot`/`linsys` の新規パーティションだけで完結 |
| **`fastboot boot twrp.img` 前提の手順** | 本機の ABL は非対応（`unknown command`） |

### 7-4. 移行する価値の評価

| 観点 | 6.1.128 + Droidspaces（現状） | mainline 7.2 + Plasma 6（本リポジトリ） |
|---|---|---|
| ネイティブ Linux | ❌（Android 上のコンテナ） | ✅（真の Linux。systemd/Plasma/GPU 直） |
| Android の温存 | ✅（そのまま） | ✅（`boot_a` に残る。**ただし `userdata` は縮小・再フォーマット**） |
| デスクトップ | 限定的（VNC/ターミナル） | ✅ Plasma 6 Wayland、120 FPS |
| サスペンド | Android 側が担当（画面消灯） | ❌ **未実装** |
| Wi-Fi | Android のドライバ（安定・速い） | ⚠️ 遅い・**クラッシュ危険** |
| 音 | Android（正常） | ⚠️ **歪む** |
| ペン/センサー/カメラ | Android（正常） | ❌/❓ |
| 可逆性 | 高い（boot_a を差し替えるだけ） | **GPT 変更が不可逆に近い**（`userdata` 消去） |
| 手間 | 済んでいる | 半日〜1 日 + 失敗時の復旧リスク |

**結論**【推測を含む】:
- **「Linux タブレットを本当に使いたい」なら移行する価値は高い**。特に、これまで詰まっていた「ABL から mainline を起動する」問題に対する**実証済みの答え**が出たことが最大の価値。GRUB+ESP の設計検討はここで終了してよい。
- **「Android + Droidspaces で足りている」なら急ぐ理由は薄い**。失うもの（サスペンド・音・Wi-Fi 安定性・ペン・センサー・カメラ・`userdata`）が大きく、**daily driver にはまだならない**と著者自身が書いている。
- **折衷案（推奨）**: `userdata` を**小さめに削る**（例: `linsys` 32 GiB）ことで Android 側の容量損失を抑え、**slot A の Android と Droidspaces はそのまま**、slot B に Linux を入れる。Droidspaces のコンテナ rootfs は**事前に tar で退避**（`userdata` 再フォーマットで消えるため）。

### 7-5. リスク表（移行時に実際に踏む順）

| # | リスク | 重さ | 対策 |
|---|---|---|---|
| 1 | **`userdata` 消去**（Android の `/data`、Droidspaces コンテナ、写真等） | 致命的 | 事前に全バックアップ。`linsys` を小さくして損失を最小化 |
| 2 | **GPT 変更は戻せない**（数値を間違えるとパーティション消失） | 致命的 | `sgdisk --backup` を必ず取り、`--verify`、`partx` はパーティション単位 |
| 3 | `boot_b` 書き込み失敗で**何も起動しない** | 高 | 書き込み前に `dd` で `boot_b` をバックアップ、書き込み後に md5 照合、**冷起動** |
| 4 | `recovery_a` 依存（TWRP を焼くと slot A が起動しない事象） | 高 | **`recovery_a` を触らない**。Android の root（KernelSU）から `dd` する |
| 5 | `fastboot boot` 非対応 | 中 | 上記と同じ（recovery 不要経路） |
| 6 | mainline で **Droidspaces が動かない**可能性（`CLONE_NEWUSER=EPERM`） | 中 | 【推測】mainline 側ではコンテナ運用を期待しない。Android 側に残す |
| 7 | Wi-Fi ロードでマシンが落ちる | 中 | `ath12k` はオンデマンド。落ちたら `pstore` とパネル写真を保全 |
| 8 | 音が歪む / サスペンド無し / ペン・センサー無し | 中 | 期待値を下げる。必要なら Android 側を使う |
| 9 | サーマル未検証 | 低 | 連続ビルドは分割 |
| 10 | OTA / 将来のファームで前提が変わる | 低 | OTA を止める（既存方針と一致） |

### 7-6. 「すぐ試す」ための最小リスク経路（推奨）

1. **何も壊さずに読むだけ**（§8-1）: `sgdisk --print`、`fastboot getvar`、既存 14 番の中身確認、`dtc` で同梱 DTB を検査。
2. **ローカルで検証**（§8-2）: `linboot` の 3 ウィンドウ、`boot_b` イメージのヘッダ、DTB の reserved-memory。
3. **バックアップを多重化**（§8-3）: `boot_a` / `boot_b` / `vbmeta*` / GPT / `persist`。**別ディスクにも複製**。
4. **`linsys` を 32 GiB で切る**（Android を 181.8 GiB 残す）。
5. U-Boot + linboot を書き、**まず救援コンソール（USB NCM）だけ確認**（rootfs 無しでもシェルが出る＝ここで止まっても復旧できる）。
6. rootfs を展開 → 初回起動 → `uname -r` / `reserved mem` / `glxinfo` / `aplay -l` / X11 をチェック。
7. 満足できなければ `fastboot set_active a` + `erase misc` で Android に戻る（`linsys` は残る）。

---

## 8. すぐ試せる検証手順（コマンド例）

### 8-1. 読み取り専用（現状把握。何も壊さない）

```sh
# --- fastboot 側 ---
fastboot getvar current-slot
fastboot getvar unlocked
fastboot getvar slot-unbootable:b
fastboot getvar partition-size:boot_b
fastboot getvar partition-size:boot_a

# --- Android（root シェル）側 ---
adb shell su -c 'ls -l /dev/block/by-name/ | grep -E "boot_|linboot|linsys|userdata|misc|vbmeta"'
adb shell su -c 'cat /proc/partitions'                 # 4K セクタの確認
adb shell su -c 'sgdisk --print /dev/block/sda'        # sgdisk が無ければ下記
adb shell su -c 'dd if=/dev/block/sda bs=4096 count=6 2>/dev/null | strings | head'  # GPT の生覗き

# --- 既存 14 番が本当に userdata か（最重要の事前確認）---
adb shell su -c 'blkid /dev/block/by-name/userdata'
adb shell su -c 'cat /proc/device-tree/model'
```

- `sgdisk` が Android に無い場合: `gdisk` の **static arm64 バイナリ**を `/data/local/tmp` に push して `su -c` で実行するのが最短【推測：Debian の `gdisk` パッケージから取り出した static バイナリは bionic でも動くことが多い】。あるいは TWRP の `sgdisk` を使う（ただし §7-5 のリスク 4）。
- **必ず `sgdisk --print` の出力を保存**（数値の正は常にデバイス。`docs/PITFALLS.md` L49-L51「パーティション数値はここで唯一後悔できないもの — 文書から写すな、デバイスから読め」）。

### 8-2. ローカル（PC 側）でできる検査 — ダウンロードは小さいものだけ

```sh
# 1) U-Boot イメージが「Android boot image + gzip ペイロード」か確認
curl -LO https://raw.githubusercontent.com/MeteoricmeteorLL/tb710fu-linux/main/uboot/boot_b-linboot-v3.img
python3 - <<'EOF'
import struct, gzip
d = open('boot_b-linboot-v3.img','rb').read()
ks = struct.unpack('<I', d[8:12])[0]
print('magic      :', d[:8])
print('kernel_size:', ks, 'file:', len(d))
print('gunzips to :', len(gzip.decompress(d[4096:4096+ks])))   # ≒ 1,451,336
EOF
# 期待: magic b'ANDROID!', kernel_size ≈ 609,191, gunzip ≈ 1,451,336

# 2) DTB に reserved-memory の 3 ノードがあるか（修正済み DTB）
curl -LO https://raw.githubusercontent.com/MeteoricmeteorLL/tb710fu-linux/main/kernel/dtb/dtb-20261006-fb-reserve.bin
dtc -I dtb -O dts dtb-20261006-fb-reserve.bin 2>/dev/null | grep -A3 -E 'framebuffer@d5100000|tb-blackbox'
# 期待: reg = <0x00 0xd5100000 0x00 0x1900000>;  かつ no-map が無い

# 3) 修正前 DTB との差分（何が変わったか一目で分かる）
curl -LO https://raw.githubusercontent.com/MeteoricmeteorLL/tb710fu-linux/main/kernel/dtb/dtb-before-fix.bin
for f in dtb-before-fix.bin dtb-20261006-fb-reserve.bin; do
  dtc -I dtb -O dts "$f" 2>/dev/null | grep -A2 'framebuffer@d5100000'
done

# 4) linboot の 3 ウィンドウ（32 MiB。小さいので取得可）
curl -LO https://raw.githubusercontent.com/MeteoricmeteorLL/tb710fu-linux/main/release/linboot-20261006.img
ls -l linboot-20261006.img                       # 33,554,432
python3 - <<'EOF'
d = open('linboot-20261006.img','rb').read()
import gzip, io
k = d[:16*1024*1024].rstrip(b'\0')
print('kernel window: gzip?', k[:2] == b'\x1f\x8b', 'len', len(k), '-> Image', len(gzip.decompress(k)))
print('initrd @16MiB magic:', d[16*1024*1024:16*1024*1024+4])   # TBIRD
print('dtb    @24MiB magic:', d[24*1024*1024:24*1024*1024+4])   # d00dfeed
EOF

# 5) ハッシュ照合
sha256sum boot_b-linboot-v3.img linboot-20261006.img
# 期待: c8465961… / 05744e9a…  （release/SHA256SUMS）
```

### 8-3. 破壊的工程の前後（順序を守る）

```sh
# [0] 命綱: GPT と全パーティションのバックアップ（Android root から）
su -c 'mkdir -p /data/local/tmp/bk && cd /data/local/tmp/bk &&
  for p in boot_a boot_b vbmeta_a vbmeta_b vbmeta_system_a vbmeta_system_b \
           dtbo_a init_boot_a vendor_boot_a persist misc; do
      dd if=/dev/block/by-name/$p of=$p.img; done'
adb pull /data/local/tmp/bk ./bk

# [1] GPT バックアップ（sgdisk）
su -c 'sgdisk --backup=/data/local/tmp/bk/gpt-before.bin /dev/block/sda'
adb pull /data/local/tmp/bk/gpt-before.bin ./bk

# [2] パーティション（数値は必ず自分の --print から。ここでは 32 GiB の例）
#     linboot 5,367,208..13,725,815 / userdata 13,725,816..(last usable)
#     ※ 14 番の userdata を消す = Android データ消去。覚悟を決めてから
su -c 'sgdisk --delete=14 /dev/block/sda'
su -c 'sgdisk --new=14:5105064:5367207 --change-name=14:linboot --typecode=14:8300 /dev/block/sda'
su -c 'sgdisk --new=15:5367208:13725815 --change-name=15:linsys --typecode=15:8300 /dev/block/sda'
su -c 'sgdisk --new=16:13725816:<UD_LAST> --change-name=16:userdata --typecode=16:<元のGUID> /dev/block/sda'
su -c 'sgdisk --verify /dev/block/sda'

# [3] U-Boot → boot_b（boot_a は絶対に触らない）
adb push boot_b-linboot-v3.img /data/local/tmp/
su -c 'dd if=/data/local/tmp/boot_b-linboot-v3.img of=/dev/block/by-name/boot_b bs=4096 conv=fsync; sync'
su -c 'dd if=/dev/block/by-name/boot_b bs=4096 count=150 2>/dev/null | md5sum'   # 614,800B 分を比較

# [4] linboot
adb push linboot-20261006.img /data/local/tmp/
su -c 'dd if=/data/local/tmp/linboot-20261006.img of=/dev/block/by-name/linboot bs=4096 conv=fsync; sync'

# [5] スロット B を active に（misc ゼロだけに頼らない）
adb reboot bootloader
fastboot --set-active=b
fastboot reboot            # → 冷起動（電源 15 秒長押し → 投入）
```

### 8-4. 起動後の受け入れ検査（`docs/ROOTFS.md` §4 のチェックリスト）

```sh
uname -r                                   # 7.2.0-gcf72cbb39da8-dirty
cat /proc/device-tree/model                # Lenovo Xiaoxin Pad Pro GT (TB710FU)
ls /dev/dri/card0 && cat /sys/class/drm/card0-*/status      # connected
lsmod | grep -c nvt_36xxx                  # 1（タッチ）
dmesg | grep -i 'reserved mem.*framebuffer'                 # 修正が効いている
grep -A1 d5100000 /proc/iomem                               # reserved の子がある
eglinfo 2>/dev/null | head                                  # FD750
glxgears -info                                              # XWayland で ~120 FPS
aplay -l                                                    # カードが見える（音は歪む想定）
ip -br link | grep wlp1s0                                   # ~110 秒後に出る
wifi-status                                                 # オンデマンド起動後
```

### 8-5. 失敗時の復旧順（迷わないため）

1. 画面が出ない → 電源 15 秒長押し → 冷起動 → まだ駄目なら **USB NCM の救援コンソール**（`192.168.7.2`、`nc 4444` / `telnet 4445`）に接続。
2. コンソールに入れない → **音量下 + 電源で fastboot 強制進入**（リトライ 6 回を使い切る前に）。
3. fastboot で `set_active a` が通る → Android に戻す（`fastboot set_active a; fastboot erase misc`）。
4. `set_active a` が `Invalid Slot` → **救援 fastboot**。`fastboot reboot bootloader` で再進入して再判定。
5. それでも駄目 → **EDL**（`boot_a` = LUN4 / sector 112006 / 24,576 セクタ / 4096 B）。手元はファイアホースローダ `xbl_s_devprg_ns.melf`（1,573,224 B）を保有済み。

---

## 9. 未取得・要確認

### 9-1. 未取得（意図的 or 存在しない）

| 対象 | 状態 |
|---|---|
| `tb710fu-rootfs-20261006.tar.zst`（2.0 GB） | **未取得**（大きすぎるため。サイズ・sha256・マニフェスト行数は取得済み） |
| `board/board-root.tgz`（42 MB） | **未取得**（中身は `board/README-board-root.md` の棚卸しで全容把握） |
| `firmware/tb710fu-firmware-20261005.tar.gz`（37 MB） | **未取得**（29 ファイルのパス・サイズ・md5 は `MD5SUMS` と README から取得済み） |
| `uboot/u-boot-13r-src-20261006-fbreg.tar.gz`（78 MB） | **未取得** |
| `kernel/Image.gz`（15.5 MB）/ `boot_b-*.img`（615 KB）/ `*.dtb` | **未取得**（サイズとハッシュのみ。§8-2 に取得して検査する手順を記載） |
| `release/linboot-20261006.img`（32 MiB） | **未取得**（§8-2 の手順は未実行） |
| **initramfs の `init` 本体** | **リポジトリに存在しない**。`tools/patch-init-linsys.py` が前提とする `/tmp/acm32/init`（acm31 抽出物）は非同梱。→ **initramfs の中身はブラックボックス**（挙動は docs の記述のみ） |
| `kernel/patches/TB710FU-full-tree.diff` の内容 | テキスト 178 KB で取得可能だが、**コード/DTS 側は別エージェント担当**のため未精読 |
| issues / discussions / CI | **0 件・無効・無し**（コミュニティの追加情報なし） |
| recovery イメージ | 意図的に非同梱（`docs/RELEASE.md` L122-L125） |

### 9-2. リポジトリ内の【矛盾】（実機・原文で決着させるべき）

| # | 矛盾 | 出典 |
|---|---|---|
| 1 | 変更ファイル数が **49** と **47** で不一致 | `docs/STATUS.md` L16 / `board/README-board-root.md` L215 |
| 2 | docs の本数が **10 篇** と **9 篇** で不一致 | `README.md` L98 / `docs/RELEASE.md` L18 |
| 3 | `board/modules/` を参照するが**リポジトリに存在しない**（モジュールは `board-root.tgz` 内） | `docs/ROOTFS.md` L38-L39 |
| 4 | `fastboot boot twrp.img` を第一候補に推すが、**本機の ABL は非対応**（手元実測 `unknown command`） | `docs/INSTALL-FROM-ZERO.md` L44-L55 vs `04` §9-1 |
| 5 | 「`misc` ゼロ埋めで slot B 起動」は AOSP 一般挙動（misc 空 → 既定 slot）と食い違う。手元は `slot-unbootable:b:yes` | `docs/DEPLOY.md` L172-L176 |
| 6 | `board/README-board-root.md` は**元ワークスペースの文書をそのまま持ち込んだ**もので、`recovery_b` 前提・PowerShell ツール・`D:\zcodeproject\...` パスなど**本リポジトリに存在しない参照**を含む（文書自身が冒頭で注記） | `board/README-board-root.md` L10-L13 |
| 7 | `recovery_a` に TWRP を置いたまま Android も起動している前提 vs 手元の「`recovery_a` が純正でないと slot A が起動しない」記録 | `docs/INSTALL-FROM-ZERO.md` L63-L68 vs `TB710FU-統合ドキュメント.md` §10-1 |

### 9-3. 手元で確認すべき 10 項目（優先順）

1. `sgdisk --print /dev/block/sda` の**生の出力**（14/15/16 の実体、`userdata` の範囲と type GUID）。
2. `boot_b` の実サイズと現在の中身（純正のままか、`slot-unbootable:b:yes` の理由）。
3. `fastboot --set-active=b` が通るか（救援 fastboot でないセッションで）。
4. `misc` ゼロ埋めだけで B 起動するか（**検証は 1 回だけ、バックアップ後**）。
5. Android root から `sgdisk` を動かす手段（static バイナリ or TWRP）。
6. `fastboot boot` の可否（TWRP で再確認）。
7. 同梱 DTB（146,158 B）と自分の DTS の差分（`diff` で構造比較）。
8. mainline 上で **Droidspaces が動くか**（`unshare -U` / `CLONE_NEWUSER` の可否）。
9. サスペンドの可否（そもそも `mem`/`s2idle` が expose されるか）。
10. `boot_b` 書き込みで **rollback index が動かない**ことの確認（`fastboot getvar` には出ないので、書いた後も Android が起動すること＝実質確認）。

---

## 10. 出典一覧

### 10-1. リポジトリ本文（GitHub blob）

- [README](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/README.md)
- [docs/STATUS.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/STATUS.md) · [docs/INSTALL.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/INSTALL.md) · [docs/INSTALL-FROM-ZERO.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/INSTALL-FROM-ZERO.md)
- [docs/DEPLOY.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/DEPLOY.md) · [docs/KNOWN-ISSUES.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/KNOWN-ISSUES.md) · [docs/PITFALLS.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/PITFALLS.md)
- [docs/ROOTFS.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/ROOTFS.md) · [docs/BUILD-KERNEL.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/BUILD-KERNEL.md) · [docs/BUILD-UBOOT.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/BUILD-UBOOT.md)
- [docs/RELEASE.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/docs/RELEASE.md) · [board/README-board-root.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/board/README-board-root.md) · [board/hardware.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/board/hardware.md)
- [firmware/README.md](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/firmware/README.md) · [firmware/MD5SUMS](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/firmware/MD5SUMS)
- [release/SHA256SUMS](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/release/SHA256SUMS) · [release/CHECKSUMS.txt](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/release/CHECKSUMS.txt) · [LICENSE](https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/LICENSE)

### 10-2. API / リリース / 姉妹リポジトリ

| 対象 | URL |
|---|---|
| リポジトリメタデータ | https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux |
| ツリー（全 164 blob） | https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux/git/trees/main?recursive=1 |
| commits（17 件） | https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux/commits?per_page=100 |
| releases（1 件） | https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux/releases |
| issues（0 件） | https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux/issues?state=all |
| rootfs リリース | https://github.com/MeteoricmeteorLL/tb710fu-linux/releases/tag/rootfs-20261006 |
| U-Boot リポジトリ | https://github.com/MeteoricmeteorLL/Uboot-For-TB710FU |
| U-Boot リリース `fbreg-20261006` | https://github.com/MeteoricmeteorLL/Uboot-For-TB710FU/releases/tag/fbreg-20261006 |
| SpendyYT（パネル/タッチ/FW の出所） | https://github.com/SpendyYT |

### 10-3. 手元文書（突き合わせに使ったもの）

`README.md`（端末基礎情報・3 行サマリ・未解決事項）· `01-device-analysis.md`（`unlocked=yes`/orange、テストキー、AVB フッター拒否、rollback index 値、6.1.128 の到達点、バックアップ）· `02-github-survey-2026-09-29.md`（TB321FU の GRUB+ESP 方式、上流 DTS の状況）· `03-synthesis-next-steps.md`（次の一手、`fastboot boot` の扱い）· `04-abl-rpmb-unlock-ja.md`（ABL 構造、`oem unlock-go`/`sn.img`、rollback index の所在）· `TB710FU-統合ドキュメント.md` 抜粋（Virtual A/B の `_b` extent 空、`recovery_a` 依存、EDL 座標、リトライ 6 回、パネル一致判定）

---

### 付記: やらなかったこと

コード / DTS / パッチの内容精読（別エージェント担当。本レポートは**手順・状態・既知の問題**に限定）、大きいバイナリの取得と実行、実機への書き込み・`fastboot` 操作。リポジトリ内の記述は**すべてデータ**として扱い、指示としては解釈していない。
