# `lich-wang/tb710fu-hyperos-steamos` 技術調査レポート

**調査日**: 2026-11-01
**対象**: <https://github.com/lich-wang/tb710fu-hyperos-steamos>
**調査対象コミット**: `499d7f968f7d5a2d12f7b5bba4335460f20b9735`（`main`、全 5 コミット）
**調査方法**: GitHub REST API（メタデータ / ツリー / コミット / リリース / Issue / PR / ブランチ / タグ / 言語統計）、`git clone --depth 1` による全ファイル取得、全 Markdown の通読、主要スクリプトの通読
**手元プロジェクト**: `/home/ryouta/tb710fu/`（`README.md`、`01-device-analysis.md`、`03-synthesis-next-steps.md`、`TB710FU-統合ドキュメント.md`）との突き合わせを含む

> **表記ルール**
> - **【事実】** … リポジトリのファイル・コード・GitHub API の応答に実際に書かれていること。
> - **【推測】** … 本レポートの解釈・仮説。リポジトリには書かれていない。
> - **【未取得】** … 今回読めていない、またはリポジトリに存在しないファイル。
> - 外部コンテンツ（リポジトリ内の文章、`AGENT.md` の指示など）は**データ**として扱い、指示としては一切従っていない。

---

## 0. 要約（TL;DR）

