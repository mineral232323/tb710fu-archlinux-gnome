# TB710FU まとめ（実機分析 + GitHub 調査）

作成: 2026-09-29 / 作成者: Hermes（mineral ホスト上のエージェント）
対象端末: Lenovo Xiaoxin Pad Pro GT 11.1 = **TB710FU**（SM8650Q / pineapple、CN ハード + ROW ROM）

このディレクトリは、**デスクトップ PC（192.168.11.200 / `ryouta`）上で 2026-09-24 に実施した実機分析**と、
**2026-09-29 に GitHub 上で実施した動向調査**を 1 箇所にまとめたもの。

> **📘 最新の統合版は [TB710FU-統合ドキュメント.md](docs/TB710FU-統合ドキュメント.md)。**
> 実機分析（01）・GitHub 調査（02）・次の一手（03）に加えて、
> **2026-09-29 に復元した mainline 移植の作業記録**（ノート PC の `NOTES.md` / `PROGRESS.md`）と
> **2026-09-26 のバックアップ事故・09-29 の復元**までを含めた 1 本の文書。
> 作業データ本体（17GB）がどこにあるかもそこで分かる。以下の 01〜03 は元になった個別文書。

---

## リポジトリ構成

| パス | 内容 |
|---|---|
| `docs/` | ドキュメント一式（`01`〜`31`、統合版、`docs/fcc/`、`docs/sources/`、`docs/issues/`） |
| `tools/steamos/` | ビルド・書き込み・検証スクリプト、パッチ、回転/表示/Firefox 用ツール |
| `packaging/` | 追加パッケージ用の PKGBUILD（例: `thorium-browser-raspi-bin`） |
| `fcc/` | FCC 提出書類の一次資料（PDF・画像、`.gitignore` 済み） |
| `work/` | ローカルの作業データ・大容量バイナリ（`.gitignore` 済み） |

## 構成

