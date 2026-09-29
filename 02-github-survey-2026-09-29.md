# GitHub 動向調査（2026-09-29 実施）

データ取得: GitHub REST API / `gh` CLI による直読み（検索は `TB710FU`・`SM8650Q`・`xiaoxin pad pro gt`・
`sm8650`・`yoga tab`、コード検索は `tb710fu`・`sm8650-lenovo`・`tb321fu`・`nt36523` など）。
参考: Linux メインラインの DTS 一覧（torvalds/linux master）、patchwork.kernel.org、linux-msm の sm8650 ステータス。

---

## A. TB710FU 本体に直接関係する動き

### A-1. SpendyYT/linux-firmware-tb710fu ★4（9/24〜9/28 更新）— 今回いちばんの収穫

mainline で WiFi / BT / オーディオ / タッチを起こすための部品が揃ってきた。

| パス | 内容 |
|---|---|
| `ath12k/WCN7850/hw2.0/board-2.bin`（+ `amss.bin` / `m3.bin`） | **WiFi のボードファイル（BDF）**。mainline ath12k で必須 |
| `qca/hmtbtfw20.tlv` / `qca/hmtnv20.bin` | **Bluetooth ファーム + NVM**（`btqca` over serdev） |
| `tplg/Lenovo-TB710FU-tplg.bin` | AudioReach トポロジ（9/25 追加） |
| `awinic/aw88461_tb710fu.bin` | AW88461 のファーム（9/24 追加） |
| `novatek/novatek_nt36532_fw.bin` | NT36532 タッチ FW |
| `qcom/sm8650/xiaoxin/gt/*` | GPU（gen70900）・ADSP/CDSP・vpu33。**パスは `xiaoxin/gt` 形式** |

コミット: `3a9ffa7b`(9/24 AW88461) → `6b1e322b`(9/24 BT+WiFi) → `0f6aaa96`(9/25 topology) → `6704c236`(9/28 ath12k 差し替え)。

### A-2. ACLaniakea/coloros-pad-fixes ★29（最新 v4.1.3 = 9/16、リポジトリ更新 9/27）

TB710FU に **ColorOS 16（OPD2513）を移植**して動かすための総合プロジェクト（中国語）。
温控・メモリとスワップ・CPU スケジューリング・手写筆・AON 注視感知など **40 項目超の修正**を含む。

- 専用カーネル: `boot-ACLaniakea-SM8650Q-droidspaces-r3.img` と `vendor_boot-hyperSched-stub.img` を
  **必ずペアで**書き込む仕様（r3 でしかエクスポートされないシンボルに BSP モジュールが依存）。
- KernelSU モジュール + LSPosed Hook、`OplusBSP-Modules`（スケジューラ・圧縮メモリ・バックグラウンド凍結）、
  ペン橋渡し 3 点セット、ZUI 純正カメラ移植、Scene 用スケジューラ設定。
- このリポジトリ内に **`docs/reference/主线Linux内核与ArchLinux启动可行性说明.md`（更新 2026-08-24）**があり、
  mainline 移植の前提整理として非常に有用（下の「C-1」参照）。

### A-3. その他の TB710FU リポジトリ

| リポジトリ | 最終 push | 内容 |
|---|---|---|
| `wxz2672554287/Lenovo-Tab-UltraHDR-Fix` ★3 | 9/8 | **Android 16 化で壊れた UltraHDR 表示**（DPU tone-mapping のフリッカー）を LSPosed + 同梱アプリで修正 |
| `Jla3apyc/TB710FU-Toolkit` ★1 | 8/11 | プリインストールアプリ削除・不要コンポーネント無効化の ADB スクリプト |
| `Nekover2/OneUI8-Tablet-GSI` | 8/13 | OneUI 8.0 の GSI |
| `corrupt3904/global-rom-patcher` | 9/7 | TB520FU / TB321FU / TB710FU 向け ROM パッチツール。**ただし README 冒頭でアーカイブ宣言済み**（LTBox へ移行推奨） |
| `morannlx/adnroid_device_TB710FU_recovery` ★7 | 2026-01 | TWRP デバイスツリー（codename topaz） |
| `tmor/android-custom` | — | CN ROM を日本語化 + Play 導入する手順（ZUXOS 1.1.04.331 前提） |
| `mouseos/ota-archive` | — | **公式 OTA インデックス**。TB710FU は `ZUI_17.5.04.059_260327_ROW`（A16 / BP2A.250605.031.A3）を掲載 |

> 実機は `ZUI_17.5.04.070_260621` なので、**実機の方がこの一覧より 2 改訂新しい**。

### A-4. 周辺ツール（TB710FU を含む Lenovo タブ共通）

- `miner7222/LTBox` ★153（9/27 更新、活発）— Lenovo 専用フラッシュツール。**9008 救済に必須**。
- `WASDDestroy/TB710FU-Document`（2025-12 で停止）— QQ グループ「酷安 Pad Pro GT 交流群」の知識ベース。
- `sunflower2333/abl-build-ci`（7/20）/ `xingguangcuican6666/edk2-unlock-uefi-sm8650`（4/25）/
  `ROCKNIX/abl`（9/26 push）— ABL / UEFI 系。

---

## B. mainline 移植に直結する隣接プロジェクト

### B-1. **GUF296 の Legion Y700 TB321FU**（同じ SM8650、いちばん近い成功例）