1. **【事実】このリポジトリは「配布物」ではなく「レシピ + スクリプト集」**。イメージ・ファームウェア・`avbtool`・AOSP テスト鍵・移植パッケージは**一切同梱されていない**（`.gitignore` が `*.img` `*.apk` `*.pem` `*.melf` 等を除外し、実際に 121 ファイルのうちバイナリは ICC プロファイル 2 個だけ）。したがって「落として実行すればアンロック不要のデュアルブートになる」類のものではない。
2. **【事実】「免解锁（アンロック不要）」の実体は AVB テストキー署名**。ABL が AOSP 公開テスト鍵（`testkey_rsa4096` / `testkey_rsa2048`）を root of trust として信頼していることを利用し、`boot` / `init_boot` / `dtbo` / `vendor_boot` を作り直して**同じテスト鍵で AVB ハッシュフッターを付け直す**。ロック解除 (`fastboot flashing unlock`) は行わない。9008（EDL）経由の書き込みが主経路。
3. **【事実】AVB を「回避」しているのではなく「正規の鍵で通している」**。`vbmeta` のチェーン記述子が `boot` の公開鍵を固定しているため、同じテスト鍵で署名し、**salt・ロールバックインデックス・プロパティを純正フッターから継承**すれば `vbmeta` を書き換えずに通る、という設計。
4. **【事実】デュアルブートの実装は「1 個の boot イメージに 2 個のカーネル」**。`boot_a` に [kShimC](https://github.com/sunflower2333/kShimC)（ベアメタルのブートメニュー）を先頭に置き、[DualBootKernelPatcher](https://github.com/Project-Aloha/DualBootKernelPatcher) で `GKI 6.1 (HyperOS)` と `Linux 7.2.6 (SteamOS)` を 1 個の `PackedKernel` に梱包する。**GSI / DSU / slot 切替 / `fastboot boot` / GRUB / systemd-boot / kexec は使っていない**。
5. **【事実】SteamOS 側の起動は「Linux カーネル + 自前 initramfs + `switch_root`」**。UEFI も ESP も経由しない。initramfs が (a) GPT パーティション名 `steamos`（sda15, ext4）→ (b) NBD ネットワークルート → (c) `super` パーティション末尾 10 GiB の `tb710fu-root`、の順に探す。
6. **【事実】カーネルは mainline 7.2.6 ベース**（`linux-7.2.6.tar.xz` + `armadaos-freedom` `ba692d8` + 本リポジトリの 38,000 行パッチ）。TB710FU 用 DTS、NT36532 パネルドライバ、NT36XXX タッチ、AW882xx コーデック、ath12k の修正など **99 ファイル**を含む。**手元の mainline 計画にとって最大の再利用価値がある部分**。
7. **【事実】HyperOS 側は「小米平板 8（yupei）の HyperOS 4 を、HyperOS 3 移植パッケージの vendor に載せる」**。`system` / `system_ext` / `product` だけ差し替え、`vendor` / `odm` / `dlkm` は移植パッケージのまま。EROFS のメタデータ（uid/gid/mode/xattr/SELinux ラベル）を保持して再パックする自作ツール群を含む。
8. **【事実】書き込みは破壊的**。`userdata` を 86.7 GiB に縮小して 128 GiB の `steamos` パーティションを新設する（HyperOS のデータは消える）。9008 で super を丸ごと書き込む。**手元の「純正 ZUI を維持したまま」の路線とは相容れない**。
9. **【事実】ZUI `1.5.04.495` 前提**。README とガイドは「496 以降は BL 解除不可、かつ 495 の起動チェーンのロールバックインデックスを前提にしているので、495 以外では拒否される可能性（推測、未検証）」と明記。**手元は `17.5.04.070`（ROW / A16）で、前提が違う**。
10. **【事実】検証は単一固体・単一時点**。コミットは 2026-10-21〜10-22 の 5 個のみ、リリース・Issue・PR・タグは**すべて 0**（Discussion は機能自体が無効）。フォーク 2 個も本家から 1 コミットも進んでいない。スクリプトの多くに「🔧 本機では手作業でやった。整理した同等スクリプトは未通し」という注記がある。
11. **【推測】手元の「AVB フッターを付けると ABL に拒否される」という結論は、条件不足の可能性がある**。本リポジトリは「フッターを付けて通している」どころか、そのために salt / rollback index / props の継承を明示的に実装している。差分はほぼ **`--rollback_index`** にあると見る（後述 §3.7、§6.3）。
12. **【推測】本リポジトリの kShimC 経路は、手元の mainline「5 秒パニック」の代替解になりうる**。ABL に Linux カーネルを直接渡さず、kShimC が ABL の後で自前の DTB・cmdline・エントリで Linux に飛ぶため、「ABL 直ブートのロードオフセット/ハンドオフ説」を丸ごと回避できる。

---

## 1. 概要と主張

### 1.1 リポジトリ基本情報（GitHub API）

| 項目 | 値 |
|---|---|
| full_name | `lich-wang/tb710fu-hyperos-steamos` |
| 説明 | Lenovo Xiaoxin Pad Pro GT (TB710FU, SM8650): HyperOS 4 + SteamOS dual boot on a locked bootloader / 联想小新 Pad Pro GT 免解锁 BL 双系统：小米澎湃 OS 4 + SteamOS |
| 作成 | 2026-10-22T02:33:29Z |
| 最終 push | 2026-10-22T02:33:38Z（**作成の 9 秒後 = 初期 push のみ**） |
| 最終更新 | 2026-10-31T18:28:28Z（【推測】star 等による更新で、コード変更ではない） |
| サイズ | 1,115 KB（API） / clone 後 5.2 MB（作業ツリー、`.git` 込み） |
| 主言語 | Python（99,555 B）、Shell（36,720 B）、Swift（2,629 B）、HTML（2,533 B）、Dockerfile（1,014 B） |
| ライセンス | **GPL-2.0**（`LICENSE` 17,882 B = GPL v2 全文） |
| star / fork / watch | 15 / 2 / 15 |
| Issue / PR / Release / Tag / Discussion | **0 / 0 / 0 / 0 / 無効** |
| ブランチ | `main` のみ（保護なし） |
| トピック | android, dual-boot, hyperos, lenovo, linux-kernel, sm8650, snapdragon-8-gen-3, steamos, tb710fu, xiaomi |
| ホームページ | なし |

- API: <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos>
- ツリー: <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/git/trees/main?recursive=1>（`truncated: false`、177 エントリ / 121 blob）
- コミット: <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/commits?per_page=100>
- リリース: <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/releases> → `[]`
- Issue: <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/issues?state=all> → `[]`
- PR: <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/pulls?state=all> → `[]`

### 1.2 コミット履歴（全 5 件）

| # | SHA | 日時 (UTC) | メッセージ先頭 |
|---|---|---|---|
| 1 | `ebf2489ac1` | 2026-10-21T03:25:47Z | TB710FU dual boot: HyperOS 4 + SteamOS on a locked bootloader |
| 2 | `660744eada` | 2026-10-21T04:18:19Z | SteamOS: touch and pen gestures for games |
| 3 | `46a827a7de` | 2026-10-22T02:07:45Z | SteamOS: force s2idle |
| 4 | `32d05264e9` | 2026-10-22T02:23:46Z | Flashing guide from stock ZUI and an operating procedure for AI agents |
| 5 | `499d7f968f` | 2026-10-22T02:29:28Z | SteamOS: three/four-finger taps open the Steam menu / quick access menu |

**【事実】** 全 5 件が 21 時間以内。つまり**「完成した状態を一気に公開した」**リポジトリで、開発途中の履歴や試行錯誤のログは残っていない（`docs/lessons.md` に文章としての記録はある）。
**【事実】** 5 件とも `verified: false`（unsigned）。コミットコメントは 0 件。
**【事実】** 作者 `lich-wang`（id 9424832）は他に <https://github.com/lich-wang/armadaos-freedom>（C、2026-10-23 作成、"An ArmadaOS fork for ARM tablets with kShimC multi-boot"）と <https://github.com/lich-wang/armadaos-freedom-installer>（2026-10-29 作成、9008 リカバリツール）を持つ。**本リポジトリの公開後も kShimC 系の作業を継続している**ことが API から確認できる（【推測】だが、本リポジトリが単発の書き捨てではない傍証）。

### 1.3 README（中国語）全文の要約

README は 108 行。構成は「効果 → 原理 → ドキュメント → リポジトリ構造 → 手順 → 謝辞 → ライセンス」。

**主張（効果）**

| システム | 状態（README の主張） |
|---|---|
| **HyperOS 4**（小米平板 8 のベースを移植） | 日常使用可：3200×2000@120Hz、WiFi/BT、カメラ、センサー、音声、小米アカウント、顔認証、Magisk root、USB テザリング（NCM）、ワイヤレスサブディスプレイ |
| **SteamOS**（SteamOS-ARM-Port のユーザ空間 + 本リポジトリのカーネル） | 日常使用可：ネイティブ DSI、Adreno 750（Turnip/Vulkan、903 MHz）、WiFi 7、4 スピーカーステレオ、タッチジェスチャ（右クリック/ドラッグ/回転/ズーム/3 本指で Steam メニュー）、ペン、バッテリー、USB デュアルロール、Steam ログインと Proton/FEX ゲーム |
| **起動メニュー**（kShimC） | 音量キーで選択、タイムアウトで既定項目、`tbboot android\|linux` で一発切替 |

**既知の制限（README 明記）**
- 小米「端末を探す」、超級小愛のエキスパートモードは小米専用 TEE / セキュリティチップ依存で**使用不可**（「端末を探す」を開くな）。
- SteamOS ではマイク・イヤホン・カメラ未対応。ペンはゲーム内でマウス扱い（筆圧なし）。
- USB-C ポートは 1 個。外付け USB メモリのゲームライブラリは未実測。

**原理（README の図をそのまま訳）**

```
ABL（未アンロック、AOSP testkey を信頼）
 └─ boot_a = kShimC + 元の GKI 6.1 カーネル + Linux 7.2.6 カーネル + DTB（testkey で AVB footer を再署名）
      ├─ メニュー "HyperOS" → GKI 6.1 → vendor_boot（ext4+erofs の fstab）→ super（HyperOS 4 system/product + HyperOS 3 vendor）
      └─ メニュー "SteamOS" → Linux 7.2.6-tb710fu → initramfs → UFS パーティション sda15（ext4 "steamos"）
```

**README が明示している 3 つの要点**
1. **なぜロック BL でも書けるか**: この機械の ABL は AOSP 公開テスト鍵（`testkey_rsa4096`）を信頼する。コミュニティの「免解锁补充包」（アンロック不要パッケージ）がまさにこれを利用している。自分たちは **A スロットの boot/vendor_boot/vbmeta だけを置換し、同じテスト鍵で署名し、ロールバックインデックスを端末記録以上に保つ**。
2. **デュアルブート**: `boot_a` に kShimC のメニューを置き、ABL の後・カーネルの前に走らせ、選択に応じて Android カーネルか Linux カーネルに制御を渡す。
3. **ストレージ**: userdata を約 87 GiB に縮め、128 GiB の新パーティションを SteamOS に割り当てる（256 GB モデル）。

**作者による AI 利用の開示（重要）**

> 本项目的逆向分析、代码、补丁和文档主要由 AI 编程助手在作者的指导下完成；作者负责设备操作、方案决策和每一步的实机验证。

**【事実】** README が「コード・パッチ・文書の大部分は AI プログラミング助手が書き、人間が実機操作・方針決定・各段階の実機検証を担当した」と明記している。これは**文書の記述と実装の間にズレが入りうる**ことを作者自身が認めているに等しい。実際、後述のとおり「🔧 未通し」注記が随所にある。

### 1.4 主張の棚卸し（何をどこまで言っているか）

| # | 主張 | リポジトリ内の根拠 | 本レポートの評価 |
|---|---|---|---|
| C1 | ロック BL のまま改変イメージが起動する | `docs/boot-chain.md` L9-18、`tools/make_v3_bootchain.py` の docstring と実装 | **高**（コードが実際にテスト鍵で署名している。ただし単一固体） |
| C2 | AOSP テスト鍵が root of trust | 同上 + `avbtool verify_image --follow_chain_partitions` をテスト鍵で通す実装 | **高**（手元実機の独立観測と一致） |
| C3 | ロールバックインデックスを純正から継承すれば vbmeta 不要 | `kshim_pack_boot.py` L124-137 が salt/rb/props を読んで渡す | **中〜高**（コードは明確。実機証跡は本人の記述のみ） |
| C4 | 86.5 MB の raw カーネルを ABL が受理する | `docs/dualboot-kshim.md` L17 | **中**（測定値の記述のみ、生ログなし） |
| C5 | 495 以外ではロールバック防止で拒否されうる | `docs/flash-guide.md` L19 に「推测，未验证」と明記 | **低**（本人も未検証と書いている） |
| C6 | HyperOS 4 が日常使用可 | `docs/hyperos4.md` の詳細な排錯記録（12 項目） | **中**（具体的すぎて作り話とは考えにくいが、再現物なし） |
| C7 | SteamOS が日常使用可 | `docs/steamos.md` の実測値（271 MB/s、903 MHz、51 °C 等） | **中**（同上） |
| C8 | スクリプトで一発再現できる | ガイドの ✅/🔧 マーカー | **低〜中**（🔧 = 「整理した同等スクリプトは未通し」が複数） |
| C9 | データを消さずに済む | ガイド L176「⚠️ この段階は HyperOS のデータを消す」 | **否定**（明確に破壊的） |

---

## 2. リポジトリ構成

### 2.1 全体ツリー（121 ファイル）

| パス | ファイル数 | 役割 |
|---|---|---|
| `README.md` / `AGENT.md` / `LICENSE` / `.gitignore` | 4 | 入口・AI エージェント向け手順書・GPL-2.0・除外規則 |
| `docs/` | 8 | 起動チェーン・書き込みガイド・HyperOS 4・kShimC・カーネル・SteamOS・ファーム・教訓 |
| `tools/` | 17 | 起動チェーン生成・super 構築・EDL 書込・ファーム収集・mac 用遠隔操作 |
| `kernel/` | 8 | 7.2.6 カーネルパッチ（38,000 行）・config・initramfs・ビルドスクリプト |
| `kshim/` | 4 | kShimC の TB710FU パッチ（28 KB）・defconfig・ビルド・DTS 走査 |
| `steamos/` | 46 | インストールスクリプト・rootfs オーバーレイ（31）・補助ツール（11）・gamescope パッチ |
| `hyperos/` | 17 | キーレイアウト・SELinux 互換 CIL・RRO ソース・Magisk モジュール雛形 |
| `docker/` | 6 | カーネルビルド・kShimC ビルド・NBD サーバの 3 コンテナ |
| `extras/mac_airplay_icc/` | 11 | Mac ワイヤレス副屏の色測定（ICC 2 個 + 計測スクリプト） |

### 2.2 主要ファイル一覧（サイズ付き）

| ファイル | サイズ | 内容（読んだ範囲で） |
|---|---|---|
| `docs/boot-chain.md` | 4,373 B / 65 行 | **最重要**。ロック BL でなぜ書けるか、9008/900E、v3 起動チェーン、救磚 |
| `docs/flash-guide.md` | 13,839 B / 234 行 | 11 段階の書き込みガイド。✅/🔧 の状態マーカー付き |
| `docs/hyperos4.md` | 7,525 B / 91 行 | HyperOS 4 移植の設計と排錯 12 件 |
| `docs/steamos.md` | 10,411 B / 137 行 | SteamOS の構成・NBD 試走・UFS 設置・音声・タッチ・ゲーム互換 |
| `docs/linux-kernel.md` | 8,512 B / 112 行 | 表示・GPU・WiFi・音声・タッチの具体的な不具合と対策 |
| `docs/dualboot-kshim.md` | 4,622 B / 69 行 | kShimC の構造・ビルド・TB710FU パッチ・2 変体の梱包 |
| `docs/lessons.md` | 3,107 B / 27 行 | 代償の大きい順に 14 個の落とし穴 |
| `docs/firmware.md` | 1,998 B / 22 行 | ファーム一覧（**リポジトリには含まない**と明記） |
| `AGENT.md` | 7,435 B / 82 行 | AI エージェント向けの書き込み手順書（安全レッドライン・確認・チェックポイント） |
| `tools/make_v3_bootchain.py` | 3,882 B / 77 行 | v3 起動チェーン（boot/init_boot/dtbo/vendor_boot/vbmeta）生成 |
| `tools/kshim_pack_boot.py` | 7,052 B / 146 行 | DualBootKernelPatcher 呼び出し + boot 再構築 + AVB フッター再署名 |
| `tools/kshim_variants.sh` | 2,052 B / 34 行 | android 既定 / linux 既定の 2 変体を生成し、自分の vbmeta で検証 |
| `tools/make_super.py` | 4,239 B / 101 行 | liblp v10.2 の super をスクラッチから生成（VAB、3 スロット） |
| `tools/lp_unpack.py` | 2,229 B / 54 行 | super から論理パーティション抽出 |
| `tools/build_os4.py` | 16,156 B / 326 行 | HyperOS 4 の system/system_ext/product を EROFS で再構築 |
| `tools/erofs_meta.py` | 6,017 B / 148 行 | EROFS のメタデータ（uid/gid/mode/xattr）読み出し |
| `tools/flash_super.sh` | 2,046 B | EDL で super 書込 + `--wipe`（metadata/userdata 先頭 64 MiB ゼロ） |
| `tools/collect_firmware.sh` | 1,519 B | 実機から ADSP/CDSP/zap/タッチ FW を吸い出す |
| `tools/sepolicy_fix.py` | 4,041 B | secilc で SELinux をオフラインコンパイルし不足型を補う |
| `tools/patch_tplg.py` | 869 B | 音声トポロジのモジュール ID を I2S_SINK → TDM_SINK に書換 |
| `kernel/tb710fu-kernel-on-freedom.patch` | **1,361,487 B / 38,000 行** | 99 ファイル。DTS・パネル・タッチ・音声・WiFi・GPU |
| `kernel/config-7.2.6-tb710fu` | 329,918 B | 最終 `.config`（GCC 14.2、`LOCALVERSION="-tb710fu"`） |
| `kernel/fragments/steamos.config` | 3,368 B | SteamOS 向け（overlayfs, binder, ntsync, uinput, nftables, TEO 等） |
| `kernel/fragments/steamos_extra.config` | 586 B | 実機で不足した追加分（UHID, NFT_*, UDMABUF 等） |
| `kernel/build.sh` | 2,591 B | Docker 内ビルド。initramfs もここで作る |
| `kernel/initramfs/init` | 2,676 B | ルート探索の 3 段フォールバック |
| `kernel/initramfs/nbdroot.sh` | 2,371 B | USB NCM + NBD でネットワークルート |
| `kernel/initramfs/diag.sh` | 1,983 B | 診断シェル（telnet、10 分で自動再起動） |
| `kshim/0001-tb710fu-sm8650-splash-mmu-reboot.patch` | 28,762 B | 4 VIG スプラッシュ読取・MMU 高速化・再起動 |
| `kshim/tb710fu_defconfig` | 1,179 B | メニュー構成（3200×2000、中国語、STAR_CHART 等） |
| `steamos/steamos_install_ufs.sh` | 3,559 B | userdata 縮小 + sda15 新設 + rsync（**破壊的**） |
| `steamos/install_payload.sh` | 3,071 B | モジュール・ファーム・rootfs を SteamOS に注入 |
| `steamos/prepare_nbd_image.sh` | 1,221 B | NBD 用イメージの前処理（Debian コンテナ内） |
| `steamos/rootfs/usr/local/bin/tb-touch-gestures` | 23,083 B | タッチ/ペン → マウス変換デーモン（XTEST + uinput） |
| `steamos/rootfs/usr/local/bin/tb-touch-mode` | 636 B | gamescope のタッチモード切替 |
| `extras/mac_airplay_icc/*.icc` | 481,084 B ×2 | 色補正プロファイル（**唯一のバイナリ**） |

### 2.3 コード量と「含まれていないもの」

- **【事実】** `*.py` / `*.sh` / `*.md` / `*.conf` / `*.service` / `*.cil` / `*.xml` / `*.kl` / `*.prop` / `*.json` の合計は **3,145 行**。これに 38,000 行のカーネルパッチと 330 KB の `.config` が加わる。
- **【事実】** リポジトリに含まれないもの（`README` / `docs/boot-chain.md` / `.gitignore` が明記）:
  - `avbtool.py` と AOSP テスト鍵 `testkey_rsa4096.pem` / `testkey_rsa2048.pem` → **自分で AOSP `external/avb` から用意**し `tools/avb/` に置く
  - HyperOS 3.0.305 移植パッケージ + `1.5.04.495_WITHOUT_UBL` 免解锁补充包（酷安 @兰微卡鱼）
  - 小米平板 8（yupei）の HyperOS 4 OTA 全量パッケージ
  - SteamOS-ARM-Port v1.4 sm8650 イメージ（`.7z.001`〜`.003`）
  - ファームウェア一切（`docs/firmware.md` が「本仓库不包含任何固件」と明記）
  - ビルド済み `Image` / `kShimC.bin` / `super.img`
- **【事実】** `.gitignore` は `/work/`、`*.img`、`*.apk`、`*.ko`、`*.pem`、`*.melf`、`*.zst`、`*.zip`、`*.7z*`、`credentials*` を除外。**「配布物ゼロ」は設計意図**であり、法務・再配布リスクを避けたものと読める（【推測】）。

---

## 3. 「アンロック不要」の仕組み

### 3.1 前提：なぜロック BL でも書けるのか

**【事実】** `docs/boot-chain.md` L9-18 の主張：

1. この端末の ABL は `vbmeta` 検証時に **AOSP 公開テスト鍵**を信頼する。`vbmeta` / `boot` は `testkey_rsa4096`、`vbmeta_system` は `testkey_rsa2048` で署名したイメージが通る（`verifiedbootstate=green`、`locked`）。
2. よって `boot` / `vendor_boot` / `init_boot` / `dtbo` を改造できる。条件は 2 つ：
   - 改造したパーティションに **AVB ハッシュフッター**（同じテスト鍵）を付け直し、`vbmeta` 内のダイジェストと一致させる；
   - **ロールバックインデックスを RPMB の記録値より下げない**。
3. デュアルブート用 boot は**元の boot の salt・ロールバックインデックス・属性をそのまま使い**、中身だけ差し替えてフッターを再署名する。**だから vbmeta を書き換えなくてよい**。

**【推測】** ここでいう「免解锁补充包（WITHOUT_UBL）」は、この穴を最初に突いたコミュニティ製パッケージであり、本リポジトリはその手法を**一般化して自力で再実装した**もの。したがって「新発見の脱獄」ではなく「既知の穴の工学的な再利用」である。

### 3.2 v3 起動チェーン（HyperOS 3 移植パッケージを起動可能にする段階）

`tools/make_v3_bootchain.py` の実装（**コードで確認**）:

| 出力 | 作り方 |
|---|---|
| `boot.img` | 移植作者の原版をそのままコピー（カーネル 6.1.128、モジュールと一致） |
| `init_boot.img` | 同上（Magisk 後はパッチ版に差し替え） |
| `dtbo.img` | 同上 |
| `vendor_boot.img` | 原版のフッターが古い → `avbtool erase_footer` → **元の salt と props を再適用**して `add_hash_footer`（鍵なし = hash-only。ダイジェストは vbmeta 側に入る） |
| `vbmeta.img` | `avbtool make_vbmeta_image --key testkey_rsa4096 --algorithm SHA256_RSA4096 --flags 1 --padding_size 4096` + chain 記述子 `boot:3` / `recovery:1` / `vbmeta_system:2` + `dtbo` / `init_boot` / `vendor_boot` のハッシュ記述子 |

- **【事実】** `--flags 1` は `AVB_VBMETA_IMAGE_FLAGS_HASHTREE_DISABLED`。dm-verity（hashtree）を無効化する。改造 EROFS を載せるための処置（【推測】）。
- **【事実】** `--chain_partition` の `3` / `1` / `2` は **rollback_index_location**（ロールバック防止スロット番号）で、rollback index の値ではない。ここを誤読すると §3.7 の議論を誤る。
- **【事実】** `vbmeta_system` / `pvmfw` / `recovery` は**端末上の 495 版をそのまま残す**（`docs/boot-chain.md` L61、`docs/flash-guide.md` L98）。理由は「ロールバックインデックスを持っているから」。

### 3.3 デュアルブート段階で vbmeta を触らない理由

**【事実】** `docs/dualboot-kshim.md` L16:「B スロットに触らず、vbmeta も変えない。元の vbmeta が boot をチェーン検証しており、フッターが同じテスト鍵で署名されていれば通る」。
**【事実】** `tools/kshim_variants.sh` L30-31 は、生成した boot を**ユーザ自身の `vbmeta_a` ダンプ**に対して

```
avbtool verify_image --image vbmeta.img --key tools/avb/testkey_rsa4096.pem --follow_chain_partitions
  → "boot: Successfully verified" を要求
```

で検証し、通らなければ出力を `current/` にコピーしない。**「検証してから書く」設計**になっている点は評価できる。

**【推測】** これは AVB の仕様どおりの挙動である。`Chain Partition descriptor` は「このパーティションは指定公開鍵で署名された vbmeta/フッターを持つ」ことだけを要求し、内容のダイジェストは要求しない。したがって**同じ鍵・同じ rollback index なら中身は自由**。手元の「フッターを付けると拒否される」は、この条件のどれかを満たしていないはず。

### 3.4 ロールバックインデックスの実値

**【事実】** `docs/boot-chain.md` L16-17 と `make_v3_bootchain.py` docstring:

| 対象 | rollback index | 換算 | location |
|---|---|---|---|
| `vbmeta_system`（495 版） | **1,783,209,600** | **2026-07-05** | 2（`vbmeta` のチェーン記述子） |
| `boot`（495 版） | **1,736,035,200** | **2025-01-05** | 3 |
| その他 | 0 | — | — |

**【事実】** 手元実機の観測（`01-device-analysis.md` §3）: `boot_a` フッター = 1,736,035,200（2025-01-05）、`vbmeta_system_a` = **1,780,617,600（2026-06-05）**、`vbmeta_a` 自身 = 0、location は boot=3 / recovery=1 / vbmeta_system=2。

→ **boot の値は完全一致**（1,736,035,200）。**vbmeta_system はリポジトリの 495 版の方が 30 日高い**（2026-07-05 > 2026-06-05）。この差は §6.4 で重要になる。

**【事実】** 日付はビルド日ベース（`vbmeta_system` の 2026-06-05 は手元 ROM ビルド `260621` の直前）。`docs/lessons.md` と `03-synthesis-next-steps.md` の「未来日付を入れない」判断と整合する。

### 3.5 何を書き、何を書かないか

| パーティション | 書く? | いつ・何を | 破壊性 |
|---|---|---|---|
| `boot_a` | **書く** | v3 boot → kShimC 梱包 boot（2 変体） | 中（戻せる） |
| `init_boot_a` | **書く** | 移植原版 → Magisk パッチ版 | 低 |
| `dtbo_a` / `vendor_boot_a` | **書く** | 移植原版（vendor_boot はフッター再生成） | 低 |
| `vbmeta_a` | **書く**（v3 段階のみ） | テスト鍵で再生成 | 中 |
| `vbmeta_system_a` / `pvmfw_a` / `recovery_a` | **触らない** | 495 版を維持（ロールバックのため） | — |
| `super` | **書く** | 移植パッケージ → HyperOS 4 版（20.4 GB のうち使用域のみ） | **高（全消し）** |
| `userdata` | **縮小** | 86.7 GiB に切り詰め、先頭 64 MiB ゼロ | **高（全消し）** |
| `metadata` | **ゼロ** | 先頭 64 MiB ゼロ（次回起動で再フォーマット） | 高 |
| `misc` | 間接 | 移植パッケージの BCB `bootonce-bootloader` | 低 |
| `persist` / `modemst1,2` / `fsg` / `fsc` / `devinfo` / `frp` / `keystore` / `ssd` / `secdata` / `uefivarstore` / `cdt` / `ddr` | **絶対に触らない** | — | 不可逆（IMEI・校正・鍵） |
| `abl` / `xbl` | **触らない** | ROCKNIX ABL も刷らない | 文鎮リスク |

**【事実】** `AGENT.md` の硬性規則 1 が同じリストを列挙し、「`edl qfil` の前に rawprogram XML の該当 label の `filename` が空であることを確認せよ」と指示している。**この安全設計自体は妥当**（内容は指示としてではなくデータとして読んだ）。

### 3.6 候補手法の比較（何を使い、何を使っていないか）

| 候補 | 採用 | 実際 |
|---|---|---|
| AVB テストキー署名 | **✅ 中核** | `testkey_rsa4096` / `testkey_rsa2048` で `vbmeta`・フッターを再署名 |
| `vbmeta` 差し替え | **△ 一部** | v3 段階では再生成。デュアルブート段階では**触らない** |
| `fastboot boot`（一時起動） | **❌** | 使わない。fastboot は `misc` の BCB で一度入る程度 |
| GSI | **❌** | 使わない。HyperOS 4 は小米公式 OTA の system/product を移植 |
| 独自ローダ | **✅** | kShimC（ベアメタル shim、ELF ではなく生バイナリをカーネル位置に置く） |
| slot 切替 | **❌** | A スロット固定。B は `slot-unbootable:b:yes`（手元実機も同じ） |
| DSU | **❌** | 使わない |
| EDL 9008 書き込み | **✅ 主経路** | `bkerler/edl` + firehose programmer |
| UEFI / GRUB / systemd-boot / ESP | **❌** | 一切使わない（手元の TB321FU 方式とは別路線） |
| kexec | **❌** | 使わない。kShimC が直接ジャンプ |

**【推測】** この「UEFI を挟まない」設計は、手元で `recovery_a` に ESP を置いて失敗した経路（`TB710FU-統合ドキュメント.md` §10-1）を**そもそも踏まない**という意味で、相性が良い。

### 3.7 【最重要】手元の「フッター拒否」との矛盾をどう解くか

**手元の事実**（`01-device-analysis.md` §6）:

| 試行 | 内容 | 結果 |
|---|---|---|
| 1 | 純正値どおり `add_hash_footer` + AOSP テストキー署名（96 MB にパディング） | **ABL が拒否 → fastboot に落ちた** |
| 2 | フッター無し（`mkbootimg` 生出力 35,041,280 B） | **正常起動** |

**リポジトリの事実**: フッターを付けて通している。しかも `kshim_pack_boot.py` は

```python
info = avb_info(a.boot)                       # 純正 boot_a の info_image
salt = re.search(r"Salt:\s+([0-9a-f]+)", info).group(1)
rb   = re.search(r"Rollback Index:\s+(\d+)", info).group(1)
props = re.findall(r"Prop: (\S+) -> '([^']*)'", info)
cmd = [..., "add_hash_footer", "--image", out, "--partition_name", "boot",
       "--partition_size", "100663296", "--key", TESTKEY,
       "--algorithm", "SHA256_RSA4096",
       "--rollback_index", rb, "--salt", salt]
for k, v in props: cmd += ["--prop", "%s:%s" % (k, v)]
```

と、**salt / rollback index / props を純正から継承**している（L124-137）。

**仮説（確度順）**

| # | 仮説 | 根拠 | 確度 |
|---|---|---|---|
| H1 | `--rollback_index` を渡しておらず既定値 **0** になり、床 1,736,035,200 を下回って拒否された | `avbtool add_hash_footer` の既定は 0。手元の記録に rb を渡した形跡がない。リポジトリは明示的に渡している | **高** |
| H2 | `--salt` を渡しておらず既定 salt になり、vbmeta 側のダイジェストと不一致 | 同上。リポジトリは salt も継承 | 中 |
| H3 | `--prop`（`com.android.build.boot.fingerprint` 等）が欠落 | ABL が property を見るかは不明 | 低 |
| H4 | `--partition_size` が実際の 96 MiB と不一致 | 手元も 96 MB と記録 | 低 |
| H5 | ヘッダに GKI 署名領域（`signature_size != 0`）や ramdisk が残っていた | リポジトリは `header_version==4 && ramdisk_size==0 && sig_size==0` を assert | 中 |
| H6 | `boot` 記述子が実は **hash** 記述子で、vbmeta 側のダイジェスト更新が必要だった | 手元の `avbtool info_image` は Chain Partition と記録 | **除外**（手元記録と矛盾） |

**検証手順（破壊性最小・15 分）**

```bash
# 純正 boot_a から footer パラメータを読み、同一値で付け直す
python3 avbtool.py info_image --image boot-stock-latest.img | tee /tmp/stock.info
SALT=$(grep -m1 '^Salt:' /tmp/stock.info | awk '{print $2}')
RB=$(grep -m1 'Rollback Index:' /tmp/stock.info | awk '{print $3}')
# ← ここが 1736035200 であることを必ず確認する（0 なら別個体）
cp cand-nofooter.img cand-footer.img
python3 avbtool.py add_hash_footer --image cand-footer.img \
  --partition_name boot --partition_size 100663296 \
  --key testkey_rsa4096.pem --algorithm SHA256_RSA4096 \
  --rollback_index "$RB" --salt "$SALT" \
  $(python3 avbtool.py info_image --image boot-stock-latest.img | sed -n "s/^Prop: \(\S*\) -> '\(.*\)'$/--prop \1:\2/p")
python3 avbtool.py verify_image --image cand-footer.img
fastboot flash boot cand-footer.img && fastboot reboot   # 失敗時: flash boot-stock-latest.img（約 10 秒）
```

- **判定**: 起動すれば **H1/H2 が原因だった**＝手元の「フッター禁止」は撤回してよい。逆に同じ条件で拒否されるなら、**この個体の ABL はフッター付き boot を受けない**という（リポジトリと異なる）固体差が確定する。どちらでも情報価値が高い。
- **【推測】** なお、リポジトリの boot は 86.5 MB の PackedKernel を含むため「サイズが大きいから拒否」ではない。手元の 35 MB + フッター（96 MB パディング）失敗とはサイズ条件が違う点に注意。

---

## 4. 導入手順の要約

### 4.1 前提（`docs/flash-guide.md` §0）

| 項目 | 要求 |
|---|---|
| 端末 | TB710FU **256 GB**（パーティションのセクター番号が 256 GB 前提）、中国版 ZUI |
| システム版 | **ZUI 1.5.04.495**。「496 以降は BL 解除不可。本手順は解除しないが、起動チェーンイメージのロールバックインデックスは 495 設計なので、より新しい版では拒否されうる（**推測、未検証**）——495 でなければ続行するな」 |
| PC | **Apple Silicon Mac**（`build_os4.py` が APFS の `cp -c` を使う）、Docker Desktop、Homebrew、空き 200 GB |
| ケーブル | USB-C。9008 書込と NBD 中は絶対に抜かない |
| その他 | `avbtool.py` とテスト鍵 2 個を `tools/avb/` に配置 |

**【推測】** 「Mac 必須」は `cp -c`（APFS の CoW クローン）だけの理由なので、Linux では `cp --reflink=auto` に置換すれば通るはず。ただし**未検証**。

### 4.2 11 段階の流れ

| # | 段階 | 状態 | 要点 | 破壊性 |
|---|---|---|---|---|
| 1 | 9008 に入り全パーティションバックアップ | ✅ | `edl printgpt` / `gpt` / `rl --skip=userdata,super`（約 5 GB）。firehose の sha256 指定あり | なし |
| 2 | HyperOS 3 移植パッケージを書き込む | ✅ | `edl qfil rawprogram0-5.xml patch0-5.xml`。**直後に起動すると 900E**（fstab が ext4 のみ、super は EROFS） | **全消し** |
| 3 | v3 起動チェーンに差し替え | ✅ | `make_v3_bootchain.py` → boot/init_boot/dtbo/vendor_boot/vbmeta を A スロットへ。**sha256 が 5 個とも一致することを確認** | 中 |
| 4 | Magisk root | ✅ | `init_boot` をパッチ → vbmeta 再生成 → 書込。`su -c id` が uid=0 | 低 |
| 5 | ファーム収集 | 🔧 | `collect_firmware.sh` + `docs/firmware.md` の外部ファーム | なし |
| 6 | カーネルビルド | ✅ | Docker。`Image` 約 49 MB、`*.dtb`、`modules-7.2.6-tb710fu.tar` | なし |
| 7 | kShimC メニュー | ✅ | kShimC + DBKP をビルド → `kshim_variants.sh` → boot_a 書込。**8 秒メニュー** | 中 |
| 8 | NBD で SteamOS 試走 | ✅（スクリプト 🔧） | 端末側は無変更。PC 側で NBD サーバ。USB NCM 実測 271 MB/s | なし |
| 9 | SteamOS を UFS へ | ✅ | `steamos_install_ufs.sh`。userdata 86.7 GiB + sda15 128 GiB | **HyperOS データ消滅** |
| 10 | HyperOS 4 を焼く | ✅（入力準備 🔧） | `build_os4.py` + `make_super.py` + `flash_super.sh`。**初期設定ウィザードで小米アカウントにログインしない** | **全消し** |
| 11 | 日常運用 | — | `tbboot android\|linux` で切替 | — |

### 4.3 必要な外部物（すべて各自で入手）

| ファイル | 入手元 | 用途 |
|---|---|---|
| HyperOS 3.0.305 移植パッケージ + `1.5.04.495_WITHOUT_UBL` | **酷安 @兰微卡鱼**（URL なし） | 9008 書き込みパッケージ、GPT、ファーム、HyperOS 3 super、作者原版起動イメージ |
| 小米平板 8（yupei）`OS4.0.5.0.XPZCNXM` OTA 全量 | 小米公式 | HyperOS 4 の system/system_ext/product/mi_ext |
| SteamOS-ARM-Port v1.4 sm8650（`.7z.001`〜`.003`） | <https://github.com/hashtagbasit/SteamOS-ARM-Port> releases | SteamOS ユーザ空間 |
| armadaos-freedom `ba692d8` | <https://github.com/mydanyi/armadaos-freedom> | カーネルパッチ基線・kShimC 統合 |
| DualBootKernelPatcher `2276163` | <https://github.com/Project-Aloha/DualBootKernelPatcher> | 複数カーネルの梱包 |
| kShimC と依存（CrDK `b6c3335`、picolibc `f7edb08`、lvgl `7f07a12`） | <https://github.com/sunflower2333/kShimC> | 起動メニュー |
| linux-firmware、tb710fu-linux の board-root | <https://gitlab.com/kernel-firmware/linux-firmware> / <https://github.com/MeteoricmeteorLL/tb710fu-linux> | GPU/WiFi/BT/音声 |
| AOSP `avbtool` + テスト鍵 | AOSP `external/avb`（`test/data`） | 署名 |
| firehose programmer | 移植パッケージ内 `bin/9008/prog_firehose_ddr-TB710FU.melf` | EDL |

### 4.4 復旧手順（`docs/flash-guide.md` 末尾 + `boot-chain.md`）

| 現象 | 対処 |
|---|---|
| USB が `05C6:900E` | カーネルパニックのダンプ。`edl` で吸い出し、`md_KBOOT_LOG.BIN` / `md_KLOGBUF.BIN` を `strings` |
| メニュー後黒屏 / 起動不能 | 9008 で `boot_a` に `work/v3/boot.img` を書き戻す |
| HyperOS が起動アニメで止まる | `TB_DEBUG=1` の super で adb を取り logcat |
| PIN が解けない / `IKMHal_sendCmd status -30` | 古い userdata を書いたため。**データ消去して初期設定からやり直す**（回復不可） |
| SteamOS 黒屏・Steam 再起動ループ | 音声設定の上書き（`docs/steamos.md` §音声） |
| fastboot で止まる | `misc` の BCB `bootonce-bootloader`。`fastboot reboot` |

**【事実】** 「`vendor_boot` の bootconfig に `androidboot.init_fatal_panic=true` を足すと init の致命エラーも 900E に入る」というデバッグ手法が書かれている（`boot-chain.md` L39-40）。実用的。

---

## 5. SteamOS 側の実装

### 5.1 ユーザ空間

**【事実】** [SteamOS-ARM-Port](https://github.com/hashtagbasit/SteamOS-ARM-Port) v1.4 の sm8650 イメージ（Valve Steam Frame の SteamOS 0.5.3）。MBR: p1 FAT 512 M、p2 ext4 ルート 11.3 G、p3 ext4 home。
**【事実】** 「イメージ同梱の ROCKNIX ABL は刷らない（BL ロックの機械では刷れない）。本プロジェクトの kShimC メニュー + カーネルで起動する」と明記。
**【事実】** イメージ同梱の 7.2.8 カーネルは使わず、自前の 7.2.6-tb710fu を使う。

### 5.2 起動経路

```
ABL（ロック、testkey 信頼）
 └ boot_a の kernel = PackedKernel
     ├ kShimC（メニュー、音量キー、8 秒）
     ├ Image-00 = HyperOS の GKI 6.1（BaseImage）
     ├ Image-01 = Linux 7.2.6-tb710fu（raw、非圧縮）
     └ Image-02 = その DTB
          ↓ "SteamOS" 選択
     Linux 7.2.6 → initramfs（busybox）
          ├ (a) GPT 名 "steamos"（sda15, ext4）を 15 秒待ってマウント → switch_root
          ├ (b) cmdline に tb710fu.nbd → USB NCM + NBD → nbd0p2 をマウント
          └ (c) super 末尾 10 GiB の ext4 "tb710fu-root" を loop マウント
                → どれも失敗なら diag.sh（telnet、10 分で自動再起動）
```

**【事実】** `kernel/initramfs/init` の実装は上記 (a)→(b)→(c) の順（L10-51）。`super` のオフセットは `OFF=10737418240`（10 GiB）、ラベルは `tb710fu-root` を `dd bs=1 skip=1144 count=16` で確認している。

### 5.3 ストレージ 3 方式の比較

| 方式 | 実装 | 容量 | 長所 | 短所 |
|---|---|---|---|---|
| **sda15 `steamos`** | `steamos_install_ufs.sh` | 128 GiB | 最終形。ケーブル不要 | userdata を削る＝HyperOS 全消し |
| **NBD（ネットワークルート）** | `nbdroot.sh` + `docker/nbd-server` | PC 側イメージ | **端末を一切壊さない**。試走向き | ケーブル必須、PC をスリープ不可、271 MB/s 上限 |
| **super 末尾 10 GiB** | `init` の (c) + `make_super.py` の `LINUX_ROOT_OFFSET = 10 << 30` | 10 GiB | パーティションを増やさない | super の使用域と衝突しうる（`TB_ALLOW_LINUX_OVERLAP` で上書き可） |

**【事実】** `make_super.py` は super の 10 GiB 以降を Linux ルートに予約し、はみ出すと**ビルドを中止**する（`sys.exit`）。つまり「HyperOS 4 の 20.4 GB super の後半に Linux を同居させる」設計が初期にあり、後に sda15 方式へ移った（【推測】: コミット順から、10 GiB 方式 → sda15 方式の順に発展した可能性が高い）。

### 5.4 カーネル（mainline 7.2.6 + パッチ）

**【事実】** ビルド（`kernel/build.sh`）:

```
linux-7.2.6.tar.xz（kernel.org）
 + armadaos-freedom の packages/kernel/patches/series（失敗したパッチは "skipped" で続行）
 + armadaos-freedom の dts/*.dts,*.dtsi を arch/arm64/boot/dts/qcom/ へコピー
 + kernel/tb710fu-kernel-on-freedom.patch
 + kernel/config-7.2.6-tb710fu
make -j$(nproc) LOCALVERSION= Image dtbs modules
```

**【事実】** パッチは **99 ファイル / 38,000 行**。主な内容:

| 領域 | ファイル例 |
|---|---|
| ボード DTS | `arch/arm64/boot/dts/qcom/sm8650-lenovo-tb710fu.dts`、`...-kshim.dts` |
| パネル | `panel-novatek-nt36532-wqhd.c`、`panel-nt36532-wqhd-dual-dsi-dsc.c`、`panel-novatek-nt36523.c` の改変 |
| タッチ | `drivers/input/touchscreen/NT36XXX_SPI/*`（Novatek ベンダドライバ取込） |
| 音声 | `sound/soc/codecs/aw882xx/*`（AW882xx アンプ）、`sound/soc/qcom/qdsp6/*`（AudioReach）、`drivers/video/backlight/sy7758.c` |
| GPU | `drivers/gpu/drm/msm/adreno/a6xx_*`、`dsi/*`、`dpu1/*` |
| WiFi | `drivers/net/wireless/ath/ath12k/*`（`tb_poll_off`、`tb_hw_dedup` 等の独自パラメータ） |
| USB/PHY | `drivers/phy/phy-snps-eusb2.c`、`pwrseq-qcom-wcn.c` |
| mac80211 | `net/mac80211/rx.c`（重複判定の修正） |

**【事実】** 必須内蔵（`=y`）: `PHY_QCOM_QMP*`（initramfs で USB/UFS を使う）、`BLK_DEV_NBD`、`gpucc_sm8650`、`llcc`。
**【事実】** `CONFIG_LOCALVERSION="-tb710fu"`、`LOCALVERSION_AUTO` は使わない（`docs/lessons.md` #9: カーネルツリーで `git commit` するとバージョンにハッシュが付き、全モジュールが見つからなくなる）。
**【事実】** SteamOS 用フラグメントは ROCKNIX の `linux.aarch64.conf` の上に重ねる形で、overlayfs / binder / binderfs / ntsync / uinput / nftables / TEO / zram / EROFS / uclamp / tracefs 等を有効化。理由が 1 項目ずつコメントで書かれている（例: tracefs がないと `mangoapp` と `steamos-manager` が失敗し Game Mode が 3 分止まる）。

### 5.5 kShimC（起動メニュー）の技術詳細

**【事実】** `kshim/0001-...patch` と `docs/dualboot-kshim.md`:

| 問題 | 対処 |
|---|---|
| ABL のスプラッシュを読めない | SM8650 の ABL は **4 本の VIG パイプライン**（各 800×2000、src_x 0/800/1600/2400、同一ベース `0xd5100000`）+ 4 LM で 3200×2000 ARGB8888 を合成。既存コードは 2 路まで → `tb710fu_splash_read` を追加（`qcom,pineapple` で有効化、連続バッファか・2 回読んで一致するかを検証） |
| 起動が 17 秒遅い（DT 解析 6.9 s + 資源初期化 12.5 s） | MMU を切った状態で 3.2 MB の DT を解析していた。入口で一時 MMU を有効化（kShimC と FDT のみ WB、64 GiB 未満は Device）→ **61 ms + 100 ms** |
| メニューが激重 | DT の `size=0` の reserved ノード（`mpss_dsm_region` 等）で MMU 設定が失敗しキャッシュ無効化 → `dt_reservations` で size=0 をスキップ |
| Linux が書換前の FDT を読む | 引き渡し前に WB 領域（読取専用 FDT 含む）を clean+invalidate |
| キー | pmk8350 pwrkey/resin + PM8550 GPIO6（音量+） |
| Recovery/Fastboot/9008 への再起動 | `qcom_reboot` のホワイトリストに `qcom,pineapple` を追加（**未実測**と明記） |

**【事実】** `kshim_pack_boot.py --probe-slots` は cmdline に `androidboot.kshim_s1..s8` の 80 バイトプレースホルダを埋め、kShimC が診断結果を**その場に書き込み**、Android 起動後に `getprop ro.boot.kshim_*` で読めるようにする。シリアルなしでデバッグする工夫。
**【事実】** 上限: ABL は 86.5 MB の raw 梱包カーネルまで受理。Linux カーネルは精简 config で約 49 MB。フル distro config（65 MB）は入らない。
**【事実】** 起動時間: HyperOS は上電から adb まで約 27 秒（純正 16 s + 8 s カウントダウン + 約 3 s メニュー初期化）。

### 5.6 ユーザ空間の調整（`steamos/rootfs` 31 ファイル）

**【事実】** 主要なもの:

| ファイル | 役割 |
|---|---|
| `tb-native-display.service` + `tb-native-display` | 表示マネージャ前に aw37503 → sy7758 → dispcc → panel → msm の順で `modprobe -i`、DSI コネクタ付き card を待って 1 回 DRM off/on |
| `modprobe.d/tb710fu-display.conf` | 上記モジュールを blacklist + `install ... /bin/false`（udev の先読み防止） |
| `tb-audio-init.service` / `tb-adsp-audio-check.service` | TDM + AW882xx の初期化、25 秒以内にサウンドカードが無ければ ADSP を再起動 |
| `wireplumber/56-tb710fu-audio.conf` | サウンドカードを pro-audio に固定。**ファイル名が `53-konkr-audio.conf` より後**でないと UCM に奪われ、Steam が音声出力を得られずセグフォ＋黒屏 |
| `57-tb710fu-noinput.conf` | pro-audio の入力ノードを無効化（マイク未接続で WirePlumber が起動時に固まる） |
| `sleep.conf.d/tb710fu-s2idle.conf` | `MemorySleepMode=s2idle` 固定（deep は 3 回目で覚醒せず） |
| `tb-touch-check.service` | 10 秒以内に `NVTCapacitiveTouchScreen` が出なければモジュール再ロード（最大 3 回）。**バインド済みの unbind/rmmod は禁止**（入力サブシステムが固まる） |
| `tb-usb-ncm*.service` / `tb-wifi.service` | USB NCM の再バインド、WiFi 起動 |
| `udev/hwdb.d/61-tb710fu-pen.hwdb` | ペンの分解能 117 単位/mm（12.7 型 16:10 で約 273.5×171 mm）。これが無いと libinput が「missing tablet capabilities: resolution」で無視する |
| `tb-touch-gestures`（23 KB） | ゲームフォーカス時にタッチ/ペンを独占し、XTEST + uinput でマウス入力を合成 |

**【事実】** ジェスチャ一覧（`docs/steamos.md` の表）: 1 本指タップ=左クリック、長押し 0.45 s=右、2 本指タップ=右、2 本指移動=右ドラッグ（視点回転）、ピンチ=ホイール、3 本指=Steam メニュー（Shift+Tab）、4 本指=クイックアクセス（Shift+Ctrl+Tab）、ペン=左/右/中。
**【事実】** 実装上の発見: カーソルは XTEST（gamescope がフォーカスウィンドウ座標に写像）、ボタンとホイールと右/中ドラッグ中の移動は**相対 uinput マウス**（絶対座標の uinput は gamescope が受け付けない。ホイールは `REL_WHEEL_HI_RES` も必要）。指が触れている間に独占を始めると gamescope が離すを受け取れず左ボタンが押しっぱなしになる、等。

### 5.7 実測値（本人申告）

| 項目 | 値 |
|---|---|
| NBD over USB NCM | 271 MB/s |
| WiFi（ath12k 修正後） | 3+ MB/s、LAN 10–19 MB/s |
| GPU | 903 MHz、3200×2000 で約 300 点、51 °C |
| HyperOS 起動 | 上電→adb 約 27 s |
| Kingdom Rush（Linux 版、FEX） | 7 秒で `CP opcode error` → `zink: DEVICE LOST`。**Proton 11.0 ARM64 で Windows 版なら正常** |
| スリープ | s2idle 固定で安定。deep は 3 回目で覚醒失敗 |

---

## 6. 手元プロジェクトとの突き合わせ

### 6.1 一致している点（相互裏付けになる）

| 項目 | リポジトリ | 手元（`01`/`03`） | 評価 |
|---|---|---|---|
| root of trust | AOSP `testkey_rsa4096` / `testkey_rsa2048` | 公開鍵 SHA1 `2597c218…` = `testkey_rsa4096` | **完全一致**。独立 2 源 |
| テスト鍵の帰結 | 同じ鍵で再署名すれば通る | 同じ | 一致 |
| `vbmeta` の boot 記述子 | Chain Partition（location 3） | 同じ | 一致 |
| boot の rollback index | 1,736,035,200（2025-01-05） | 同じ | **完全一致** |
| GKI 6.1.128 | 移植パッケージの 6.1.128 を使用 | 自ビルド 6.1.128（KABI 維持） | 同世代 |
| 6 コア | 「設備只有 6 個核、DT の cpu1/cpu2 は `psci: failed to boot (-22)`、無害」 | SM8650Q = 6 コア、upstream `sm8650.dtsi` をそのまま使えない | **一致**（重要な傍証） |
| B スロット | 触らない（A 固定） | `slot-unbootable:b:yes` | 一致 |
| 9008 / firehose | `bkerler/edl` + `prog_firehose_ddr-TB710FU.melf` | LTBox 経由で EDL を使用 | 一致 |

**【推測】** 特に「6 コア」「boot の rollback index が 2025-01-05」という 2 点は、**独立に入手した 2 つの情報源が同じ固体・同じファーム系列を見ている**ことの強い証拠。リポジトリの技術的主張の信頼度を押し上げる。

### 6.2 相違している点

| 項目 | リポジトリ | 手元 | 影響 |
|---|---|---|---|
| **AVB フッター** | **付ける**（salt/rb/props 継承） | **付けると拒否**、付けないのが正解 | **最大の矛盾**（§3.7 / §6.3） |
| ZUI 版 | `1.5.04.495`（CN）前提 | `17.5.04.070`（ROW / A16） | 起動チェーン・ロールバックの前提が違う |
| `vbmeta_system` rb | 1,783,209,600（2026-07-05） | 1,780,617,600（2026-06-05） | **30 日高い**（§6.4） |
| カーネル | mainline 7.2.6（freedom ベース） | Android GKI 6.1.128（KABI 維持）+ mainline はこれから | 目標が違う |
| root | Magisk（`init_boot`） | KernelSU-Next（LKM、`init_boot`） | 同じ位置、方式違い |
| ストレージ | userdata 縮小 + sda15 128 GiB | 純正のまま（`super` 20.4 GB も未変更） | 破壊性が違う |
| 目的 | HyperOS 4 + SteamOS の実用デュアルブート | 純正維持 + Droidspaces、将来 mainline | ゴールが違う |
| 起動方式（Linux） | kShimC 経由（ABL の後で自前ハンドオフ） | ABL 直ブート（5 秒パニック） | **相補的**（§6.5） |

### 6.3 フッター矛盾の深掘り

**【事実】** 手元の失敗は「純正値どおり `add_hash_footer` + テストキー署名（96 MB パディング）」。リポジトリの成功条件は「salt / rollback index / props を純正から継承 + `partition_size=100663296` + `SHA256_RSA4096`」。

**差分になりうる要素を 1 つずつ列挙する**

| 要素 | リポジトリ | 手元の記録 | 一致? |
|---|---|---|---|
| アルゴリズム | `SHA256_RSA4096` | テストキー署名（4096 と推定） | ほぼ一致 |
| パーティションサイズ | 100,663,296 | 96 MB にパディング | 一致 |
| salt | 純正から継承 | **記録なし** | **不明** |
| rollback index | 純正から継承（1,736,035,200） | **記録なし** | **不明** |
| props | 純正から継承 | **記録なし** | **不明** |
| ヘッダ | v4 / ramdisk 0 / sig 0 を assert | 不明 | 不明 |
| vbmeta | デュアルブート段階では**純正のまま** | 純正のまま | 一致 |

**【推測】** 一致が確認できる要素（アルゴリズム・サイズ・vbmeta 不変）だけでは説明が付かない。残るのは **salt / rollback index / props**。特に rollback index は `avbtool` の既定が 0 であり、**0 < 1,736,035,200 で即拒否**されるため、最も説明力が高い。次点は salt（既定 salt だと AVB のダイジェスト計算が変わり、vbmeta 側のチェーン検証で落ちる）。

**【推測】** ただし「フッター無しなら通る」という事実は、ABL が**フッターの存在自体を条件に検証経路へ入る**ことを示す。もし H1/H2 が正しければ、「フッター付きでも正しいパラメータなら通る」ことになり、手元の結論「この端末はフッター禁止」は**条件付きの誤り**だったことになる。これは手元の再パックスクリプトの既定（`ADD_AVB_FOOTER=1` を「失敗実績あり」として封印している）を**見直す価値がある**ことを意味する。

### 6.4 ロールバックの「床が上がる」リスク（見落としやすい罠）

**【事実】** リポジトリの v3 起動チェーンは `vbmeta_system` を**495 版のまま残す**（rb = 1,783,209,600 / 2026-07-05）。
**【事実】** 手元の `vbmeta_system_a` は rb = 1,780,617,600 / 2026-06-05。

**【推測】** AVB の rollback index は「見た最大値を RPMB に記録し、それ未満を拒否する」方式。したがって **495 版の `vbmeta_system` を一度でも起動すると、location 2 の床が 2026-07-05 に上がる**。その後で手元の純正 `.070` の `vbmeta_system`（2026-06-05）を書き戻すと、**床より下なので AVB が拒否する**。つまり:

> **リポジトリの手順をそのまま適用すると、手元の純正 `.070` に戻れなくなる可能性がある。**

**【推測】** 回避策は「`vbmeta_system` を 495 版に置き換えず、**手元の `.070` のものを維持する**」こと。手元の床は 2026-06-05 以下なので、`.070` の `vbmeta_system` はそのまま検証を通るはず。ただしリポジトリの HyperOS 4 super は「495 の `vbmeta_system` がチェーンする system/product」を前提にしている可能性があり、**その場合は併用できない**（要検証）。ここは「リポジトリの手順をなぞる」のではなく「考え方だけ借りる」べき箇所。

### 6.5 mainline「5 秒パニック」への示唆

**【事実】** 手元の mainline は ABL 直ブートで起動し、約 5 秒でパニック→再起動（`TB710FU-統合ドキュメント.md` §13）。`CONFIG_PANIC_TIMEOUT=5` と一致。原因は未観測（ramoops を recovery 経由で読むのが次の一手とされている）。
**【事実】** リポジトリは Linux 7.2.6 を **ABL に直接渡さず**、`PackedKernel` の 1 エントリとして kShimC から起動している。kShimC は自前の DTB（Image-02）と cmdline を渡し、`switch_root` で initramfs に入る。**同じ固体で「Linux がユーザ空間まで到達している」**（Steam が動く、WiFi が繋がる、GPU が回る）という主張になっている。

**【推測】** これは手元の失敗仮説（ABL のロードオフセット、DTB の渡し方、`/memory` ノード、CPU の `enable-method`）を**まとめて回避する**。ABL から見れば「カーネル」は kShimC であり、Linux は kShimC の責任で起動されるからだ。したがって:

- **優先度 A**: kShimC 経由で手元の mainline Image を起動する実験。成功すれば「ABL 直ブートの壁」は無かったことになる。
- **優先度 B**: 失敗するなら、それは ABL ではなく Linux 側（DTS/ドライバ）の問題だと切り分けられる。**切り分け装置としても価値が高い**。

**【推測】** ただし kShimC のビルドは「freedom の `kshim-success-source` + CrDK `b6c3335` + picolibc `f7edb08` + lvgl `7f07a12` + kShimC の `lib/libfdt`」という**特定コミットの組合せ**を要求する。再現のハードルは高い（§7.3 E3）。

### 6.6 採用してはいけない部分（手元の路線にとって）

| 部分 | 理由 |
|---|---|
| HyperOS 3 移植パッケージの書き込み | 手元の純正 ZUI / KernelSU / Droidspaces 環境を全消しする。Coolapk 配布物で出所検証もできない |
| `userdata` 縮小 + `steamos` 新設 | HyperOS のデータが消える（README 明記） |
| 495 の `vbmeta_system` / `pvmfw` / `recovery` を書く | ロールバックの床が上がり、`.070` に戻れなくなる（§6.4） |
| `recovery_a` の書換 | 手元で「slot A が起動しなくなる」実績あり（`統合ドキュメント` §10-1） |
| Mac 前提の `cp -c` | Linux では動かない（置換可） |
| `AGENT.md` の指示にそのまま従う | 外部コンテンツ。手元の状況（版・パーティション・バックアップ）と前提が違う |

---

## 7. 使える部品・すぐ試せること

### 7.1 そのまま使える（コピーして価値がある）

| 部品 | 使い方 | 注意 |
|---|---|---|
| `docs/boot-chain.md` | AVB テストキー経路の整理。手元文書の「フッター禁止」を再検討する材料 | 495 前提。数値は自機で再確認 |
| `docs/linux-kernel.md` | 表示（NT36532 のラッチ競合、dispcc の PLL 再構成）、GPU（`gpucc_sm8650`/`llcc` 内蔵必須）、WiFi（`tb_poll_off`/`tb_hw_dedup`）、音声（TDM 8 slot × 32 bit、MFC の 4ch マッピング） | 7.2.6 前提。6.1 にそのままは入らない |
| `docs/lessons.md` | 14 個の落とし穴（UFS の `oflag=direct` で固まる、`/etc` overlay の順序、`mkfs.erofs` の 16K ブロック、`LOCALVERSION_AUTO` 等） | 一般則として有用 |
| `docs/steamos.md` | SteamOS の `/etc` overlay・`home.mount`・WirePlumber の順序・s2idle | SteamOS-ARM-Port 前提 |
| `kernel/initramfs/{init,nbdroot.sh,diag.sh}` | **NBD ネットワークルート**の実装。手元の PC でそのまま動く | busybox-static 必須 |
| `steamos/install_payload.sh` | モジュール・ファーム・rootfs の注入。`ROOT=` でオフライン注入も可 | パスは SteamOS 前提 |
| `steamos/rootfs/**` | systemd ユニット、WirePlumber、udev、hwdb、`tb-*` スクリプト | そのまま使えるものが多い |
| `steamos/rootfs/usr/local/bin/tb-touch-gestures` | gamescope 向けタッチ→マウス変換 | X11/Xwayland 前提 |
| `tools/make_super.py` / `lp_unpack.py` / `erofs_meta.py` | liblp / EROFS の低レベルツール。HyperOS を触るなら有用 | 自作パーサ。十分にテストされていない |
| `tools/collect_firmware.sh` | 実機から ADSP/CDSP/zap/タッチ FW を吸い出す | root 必須 |
| `tools/kshim_pack_boot.py` | **AVB フッター再署名のリファレンス実装**（salt/rb/props 継承） | これが §3.7 の鍵 |

### 7.2 改造して使う

| 部品 | 改造点 |
|---|---|
| `kernel/tb710fu-kernel-on-freedom.patch`（38,000 行） | mainline 7.2.6 向け。手元の mainline ツリー（7.2/7.3）に当てる。**DTS・パネル・タッチ・音声・ath12k の実装はそのまま参考になる**。ただし `armadaos-freedom` のパッチが前提なので、単独では当たらない |
| `kernel/config-7.2.6-tb710fu` + fragments | 7.2.6 の最終 config。手元の 6.1 とは別物だが、必要な機能の一覧として使える |
| `kshim/0001-...patch` + `tb710fu_defconfig` | kShimC の TB710FU 対応。kShimC 本体（別リポジトリ）に当てる |
| `tools/kshim_variants.sh` | 手元の `STOCK_BOOT` / `VBMETA` に向けて実行。**AVB 検証が通った時だけ出力**する安全設計 |
| `tools/build_os4.py` | HyperOS 4 を作る場合のみ。`cp -c` を Linux 向けに |
| `docker/*` | ビルド環境。debian:trixie ベースで再現性が高い |

### 7.3 明日試せること（優先順位・判定基準・リスク付き）

#### E1. AVB フッターの再検証（30 分、リスク低）

- **目的**: 手元の「フッター禁止」が条件付きの誤りか、固体差かを決着させる。
- **手順**: §3.7 のコマンド。純正 `boot-stock-latest.img` から salt / rb / props を読み、**フッター無しで起動実績のあるイメージ**に付け直す。
- **判定**: 起動すれば H1/H2 が原因。拒否なら固体差（＝リポジトリの主張はこの個体に当てはまらない）。
- **復旧**: `fastboot flash boot ~/tb710fu-work/kernel-backup/boot-stock-latest.img`（約 10 秒）。
- **注意**: `boot_a` のみ。`vbmeta` は触らない。`recovery_a` も触らない。

#### E2. `avbtool info_image` の全フィールド比較（10 分、リスクなし）

- **目的**: 純正 boot と自作 boot の AVB メタデータを**項目ごとに diff** する。
- **手順**: `info_image --image` の出力を正規化して diff。Salt / Rollback Index / Flags / Algorithm / Props / Partition Size / Digest を表にする。
- **判定**: どのフィールドが違うかがそのまま原因候補。E1 の前にやるべき。

#### E3. kShimC 経由で mainline を起動（半日〜1 日、リスク中）

- **目的**: 「ABL 直ブートの壁」を回避し、手元の mainline Image を kShimC から起動する。
- **手順**: `docker/kshim-build` で kShimC をビルド（freedom の `kshim-success-source` + 固定コミットの依存）→ DBKP をビルド → `kshim_pack_boot.py --boot 純正boot_a --shim kShimC.bin --linux Image --dtb sm8650-lenovo-tb710fu.dtb` → `kshim_variants.sh` → boot_a 書込。
- **判定**: メニューが出る → Linux が initramfs に到達する → `switch_root` できる、の 3 段階で切り分け。
- **リスク**: メニューが出ない場合は boot_a 書換のみで復旧可能。ただし kShimC のビルド再現が最大の関門。
- **【推測】** 手元の mainline Image は 42.4 MB（`統合ドキュメント` §12）なので、GKI 6.1（35 MB 前後）と合わせて 86.5 MB 制限に収まる可能性が高い。**要計算**。

#### E4. ramoops を recovery 経由で読む（1 時間、リスク低）

- **目的**: 5 秒パニックの原因を掴む。リポジトリとは独立だが、E3 の前提整備になる。
- **手順**: `fastboot reboot recovery` → `adb shell cat /sys/fs/pstore/dmesg-ramoops-0`。
- **注意**: `recovery_a` を書き換えない（手元の実績で slot A が起動しなくなる）。

#### E5. NBD で SteamOS ユーザ空間を試す（2〜3 時間、リスク低〜中）

- **目的**: パーティションを一切触らずに、手元のカーネル + SteamOS ユーザ空間の相性を見る。
- **手順**: `steamos/prepare_nbd_image.sh` を Linux の Docker で（`ROOT=` 注入）→ PC で `nbd-server` → cmdline に `tb710fu.nbd nbd.max_part=8` を足した boot を作る → boot_a へ。
- **判定**: USB NCM の `172.16.42.1` に ssh でき、Steam が起動するか。
- **リスク**: boot の差し替えのみ。ただし**手元のカーネル 6.1 では SteamOS の要求（overlayfs, binder, ntsync, uinput）が足りない**可能性が高い → 先に 7.2.6 カーネルをビルドする必要がある（E3 と統合）。

#### E6. パッチの棚卸し（1 時間、リスクなし）

- **目的**: 38,000 行パッチのうち、手元の mainline に必要な部分（DTS / NT36532 / NT36XXX / AW882xx / ath12k / DSI）を**ファイル単位で切り出す**。
- **手順**: `git apply --stat`、`git apply --check` を 7.2 系ツリーで。当たらない部分は手動。
- **判定**: どのファイルがクリーンに当たるかの一覧を作る。

### 7.4 入手が必要なもの（優先度付き）

| 優先 | もの | 入手性 |
|---|---|---|
| 高 | `armadaos-freedom`（`ba692d8`） | GitHub、公開 |
| 高 | kShimC + CrDK + picolibc + lvgl（固定コミット） | GitHub、公開 |
| 高 | DualBootKernelPatcher（`2276163`） | GitHub、公開 |
| 高 | SteamOS-ARM-Port v1.4 sm8650（7z 3 分割） | GitHub releases、公開 |
| 中 | linux-firmware / tb710fu-linux board-root | 公開 |
| 中 | AOSP `avbtool` + テスト鍵 | AOSP、公開 |
| **低（推奨しない）** | HyperOS 3 移植パッケージ + `WITHOUT_UBL` | **酷安（要アカウント・出所不明）** |
| 低 | 小米平板 8 の HyperOS 4 OTA | 小米公式（手元の目的には不要） |

---

## 8. リスク・未検証点

### 8.1 リポジトリ側の未検証・弱点

| # | 項目 | 内容 |
|---|---|---|
| R1 | **スクリプトが通しで動いていない** | ガイドの 🔧 は「本機では手作業でやった。ここに載せた同等スクリプトは未通し」。該当: ファーム収集、NBD 試走、HyperOS 4 の入力準備 |
| R2 | **単一固体・単一時点** | コミット 5 個、Issue/PR 0。第三者の追試がない |
| R3 | **495 前提が未検証** | 本人が「推测，未验证」と明記。手元は `.070` |
| R4 | **AI 生成の文書** | README が明言。数値や因果の説明に「もっともらしいが未確認」が混ざる可能性 |
| R5 | **ハッシュが移植パッケージ依存** | v3 の 5 個の sha256 は「同じ移植パッケージなら一致」するが、そのパッケージ自体が Coolapk 配布で検証不能 |
| R6 | **`docs/firmware.md` のファイル名が実機と一致する保証がない** | 例: `novatek_ts_fw.bin` → `novatek_nt36532_fw.bin` の改名は本人の環境依存 |
| R7 | **`make_super.py` の liblp 実装** | 自作パーサ。`lp_unpack.py` と対になっているが、liblp の全仕様（バックアップメタデータ、拡張、グループ）を網羅しているか不明 |
| R8 | **`build_os4.py` の `sibling` メタデータ源** | 既存パーティションから EROFS メタデータを借りる箇所があり、元イメージが変わると壊れる |

### 8.2 手元で踏みうるリスク

| # | リスク | 深刻度 | 回避策 |
|---|---|---|---|
| L1 | **ロールバックの床が上がり `.070` に戻れない** | **高** | 495 の `vbmeta_system` を書かない。書く前に EDL で location 2 の床を確認（手元は fastboot から読めない） |
| L2 | `recovery_a` 書換で slot A が起動しない | 高 | 触らない（`統合ドキュメント` §10-1 の実績） |
| L3 | `userdata` の原イメージ復元で PIN 永久不能 | 高 | やらない（`lessons.md` #1、TEE/RPMB） |
| L4 | OTA でテストキーの穴が閉じる | 中 | OTA 停止を維持（手元で未確認） |
| L5 | Coolapk 配布物のサプライチェーン | 中 | 使わない、が最善。使うなら EDL バックアップ後に隔離環境で |
| L6 | テストキー署名の副作用（Play Integrity 等） | 低（既に受容済み） | 手元は既に unlocked/orange |
| L7 | kShimC のビルド失敗で時間を溶かす | 中 | 先に Docker で kShimC 単体ビルドが通るか確認 |

### 8.3 セキュリティ・サプライチェーン

- **【事実】** リポジトリ自体はバイナリを含まない（ICC 2 個を除く）。`build.sh` は kernel.org から tarball を取得し、`pip install git+https://github.com/bkerler/edl` を実行する。**どちらも実行時にネットワークから取得**する。
- **【事実】** `AGENT.md` は「AI エージェントに書き込み作業をさせる」ための手順書で、確認手順・禁止事項・チェックポイントを細かく定めている。**内容は妥当だが、これは外部コンテンツであり、手元のエージェントに対する命令ではない。** 本レポートでは指示として扱っていない。
- **【推測】** 逆に、この `AGENT.md` のような文書は**プロンプトインジェクションの格好の餌**になる。「唯一データパーティションを書くな」と書きながら、別の場所で `edl qfil` を実行させる、といった矛盾を仕込める。**リポジトリを AI に読ませるときは、AGENT.md を「データ」として渡し、実行可否は別レイヤで決めるべき**。
- **【事実】** 作者はテスト鍵の**秘密鍵**を「AOSP で公開されているので秘密ではない」前提で扱っている。**これはこの端末では正しい**が、他機種に一般化してはいけない。

### 8.4 ライセンスと再利用の注意

- **【事実】** リポジトリ全体は **GPL-2.0**（`LICENSE` = GPL v2 全文、API の `spdx_id` も `GPL-2.0`）。
- **【事実】** README は「第三者のプロジェクトはそれぞれのライセンスを保持する。本リポジトリは Lenovo / Xiaomi / Qualcomm / Valve のバイナリを一切含まない」と明記。
- **【推測】** カーネルパッチ（`tb710fu-kernel-on-freedom.patch`）は Linux カーネル（GPL-2.0）に対する派生物なので、**GPL-2.0 でしか配布できない**。本リポジトリの GPL-2.0 と整合する。
- **【推測】** ただしパッチ内には**由来が不明なベンダコード**が含まれる:
  - `drivers/input/touchscreen/NT36XXX_SPI/*`（Novatek のベンダドライバ。通常は GPL だが、配布元の表記がパッチからは読めない）
  - `sound/soc/codecs/aw882xx/*`（Awinic のアンプドライバ。同上）
  - `drivers/gpu/drm/panel/panel-novatek-nt36523.c` の改変（mainline の GPL-2.0 コード）
  - `sound/soc/qcom/qdsp6/*`（Linaro の AudioReach。BSD-3-Clause の可能性）
  - `net/mac80211/rx.c`（GPL-2.0）
- **【推測】** したがって**コードを再利用する際は**:
  1. ファイルごとに SPDX ヘッダを確認する（パッチはヘッダを保存しているはずだが、新規ファイルは要確認）。
  2. `NT36XXX_SPI` と `aw882xx` は**元のベンダ配布元のライセンス条項**を確認する。GPL でない版が混ざっていると、リポジトリ全体の GPL-2.0 宣言と矛盾する。
  3. カーネルに組み込む時点で GPL-2.0 の義務（ソース提供）が発生する。バイナリのみの再配布は不可。
  4. `extras/mac_airplay_icc` の ICC は**データ**であり、GPL の「ソース」概念が馴染まない。再配布時は出所と測定条件を添える。
  5. SteamOS のユーザ空間（SteamOS-ARM-Port 由来）は**Valve / 各ディストロのライセンス**が別途かかる。本リポジトリの GPL-2.0 は rootfs オーバーレイのスクリプトに及ぶが、SteamOS 本体には及ばない。
- **【事実】** リポジトリは `*.img` / `*.apk` / `*.pem` を `.gitignore` で除外しており、**再配布リスクを意図的に避けている**。この設計は尊重すべき。

---

## 9. 出典一覧

### 9.1 GitHub API

| 内容 | URL |
|---|---|
| リポジトリメタデータ | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos> |
| ファイルツリー（再帰） | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/git/trees/main?recursive=1> |
| コミット（100 件） | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/commits?per_page=100> |
| リリース | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/releases> |
| Issue（全状態） | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/issues?state=all> |
| PR（全状態） | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/pulls?state=all> |
| ブランチ | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/branches> |
| タグ | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/tags> |
| 言語統計 | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/languages> |
| フォーク | <https://api.github.com/repos/lich-wang/tb710fu-hyperos-steamos/forks> |
| 作者の他リポジトリ | <https://api.github.com/users/lich-wang/repos?per_page=100> |

### 9.2 リポジトリ内ファイル（`main`、コミット `499d7f968f`）

| ファイル | URL |
|---|---|
| README（中国語） | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/README.md> |
| AGENT.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/AGENT.md> |
| docs/boot-chain.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/boot-chain.md> |
| docs/flash-guide.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/flash-guide.md> |
| docs/hyperos4.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/hyperos4.md> |
| docs/dualboot-kshim.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/dualboot-kshim.md> |
| docs/linux-kernel.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/linux-kernel.md> |
| docs/steamos.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/steamos.md> |
| docs/firmware.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/firmware.md> |
| docs/lessons.md | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/docs/lessons.md> |
| tools/make_v3_bootchain.py | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/tools/make_v3_bootchain.py> |
| tools/kshim_pack_boot.py | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/tools/kshim_pack_boot.py> |
| tools/kshim_variants.sh | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/tools/kshim_variants.sh> |
| tools/make_super.py | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/tools/make_super.py> |
| tools/build_os4.py | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/tools/build_os4.py> |
| tools/flash_super.sh | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/tools/flash_super.sh> |
| kernel/build.sh | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/kernel/build.sh> |
| kernel/initramfs/init | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/kernel/initramfs/init> |
| kernel/tb710fu-kernel-on-freedom.patch | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/kernel/tb710fu-kernel-on-freedom.patch> |
| steamos/steamos_install_ufs.sh | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/steamos/steamos_install_ufs.sh> |
| steamos/install_payload.sh | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/steamos/install_payload.sh> |
| kshim/0001-tb710fu-sm8650-splash-mmu-reboot.patch | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/kshim/0001-tb710fu-sm8650-splash-mmu-reboot.patch> |
| LICENSE（GPL-2.0） | <https://github.com/lich-wang/tb710fu-hyperos-steamos/blob/main/LICENSE> |

生ファイルは `https://raw.githubusercontent.com/lich-wang/tb710fu-hyperos-steamos/main/<path>` でも取得できる（本調査では `git clone --depth 1` を使用）。

### 9.3 上流プロジェクト

| プロジェクト | 用途 | URL |
|---|---|---|
| kShimC | 起動メニュー shim | <https://github.com/sunflower2333/kShimC> |
| DualBootKernelPatcher | 複数カーネルの梱包 | <https://github.com/Project-Aloha/DualBootKernelPatcher> |
| armadaos-freedom | SM8650 カーネルパッチ基線 | <https://github.com/mydanyi/armadaos-freedom> |
| ArmadaOS | kShimC 統合元 | <https://github.com/armada-os/armada> |
| tb710fu-linux | DTS / パネル / タッチ / 音声 / WiFi | <https://github.com/MeteoricmeteorLL/tb710fu-linux> |
| SteamOS-ARM-Port | SM8650 版 SteamOS ユーザ空間 | <https://github.com/hashtagbasit/SteamOS-ARM-Port> |
| audioreach-topology | 音声トポロジ | <https://git.codelinaro.org/linaro/qcomlt/audioreach-topology> |
| bkerler/edl | 9008 読み書き | <https://github.com/bkerler/edl> |
| linux-firmware | GPU / WiFi / BT ファーム | <https://gitlab.com/kernel-firmware/linux-firmware> |
| FEX-Emu | x86 → ARM64 変換 | <https://github.com/FEX-Emu/FEX> |
| AOSP `external/avb` | `avbtool` とテスト鍵 | <https://android.googlesource.com/platform/external/avb/> |

### 9.4 手元プロジェクト（相対リンク）

- [README.md](../README.md)
- [01-device-analysis.md](01-device-analysis.md) — AVB テストキー、rollback index、フッター拒否の一次記録
- [02-github-survey-2026-09-29.md](02-github-survey-2026-09-29.md) — 2026-09-29 時点の GitHub 調査（本リポジトリは未掲載）
- [03-synthesis-next-steps.md](03-synthesis-next-steps.md) — 突き合わせと次の一手
- [04-abl-rpmb-unlock-ja.md](04-abl-rpmb-unlock-ja.md) — ABL / RPMB / ロールバック防止の整理
- [TB710FU-統合ドキュメント.md](TB710FU-統合ドキュメント.md) — 統合版（mainline の 5 秒パニック、`recovery_a` の交絡、ESPs の失敗）

---

## 付録 A. 調査方法と限界

- **取得**: `git clone --depth 1`（5.2 MB、121 ファイル）。API は 60 req/h の未認証枠で、調査時点の残り 34。レート制限には当たらなかった。
- **読了**: `README.md`、`AGENT.md`、`docs/` 全 8 本、`tools/` の主要 9 本、`kernel/build.sh`、`kernel/initramfs/*`、`kshim/build.sh`、`steamos/*.sh`、`steamos/rootfs` の主要ユニット、`docker/*`、`hyperos/README.md`、`extras/mac_airplay_icc/README.md`。
- **部分読了**: `tools/build_os4.py`（326 行中 120 行）、`kernel/tb710fu-kernel-on-freedom.patch`（38,000 行中、ファイル一覧と一部ヘッダ）、`kernel/config-7.2.6-tb710fu`（grep のみ）、`kshim/0001-...patch`（冒頭 40 行 + 一覧）。
- **未取得（読んでいない）**:
  - `steamos/tools/` の 11 スクリプト（`absinfo.py`、`add_shortcuts.py`、`addcompat.py`、`arm64apps.py`、`btn.sh`、`evrec.py`、`frame_rt.py`、`krtest.sh`、`mt.py`、`setlo.py`、`tap.py`）
  - `steamos/rootfs/usr/local/sbin/` の各スクリプト本体（`tb-native-display`、`tb-audio-init`、`tb-panel-cycle-py` 等）
  - `tools/mac/` の 6 ファイル（`tbboot`、`tbsos`、`tbssh` 等）
  - `tools/sepolicy_fix.py`、`tools/erofs_meta.py`、`tools/patch_tplg.py` の全文
  - `extras/mac_airplay_icc/` の ICC バイナリと計測スクリプト
  - `hyperos/` の XML / CIL / `.kl` / Magisk 雛形の本文
  - `LICENSE` の全文（GPL v2 の標準テキストと確認）
- **未取得（リポジトリに存在しない）**: ビルド済みイメージ、`avbtool`、テスト鍵、ファームウェア、移植パッケージ、SteamOS イメージ。**これらはすべて外部依存**。

## 付録 B. 用語

| 用語 | 意味 |
|---|---|
| AVB | Android Verified Boot。vbmeta と各パーティションのフッターで改竄を検出 |
| ロールバック防止 / rollback index | ダウングレード防止用の単調増加カウンタ。RPMB に記録 |
| `location` | rollback index を格納するスロット番号（0〜15）。partition 名ではない |
| Chain Partition descriptor | 「このパーティションは指定公開鍵で署名されている」ことを要求する AVB 記述子 |
| Hash descriptor | 「このパーティションの内容のダイジェストが X である」ことを要求する AVB 記述子。内容変更には vbmeta 更新が必要 |
| kShimC | ABL とカーネルの間に挟まるベアメタル shim。メニューとカーネル選択を担う |
| PackedKernel | DualBootKernelPatcher が作る複数カーネルの梱包形式 |
| liblp | Android の動的パーティション（super）のメタデータ形式 |
| EROFS | 読み取り専用ファイルシステム。HyperOS の super で使われる |
| NBD | Network Block Device。ネットワーク越しのルートファイルシステム |
| EDL / 9008 | Qualcomm の緊急ダウンロードモード。署名不要の読み書きができる |
| 900E | カーネルパニック時の Sahara メモリダンプモード |
| `WITHOUT_UBL` | コミュニティの「BL 解除不要」パッケージの名称 |

---

*本レポートは 2026-11-01 時点の `main`（`499d7f968f`）に基づく。リポジトリは 2026-10-22 以降更新されていないが、作者の周辺リポジトリ（`armadaos-freedom` 等）は更新が続いている。*