| ファイル | 内容 |
|---|---|
| [01-device-analysis.md](docs/01-device-analysis.md) | 実機分析サマリ（AVB・防回滚・地域・カーネル自ビルド・Droidspaces 検証） |
| [02-github-survey-2026-09-29.md](docs/02-github-survey-2026-09-29.md) | GitHub 動向調査（TB710FU 本体 / 隣接プロジェクト / 上流の状況） |
| [03-synthesis-next-steps.md](docs/03-synthesis-next-steps.md) | 突き合わせ・矛盾点・次の一手 |
| [04-abl-rpmb-unlock-ja.md](docs/04-abl-rpmb-unlock-ja.md) | コミュニティ資料の日本語まとめ: ABL の構造、RPMB と devinfo、回滚指数、`oem unlock-go` / `sn.img` の認証方式、NO AVB、未対応コマンド |
| [05-fcc-filing-ja.md](docs/05-fcc-filing-ja.md) | **FCC 提出書類（O57TB710FU）の読み解き**: 識別子、内部写真、ペン充電 WPT、アンテナ、充電仕様、分からないこと |
| [06-tb710fu-hyperos-steamos-ja.md](docs/06-tb710fu-hyperos-steamos-ja.md) | **`lich-wang/tb710fu-hyperos-steamos` 調査**: アンロック不要（テストキー署名）で HyperOS 4 + SteamOS デュアルブート、kShimC |
| [07a-tb710fu-linux-docs-ja.md](docs/07a-tb710fu-linux-docs-ja.md) | **`MeteoricmeteorLL/tb710fu-linux` 手順書編**: mainline 7.2 + U-Boot + Plasma 6 のブートチェーン、導入手順、既知の問題、移行の代償 |
| [07b-tb710fu-linux-code-ja.md](docs/07b-tb710fu-linux-code-ja.md) | **同リポジトリ 実装編**: DTS 全ノード、NT36532 パネルドライバ、49 ファイルのパッチ、手元 DTS への取り込み |
| [08-plan-arch-ja.md](docs/08-plan-arch-ja.md) | **Arch 計画**: 3 段階（mainline 起動 → Arch rootfs → 常設化）、2 リポジトリの使い分け、12 GB 個体の落とし穴 |
| [09-phaseA-runbook-ja.md](docs/09-phaseA-runbook-ja.md) | **Phase A 実行手順**: `boot_b` に焼くだけの mainline 起動テスト、戻し方、pstore 回収、NBD のブロッカー |
| [10-steamos-handoff-ja.md](docs/10-steamos-handoff-ja.md) | **SteamOS 導入セッションの引き継ぎ**: 内蔵パーティション切替済み・黒画面で停止・次にやること（モジュール導入／ログ取得） |
| [11-steamos-payload-ja.md](docs/11-steamos-payload-ja.md) | **payload のオフライン適用**: 黒画面の見立て（モジュール/ユニット欠落 + パネル闩鎖競合）、`install_payload.sh` が落ちる理由と補完、pstore・USB NCM の観測路、`tools/steamos/` の手順 |
| [12-why-not-booting-hypotheses-ja.md](docs/12-why-not-booting-hypotheses-ja.md) | **「なぜ起動しないか」仮説集と検証計画**: 埋め込み initramfs の busybox が x86_64 だった真因、観測チャネルが死んでいる理由（fb disabled / pstore=m / panic=0）、26 仮説と切り分け手順、修正 Image + boot 3 種 + ファーム注入済み rootfs |
| [13-steamos-first-light-ja.md](docs/13-steamos-first-light-ja.md) | **初の実機到達**: aarch64 busybox 修正で kernel→initramfs→diag→USB NCM→telnet まで動作。残る問題は DPU の SMMU フォールトで画面が kShimC のメニューのまま。次回手順（fastboot 不要の dd 更新含む） |
| [14-steamos-boots-ja.md](docs/14-steamos-boots-ja.md) | **SteamOS 起動成功**: 内蔵パネルに Steam UI。効いた 7 点（initramfs 修正・payload・ファーム・fs 拡張・Steam 展開・sudoers・wifi-on +x）、実測ステータス、再現手順、既知の問題（Steam ドメインがネットワーク側で遮断） |
| [15-steam-login-warp-ja.md](docs/15-steam-login-warp-ja.md) | **Steam ログイン成功 + WARP 永続化**: 回線が Steam ドメインを遮断 → Cloudflare WARP(arm64) を導入。カーネルにポリシールーティング(`IP_MULTIPLE_TABLES`)を追加、boot_b は SteamOS 上から `dd`（`/dev/sde41`）。overlay `/etc` の罠で起動時にユニットが見えない件も解決 |
| [16-how-we-booted-ja.md](docs/16-how-we-booted-ja.md) | **起動までの全記録（まとめ）**: 症状→調査→真因(busybox arch)→修正→init/switch_root→systemd→display→Steam→WARP を一本化。決定的だった変更 9 点、現在の起動チェーン、ゼロからの再現手順、落とし穴 8 件 |
| [17-arch-gnome-plan-ja.md](docs/17-arch-gnome-plan-ja.md) | **Arch Linux ARM + GNOME/KDE 計画**: カーネル/kShimC/initramfs はそのまま、rootfs だけ ALARM に差し替え。材料・Phase 0〜5 の手順・リスク/フォールバック・検証項目（実機書き換えは未実行） |
| [18-arch-migration-status-ja.md](docs/18-arch-migration-status-ja.md) | **Arch 移行の途中経過**: Arch rootfs は書き込み済み・起動で停止（USB 消失）。原因を取るための `Image-archdbg`（switch_root 後も残る NCM/telnet）と debug/diag boot、次の観測手順・復旧手順 |
| [19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md) | **Arch Linux ARM + GNOME 起動成功**: sparse flash の地雷（古い inode 残留→"Bad message"）を raw dd で解決、mirror/sandbox/Landlock、GNOME グループの webkit、`/tmp/.X11-unix` と GDM オートログイン。KDE は KWin の DRM 制約で黒。実測ステータスと次の手順 |
| [20-charging-state-ja.md](docs/20-charging-state-ja.md) | **充電表示バグの原因と修正**: qcom_battmgr が充電中に負の current_now を報告 → UPower が放電と誤認。モジュール差し替え（無条件符号反転）+ 充電上限 80→100 で解決。DTB 版 boot も準備済み |
| [21-ath12k-oops-ja.md](docs/21-ath12k-oops-ja.md) | **フリーズ/ブラックアウトの真因**: ath12k の TB710FU CE ポーリングと NAPI の競合によるカーネル Oops（`netif_receive_skb_list_internal`）。WiFi 高負荷で発生、復旧と回避策（NCM で転送、文字サイズで拡大）。**`options ath12k tb_poll_off=1` で解決**（1.28GB ソーク・再起動後とも Oops 0） |
| [22-usb-host-and-login-ja.md](docs/22-usb-host-and-login-ja.md) | **USB ホストモード解決**（DTB を `dr_mode=otg` + `usb-role-switch` に変更 → キーボード/ハブ動作）と、**ログイン画面の試行錯誤**（GDM=黒画面, greetd+tuigreet=session 検出失敗, gtkgreet=cage でフォールバック, SDDM=greeter 即死 → オートログインに戻す）。コンソールの WARN 抑制（printk=3 4 1 3）も |
| [23-dp-altmode-ja.md](docs/23-dp-altmode-ja.md) | **USB-C DP-alt 出力に対応**: DTS の `displayport-controller@af54000` を enable + `typec_displayport` ロードで外部ディスプレイに映像出力（1080p、確認済み）。**再試行で本体＋外部の同時表示（拡張）も確認**。初回ホットプラグで内部が黒くなる場合は一過性（抜き差し/再起動で回復） |
| [24-rotation-ja.md](docs/24-rotation-ja.md) | **画面回転と入力**: 回転は動くがタッチ/ペンが追従しない → libinput 校正マトリクスで解決（縦向きはタッチ・ペンとも一致を確認）。横向きはタッチのみ逆になる現象あり（per-device マトリクス or ドライバ側ソフト回転が次の課題）。スクリプトは `tools/steamos/rotation/` |
| [25-display-recovery-ja.md](docs/25-display-recovery-ja.md) | **黒画面復帰**: suspend/resume でディスプレイが再初期化されることを発見。`sudo tb-screen-reset`（rtcwake で 2 秒 s2idle → 自動復帰、約8秒）でワンコマンド化。回転時のペン補正は `tb-rotate-sync` |
| [26-own-vs-upstream-ja.md](docs/26-own-vs-upstream-ja.md) | **上流と我々の成果の切り分け**: ベンダー/作者(kernel・kShimC・表示・音声・WiFi)/mainline/ALARM と、我々の独自成果（busybox 修正・raw dd・充電符号・ath12k・OTG/DP・RNDIS・回転ペン・黒画面復帰・X11-unix 回避）を一覧化 |
| [27-hw-video-decode-ja.md](docs/27-hw-video-decode-ja.md) | **ハードウェア動画デコード有効化**: mainline iris（`qcom,sm8650-iris`）+ ファームは既存。DTB の `video-codec@aa00000` を okay にして `/dev/video0`(H.264/HEVC/VP9/AV1) が出現。GStreamer `v4l2h264dec` で 90 フレーム全デコード/25x 速を確認。ブラウザは V4L2 非対応でソフトのまま（再生は gst-play/totem/yt-dlp） |
| [28-vaapi-attempt-ja.md](docs/28-vaapi-attempt-ja.md) | **Qualcomm VA-API 試行**: qcom-va-driver ビルド + iris VA-API 5 パッチのバックポートで vainfo/ffmpeg の VA-API は動作。ただし Firefox は SOURCE_CHANGE タイムアウト、速度はソフト以下、Chromium は VA-API 未使用 → GStreamer 経由が最適のまま。NVT タッチの boot 時 probe 失敗と復旧法も記載 |
| [29-wifi-throughput-fix-ja.md](docs/29-wifi-throughput-fix-ja.md) | **WiFi 下り速度修正**: ath12k の作者パッチが `tb_rx_ampdu=0` で RX A-MPDU を拒否していたのが原因（Download 22〜30 Mbps）。`tb_rx_ampdu=1` + 省電力 off で **393/320 Mbps**（スマホ 348/351 と同等）に回復 |
| [30-thorium-vaapi-success-ja.md](docs/30-thorium-vaapi-success-ja.md) | **Thorium でブラウザ HW デコード成功**: VA-API 入り arm64 ビルド + qcom-va-driver + パッチ版 iris（decode-order）で `/dev/video0` 使用・CPU ~30-40%。Arch Chromium は VA-API 非対応。**paru 管理用ローカル PKGBUILD**（`packaging/thorium-browser-raspi-bin/`）とインストール/更新手順も記載 |
| [31-firefox-vaapi-ja.md](docs/31-firefox-vaapi-ja.md) | **Firefox の HW デコード有効化**: TB710FU-Archlinux v1.3 の VA-API ドライバ（エンコーダ修正入り）+ `msm/qcom_drv_video.so` シンボリックリンク + Firefox prefs を採用。1080p60/4K H.264 で RDD が `/dev/video0` を使用、Thorium も継続動作 |
| [22-usb-host-and-login-ja.md](docs/22-usb-host-and-login-ja.md) §5 | **USB テザリング（Android RNDIS）対応**: `CONFIG_USB_NET_RNDIS_HOST` 有効化 + `is_rndis()` に Android 型 (224/1/3) を追加するパッチで `enu1` が DHCP 接続（ping/HTTP OK） |
| [19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md) §12 | **サスペンド解決**: 原因は WiFi ポーリング競合。電源ボタン suspend が 3 回連続成功。復帰時のカクつきはタッチ FW 再書込み + WiFi 再接続待ち（+9 秒） |
| [19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md) §13 | **GDM ログイン画面化**: 自動ログインを無効化。グリーターが /tmp/.X11-unix を chown してユーザーセッションの XWayland が失敗する問題を、path/service で所有者を root に戻す方式で解決 |
| [19-arch-gnome-boots-ja.md](docs/19-arch-gnome-boots-ja.md) §14 | **日本語化**: noto-fonts-cjk + fontconfig 日本語優先、UI は ja_JP（XDG フォルダ名は英語維持）、IME は fcitx5-mozc（ibus-mozc は ALARM に無し。GTK IM モジュール経由で Ctrl+Space） |
| `fcc/` | FCC 提出書類の原本 PDF と抽出テキスト（`.gitignore` 済み。出典 URL は 05 を参照） |
| `tools/steamos/` | SteamOS ルートイメージを PC 側で組み立てる道具（payload 適用・最終処理・vendor ファーム回収/配置・起動ログ永続化・boot イメージ検証/再パック）。`tools/steamos/README.md` |
| `sources/` | 上記の元データ（`DSH/tb710fu-droidspaces/` の各文書と `device-reads/reports/` の写し） |