`GUF296/tb321fu-linux` ★11（アンブレラ）+ `GUF296/ubuntu-y700-build-ci` ★25 ほか。

- カーネル **7.1.1-g5df8e852ea72**、DTB **`sm8650-lenovo-tb321fu.dtb`**
  （`GUF296/linux` のブランチ `TB321FU-7.1.1`、**1844 行 / 42KB**）。
- パネルは自作ドライバ `panel-novatek-nt36523.c`（`lenovo,tb321fu-kirby-nt36523-csot-dsc-vid`）。
- DTS に入っている要素: PMIC GLINK、USB-C コネクタ 2 系統、`qcom,sm8650-sndcard` + WCD9395 + SWR、
  AW882xx スマート PA ×2、AW86937 ハプティクス ×2、WCN7850 PMU、`nxp,ptn3222` / `fsa4480` / `ps5169` リドライバ、
  KTZ8866 バックライト、GPU + `gen70900_zap.mbn`、DSI パネル電源（iovdd / enp / enn）。
- 状態: **boot / GRUB・カーネル・DTB・Ubuntu/Kubuntu rootfs・Plasma・センサ・ハプティクス・カメラ・オーディオ
  まで「Working」**、Arch Linux ARM Plasma は CI のみ green。
- **起動方式がポイント**: `boot.img.7z`（UEFI）+ `grub.img.7z`（FAT ESP。`BOOTAA64.EFI` と
  `QCOMRAMP.EFI`、中に `Image` と DTB）+ `rootfs.img.7z`（`root=PARTLABEL=userdata`）。
  **stock ABL から直接ブートするのではなく ESP/UEFI 経由**で Linux を起動している。
- 別実装に `Elaman0117/ArchLinuxARM-Y700-TB321FU`（Arch Linux ARM + GRUB、initrd なし）、
  `GUF296/tb321fu-haptics-debs` / `tb321fu-sensor-debs`（Debian パッケージ化）がある。

### B-2. MeowArch-open（sm8650AB / sm8550AB、9/25〜9/29 と活発）

mainline Arch Linux ARM ベースのモバイル OS プロジェクト。**サブシステムごとにリポジトリを分割**していて、
その切り分け自体が手順の参考になる:

- WiFi = `ath12k`（WCN785x の DT + ファーム + hostapd AP 構成）
- Bluetooth = mainline `hci_uart` + `btqca` over serdev
- Audio = ADSP ファーム + AudioReach トポロジ + ACDB + UCM
- Display = mainline `drm/msm` DPU/DSI + パネルドライバ + GPU ファーム
- ほか `hexagonrpc`（HexagonFS 書き込みパスのパッチ）、ESP/UEFI + Arch rootfs を吐く self-contained builder

### B-3. その他の参考

- `hashtagbasit/SteamOS-ARM-Handhelds` ★71（9/29 更新）— SM8650 / SM8550 ハンドヘルド向け SteamOS ARM。
  **ABL メニューで機種を選ぶ**構成（AYANEO Pocket S2 などが stable）。
- `AM7999/linux-tb520fu` — Lenovo Yoga Tab Plus（TB520FU）向け Linux 6.1.68。
- `lolipuru/kernel_lenovo_sm8650` — Legion Y700 3rd / Yoga Tab(Yoga Tab Pro GT) のカーネルソース（5/17）。
- `t-shiro/android_device_lenovo_kirby` — TB321FU(kirby) の Android デバイスツリー。GKI ソースビルド手順の記録が大量。

### B-4. 上流（Linux mainline）の状況

- torvalds/linux master の `arch/arm64/boot/dts/qcom/` にある sm8650 のボード DTS は
  **`sm8650-ayaneo-pocket-s2.dts` / `hdk` / `mtp` / `qrd` のみ**。**TB710FU/topaz の DTS は無い**（TB321FU も無い）。
- patchwork.kernel.org に `tb321fu` / `kirby` / `topaz` の投稿は**無し**（= どちらの DTS も未投稿）。
- linux-msm の SM8650 SoC ステータスは据え置き（GPU 6.1 / DSI 6.8 / USB 6.8 / UFS 6.8 / WLAN 6.11 /
  Camera 6.19 / Venus 6.17 など。SoC レベルはほぼ揃っていて、欠けているのはボード固有の接着剤）。

### B-5. ACLaniakea の mainline 可行性ドキュメントの要点（`C-1`）

- 結論: **initramfs / Arch コマンドラインまでは現実的**、フルデスクトップは長期プロジェクト。
- **SM8650Q は 6 コア**（実機は CPU0-5、capacity 379 / 867×4 / 1024、cpufreq は policy0/1/3/5 の 4 系統）。
  upstream `sm8650.dtsi` は 8 コアなので、**論理番号で `cpu6`/`cpu7` を消してはいけない**
  （実機 FDT から `reg`/MPIDR を取って判断する）。
- `/memory` と `/reserved-memory` は実機 FDT から移植必須。ramoops/pstore、SMEM/TZ/hyp/remoteproc の carveout も。
- 初版 DTS は boot CPU・GIC・timer・PSCI・RPMh・TLMM・UART・UFS or USB・ramoops だけにして、
  残りは `status = "disabled"`。開ける順序は
  「CPUfreq → UFS → USB → PMIC/電池 → パネル → GPU → WiFi/BT → 音声 → 休眠 → カメラ/ペン」。
- Android の `.ko` は mainline にロードできない（ファームだけ流用可）。