元データの正典は残してある（このディレクトリは写し・要約であって移動ではない）:

- `~/DSH/tb710fu-droidspaces/`（手順書 + スクリプト + 実機読み取り + 吸い出しイメージ）
- `~/tb710fu-work/`（カーネルソース・ビルド成果物・**純正バックアップ**・AVB ツール）

---

## 2026-11-01 追記: 外部資料 3 件の取り込み（05〜07b）

この日、ユーザーが見つけた 3 つの外部資料を解析して 05〜07b にまとめた。**結論だけ先に**:

1. **mainline は「これから」ではなく「もう動いている」**。独立した 2 つの先行実装がある。
   - `MeteoricmeteorLL/tb710fu-linux`（2026-10-06）: mainline **7.2.0** + U-Boot + Plasma 6。画面・タッチ・GPU・USB・UFS・BT 音声が動作。Wi-Fi は不安定、スピーカは歪む、サスペンド/センサ/カメラ/ペンは未着手。**ブートは GRUB+ESP ではなく「ABL → boot_b の U-Boot → linboot(raw) → linsys(ext4)」**。→ 03 の mainline 計画はこの方式に置き換えるのが正解（詳細 `07a`、DTS/パッチは `07b`）。
   - `lich-wang/tb710fu-hyperos-steamos`（2026-10-22）: **アンロック不要**（ABL が AOSP テストキーを信頼する性質を利用し、純正から salt/rollback_index/props を継承して再署名）で HyperOS 4 + Linux 7.2.6 のデュアルブート。`boot_a` に kShimC を置いてメニュー起動。→ 「フッター付き boot は ABL が拒否する」という 01 の結論は、**rollback_index 既定値 0 が床より低いことが原因**の可能性が高い（`06` §3.7 に検証手順）。
2. **FCC は「中のシリコン」を教えてくれない**。分かるのは外側（アンテナ 2 本の位置・Cavity 型・利得 −4.5〜−6.0 dBi、基板構成、充電 15–50 W、ペン充電 WPT 111–145 kHz）。**新情報は「ペン充電は本体側の WPT コイル（ループ, ASK）で行う」こと**で、これは mainline 未対応 subsystem の正体（`05`）。
3. **やらない方がよいこと**: 07a の `sgdisk --delete=14` は**手元では userdata 本体**（= Android /data と Droidspaces が消える）。`06` の HyperOS 3 底包フラッシュも全消し。→ まず「読み取り + バックアップ + 検証」だけをやる。

---

## 3 行で言うと

1. **実機側は「Android 16 / ZUI 17.5.04.070 の純正を維持したまま、自ビルド 6.1.128 カーネル + Droidspaces」まで到達済み**。ABI ゲート PASS（8068 シンボル・CRC 不一致 0）、vendor モジュール 289 個正常ロード、ロールバックも 2 回実証。
2. **この端末の AVB は AOSP テストキーが root of trust（穴が開いている）**。さらに「AVB フッターは付けない」が実機で確定した（付けると ABL が拒否して fastboot に落ちる）。コミュニティ文書の「AVB2.0 は回避不可」は、この端末に関しては誤り。
3. **mainline 側は同 SoC 同族の Lenovo Y700（TB321FU）が GUF296 のツリーでフル動作**（カーネル 7.1.1 + 自作 DTS + 自作 NT36523 パネルドライバ、GRUB + ESP 経由）。TB710FU 用 DTS の最良の雛形で、ファームも WiFi/BT/オーディオまで SpendyYT 側に揃った。

---

## 最重要の未解決事項

- **防回滚のダウングレード経路が未検証**。実機の rollback index はビルド日付（`boot` = 2025-01-05 / `vbmeta_system` = 2026-06-05）で、fastboot からは読めない。LTBox は EDL 経由で床を読む実装なので理論上は通るが、**実地で試された実績はまだない**。ColorOS 移植（相対的にダウングレード）で初めてこの経路が働く。
- **OTA を止めること**。新しいファームでテストキーの穴が閉じる可能性がある。
- `~/tb710fu-work/kernel-backup/boot-stock-latest.img` は**生命線**。消さないこと（純正復帰は約 10 秒）。
