# TB710FU 統合ドキュメント — Android の殻から出て、ネイティブ Linux で起動するまで

- 作成: 2026-09-29
- 対象端末: **Lenovo Xiaoxin Pad Pro GT 11.1 = TB710FU**（codename `topaz` / SM8650Q / pineapple）
- 統合元:
  - `01-device-analysis.md`（2026-09-24 実機分析）
  - `02-github-survey-2026-09-29.md`（2026-09-29 GitHub 動向調査）
  - `03-synthesis-next-steps.md`（突き合わせと次の一手）
  - `sources/`（Droidspaces 手順書・FINDINGS/RESULTS・device-reads レポート・作業ログ）
  - **2026-09-29 に復元した mainline 移植の作業記録**（ノート PC 上の `NOTES.md` / `PROGRESS.md`）
  - **2026-09-26 のバックアップ事故と 09-29 の復元**（本セッションで判明した事実）

---

## 0. まず「何がどこにあるか」

このリポジトリ（`~/tb710fu`、private）は**文書と調査記録を集める場所**であり、
**作業データ本体（カーネルツリー・ファームウェアダンプ・ROM など 17GB）は入っていない**。
Git に 17GB のバイナリを入れるのは適切でないため、本体は下記に置いてある。

| 場所 | 内容 | サイズ |
|---|---|---|
| `~/products/tb710fu-linux/` | **mainline 移植の作業ディレクトリ本体**（2026-09-29 復元、原本と同じパス） | 17GB |
| `~/tb710fu-recovered-logs/` | 当時のエージェントログ（opencode / commandcode / zsh_history など） | 104MB |
| `~/tb710fu-work/` | Droidspaces 用カーネルビルド環境 + **純正バックアップ（生命線）** | 約 900MB |
| `~/DSH/tb710fu-droidspaces/` | Droidspaces 手順書・スクリプト・device-reads（**正典**） | 200MB |
| `~/DSH/disk-report/` | 2026-09-26 のディスク救出作業の記録とスクリプト | — |
| `nvme1n1p5:/laptop-backup/laptop-20260926/` | ノート PC ディスクの完全 RAW イメージ（**今回の復元元**） | 160GB |

> ⚠️ `~/tb710fu-work/kernel-backup/boot-stock-latest.img` は**純正復帰の生命線**。消さないこと。

---

## 1. 端末の基礎データ（実機読み取り）

| 項目 | 値 |
|---|---|
| 型番 / product | `TB710FU` / ブートローダ `topaz_prc_wifi`（CN ハード） |
| ROM | `TB710FU_ROW_OPEN_USER_Q00019.0_A16_ZUI_17.5.04.070_ST_260621`（**ROW**） |
| fingerprint | `Lenovo/TB710FU/TB710FU:16/BP2A.250605.031.A3/ZUI_17.5.04.070_260621_ROW:user/release-keys` |
| Android | **16**（API 36） |
| スロット | `_a`（A/B。`slot-successful:a=yes` / `slot-unbootable:b=yes`） |
| SoC | SM8650Q / pineapple（Adreno 750 系、**6 コア**。upstream の `sm8650.dtsi` は 8 コアなので注意） |
| カーネル（純正） | GKI 6.1.128、build `13606743`、commit `5c2cea985a84` |
| vendor モジュール | 289 個（Lenovo 純正） |
| root | KernelSU-Next（LKM、`init_boot` 側） |
| パネル | Novatek **NT36532**、3200x2000（dual-DSI split-link + dual-DSC）、30〜144Hz DFPS |
| タッチ | Novatek NVT-ts（SPI、`spi@a90000` = mainline `spi4`） |
| WiFi/BT | WCN7850 系（"kiwi"） |
| 状態 | `unlocked` / `verifiedbootstate=orange` / `veritymode=eio` / serialno `HA28JCTZ` |
| 地域の経緯 | **CN 版を個人輸入し、ユーザー自身が LTBox で ROW ROM を焼いた**（下位 = PRC / ソフト = ROW は意図的な地域変換の結果） |

mainline の実機 compatible は **`qcom,pineapple-mtp`, `qcom,sm8650`**（board-id=8）。
つまり Qualcomm のリファレンスボード（MTP）準拠の設計で、ボード固有差分は dtbo（35 エントリ）に分離されている。

---

## 2. 現在の到達点（結論）

| トラック | 内容 | 状態 |
|---|---|---|
| **A. Android ホストのまま** | 純正 ZUI を維持し、自ビルド 6.1.128 + Droidspaces コンテナ | **完了**（実機稼働・ロールバック 2 回実証） |
| **B. ネイティブ Linux** | mainline カーネルで直接起動（最終目標: Arch Linux ARM） | **壁2（カーネル即死）で停止 → 2026-09-29 に作業資産を復元、再開可能** |

どちらも「Android カーネル経由の多層構造（Termux + chroot + X11）が辛い」という動機から始まっている。
Track A はその辛さを軽減する現実解、Track B が本来のゴール。

---

## 3. Track A: 純正 ZUI のまま Droidspaces を動かす【完了】

### 3-1. 純正カーネルに足りないのは 8 項目だけ

| 項目 | 純正 | 必要 |
|---|---|---|
| `CONFIG_SYSVIPC` | 未設定 | y |
| `CONFIG_POSIX_MQUEUE` | 未設定 | y |
| `CONFIG_IPC_NS` | 記述なし | y |
| `CONFIG_PID_NS` | 未設定 | y |
| `CONFIG_USER_NS` | 未設定 | y |
| `CONFIG_DEVTMPFS` | 未設定 | y |
| `CONFIG_TMPFS_POSIX_ACL` | 未設定 | y |
| `CONFIG_TMPFS_XATTR` | 未設定 | y |

namespace / cgroup / netfilter / OverlayFS などは純正のまま既に揃っている。

### 3-2. 落とし穴（実機で踏んだ／回避した）

- **kABI パッチは必須**。`SYSVIPC` / `POSIX_MQUEUE` / `IPC_NS` を有効にすると `struct task_struct` の
  レイアウトが動き、エクスポート全シンボルの CRC が変わって **289 個の vendor モジュールが全滅 → 起動第一画面で再起動**。
  → SysV IPC のフィールドを GKI の `ANDROID_KABI_RESERVE`（5/6/7）へ退避（`aclaniakea-sysvipc-slots` パッチ）。
- **`TRIM_UNUSED_KSYMS` と `DEBUG_INFO_BTF` は絶対に触らない**（同様に CRC がずれて全滅）。
- **release 文字列（vermagic）を 1 文字も違えてはいけない**。`LOCALVERSION` を明示し、`prepare` 後に照合して違えばビルド前に停止。
- 素の ACK には `abi_symbollist.raw` が無く `whitelist file not found` で停止する（公式 CI の `abi_symbollist` は
  `[abi_symbol_list]` 形式の KMI リストで別物）→ ACLaniakea の生リストを使用。
- `CONFIG_CGROUP_DEVICE` は**触らないのが正解**（Droidspaces の非 GKI 向け資料には必須と書かれているが、
  実機で動いている版でも `is not set`、GKI 推奨リストにも含まれない）。
- `init/Kconfig` を `sed` で書き換えて `CONFIG_DEVTMPFS` を有効化する手順がネットに出回っているが、
  **android14-6.1 の GKI では不要**（`drivers/base/Kconfig` に `depends on` 無しで定義されている）。

### 3-3. 達成状況

| 項目 | 結果 |
|---|---|
| カスタムカーネルのビルド | **完了** |
| ABI ゲート（公式 Module.symvers との CRC 照合） | **PASS** — 8068 シンボル、欠落 0、CRC 不一致 0 |
| release 文字列 | `6.1.128-android14-11-g5c2cea985a84-ab13606743`（純正と完全一致） |
| `boot` のみ差し替え（`init_boot` は無傷） | **完了** — KernelSU-Next 維持 |
| 実機での稼働 | **確認済み** — `uname` のビルド日時が `Thu Sep 24 23:45:43 JST 2026`（純正は `Thu Jun 5 16:43:05 UTC 2025`） |
| vendor モジュール（289 個） | **正常ロード** — vermagic 不一致 0 件、WiFi 動作 |
| Droidspaces 要件チェック | **全 27 項目 PASS**（MUST 10 / RECOMMENDED 9 / OPTIONAL 8） |
| バックアップ | 取得済み（boot / init_boot / dtbo / abl / vbmeta / vendor_boot） |
| ロールバック | **2 回実施して動作確認済み**（約 10 秒で純正復帰） |

> `release` 文字列は意図的に純正と同一なので、**`uname` のリリース文字列では成否判定できない**。`uname -a` の**ビルド日時**で判定する。

### 3-4. 実機で確定した最重要事実: **AVB フッターは「付けない」が正解**

| 試行 | image | 結果 |
|---|---|---|
| 1 | 純正値どおり `add_hash_footer` + AOSP テストキー署名（96MB にパディング） | **ABL が拒否 → fastboot に落ちた** |
| 2 | フッター無し（`mkbootimg` の生出力 35,041,280 B） | **正常起動** |

理由: `vbmeta_a` の `boot` は **Chain Partition descriptor** で公開鍵（テストキー）を固定しており、
フッター無しなら ABL は検証をスキップする。起動実績のある ACLaniakea の r3 イメージ（34,451,456 B）もフッター無し。
→ 再パックスクリプトは既定でフッター無し（`ADD_AVB_FOOTER=1` で旧方式を試せる。この端末では失敗実績あり）。

### 3-5. root of trust は AOSP テストキー（穴が開いている）

`boot_a` / `vbmeta_a` / `vbmeta_system_a` はいずれも `SHA256_RSA4096` で、公開鍵 SHA1 が
**`2597c218aae470a130f61162feaae70afd97f011`** = AOSP の **`testkey_rsa4096`** と完全一致。
秘密鍵は公開されているため、改造イメージを「純正と見分けがつかない形」で署名できる。
コミュニティ文書の「AVB 2.0 は回避不可」は、**この端末に関しては誤り**。

### 3-6. 防回滚（rollback index）

| 対象 | rollback index | 換算 | location |
|---|---|---|---|
| `vbmeta_a` 自身 | 0 | — | 0 |
| `vbmeta_a` の boot 記述子 | — | — | **3** |
| `vbmeta_a` の vbmeta_system 記述子 | — | — | 2 |
| `vbmeta_system_a` 自身 | **1780617600** | 2026-06-05 | 0 |
| `boot_a` 自身のフッター | **1736035200** | 2025-01-05 | 0 |

- 値は**ビルド日付のタイムスタンプ**。`1893456000`（2030-01-01）を入れると床が 2030 に上がり、
  以後すべてのイメージにパッチが必要になるので**使わない**。stock の値を保存するのが正解。
- `fastboot getvar all` に `stored_rollback_index` は**一つも存在しない**（TB520FU と異なる挙動）。
  ただし **LTBox は EDL セッション越しに `vbmeta_system` と `boot` を A/B 両スロット分ダンプして床を読む**ので問題にならない。
- **ダウングレード方向のパッチは実地未検証**（ColorOS 移植が初の実戦になる）。

### 3-7. 復旧（実際に 2 回使って動作確認済み）

```bash
fastboot flash boot boot-stock-latest.img   # ~/tb710fu-work/kernel-backup/
fastboot reboot                              # 約 10 秒で純正に戻る
```

---

## 4. Track B: mainline ネイティブ Linux【壁2 で停止 → 資産は復元済み】

作業は**ノート PC（CachyOS / 16 コア）**の `~/products/tb710fu-linux/` で行われていた。
2026-09-29 にこのディレクトリを丸ごと復元した（→ 第 5 章）。

### 4-1. 完了していたこと（2026-08-26〜27 セッション）

**環境**
- clang 22.1.8 + `ld.lld` + ccache + bc + dtc、`mkbootimg` / `unpack_bootimg`
- mainline linux master（torvalds tree、v7.3 マージウィンドウ相当）を shallow clone
  - 復元したツリーの HEAD: **`45c13f3f9e3bb15fd89ff2864c6f627a3b4b4229`**（2026-08-25）
  - ビルド: `make ARCH=arm64 O=build LLVM=1 CC="ccache clang" -j16`

**ファームウェアダンプ（root: KernelSU）** — `firmware/dump/`
`boot_a/b`、`dtbo_a/b`、`vendor_boot_a/b`、`init_boot_a/b`、`vbmeta_a`。
`firmware/edl_backup/` には EDL 経由のもの（recovery_a/b、misc、devinfo 含む）。

**デバイス解析** — 詳細は復元した `NOTES.md`
- `vendor_boot` 内に SoC ベース DTB ×6（`qcom,pineapple` / `pineapplep` / `pineappleq` v2）。
  実機は `qcom,pineapple-mtp`, board-id=8 → **ボード固有差分は dtbo（35 エントリ）側**
- 最も正確な情報は実機で動いている Android 自身が持つ `/proc/device-tree`（root で読める）
- **パネル**: `nt36532_wqhd_dual_dsi_dsc_vid`
  - dual-DSI split-link + dual-DSC、video mode。各 ctrl 1600x2000 → 合計 3200x2000
  - bpp 24、DSC 10bit/component・8bpp/pixel・slice 800x20 ×2/pkt
  - timing@0: h-fp=138 / h-bp=16 / h-sync=8、v-fp=26 / v-bp=232 / v-sync=2
  - DFPS 120/144/90/60/30Hz、traffic-mode `non_burst_sync_event`、ULPS on、lp11-init
  - reset-sequence: L10ms→H10ms→L10ms→H10ms
  - **GPIO（TLMM）: reset=133、TE=86、led_en=89、bais_enp=90、bais_enn=91**
  - バックライト: `aw37504@3e`（i2c `a98000`）、external PWM 4095 階調
  - DSI ctrl `ae94000` / `ae96000`（split-link 対応）、PHY `ae95500` / `ae97500`
  - フル init シーケンス取得済み → `dts/panel_nt36532_full.dts`（319 行）
  - **OnePlus Pad Pro（caihong）と同一チップ構成** → LKML パッチ（2025/5/21）を参考にできる
- **タッチ**: `novatek,NVT-ts-spi`（mainline では `spi4` に相当）
  - cs0、9.6MHz、**reset = TLMM 161（active low）/ irq = TLMM 162**（level low, irq 337）、ペン対応
- **ramoops 領域: `0xAC300000` / 1MB**（console 256K / record 256K / pmsg 512K / ecc16）

**カーネル側**
- caihong DTS パッチ（LKML `20250520164208.516675`）を master に適用
- **自作 `sm8650-lenovo-topaz.dts`（767 行）** を作成 — `sm8650-mtp.dts` ベース
  - 追加: UFS / USB-C（pmic-glink）/ PCIe0+1（WiFi 用）/ `spi4` + NVT-ts タッチノード / ramoops
  - ディスプレイ・オーディオは**意図的に後回し**（まず起動の有無を知るため）
  - `/` の `compatible = "lenovo,topaz", "qcom,sm8650"`、`Documentation/.../qcom.yaml` に `lenovo,topaz` を追加
- defconfig に `PSTORE_CONSOLE=y` / `PSTORE_PMSG=y` / `PSTORE_RAM=y` を追加（早期クラッシュのログ確保）
- `topaz-test-boot2.img`（純 Image.gz + busybox initramfs）まで完成済み

**文書化** — `NOTES.md`（デバイス解析）、`PROGRESS.md`（進捗と次回手順）

### 4-2. 壁1: AVB/vbmeta 検証 → **突破済み**

- `fastboot flash --disable-verity --disable-verification` が効かず、`vbmeta` の flags が `0x0` のまま
  → `slot-unbootable:b` にされて Android（slot a）へフォールバック
- 対策: **vbmeta ヘッダ offset 112 の flags を直接 `3` に書き換えた `vbmeta_disabled.img` を自作**して焼く → ABL 検証を通過
  （`signing/patch2.py` が該当スクリプト）

> 参考: 2026-09-24 の Track A では「vbmeta は無改造のまま、**boot にフッターを付けない**」だけで通ることも実機で判明している。
> 検証経路は 2 通りあり、状況に応じて選べる。

### 4-3. 壁2: カーネル即死 → **ここで停止していた**

- slot_b で起動 → **fastboot モードへ直行**（クラッシュ → ABL 再試行 → またクラッシュを繰り返した末に ABL が諦める形）
- **pstore を読もうとしたが、slot a の Android を起動した時点で ramoops が上書きされて空振り**
  → クラッシュログが取れず、原因を特定できないまま停止

当時の仮説（`PROGRESS.md` より、いずれも未検証）:

1. **ABL が stock dtbo を自作 DTB に適用しようとして失敗している**（caihong の移植ガイドも `fastboot erase dtbo` を指示している）
2. 1 版目の `Image.gz` + DTB 結合が悪さをした（2 版目で純 Image.gz に修正済み）
3. レギュレータやメモリマップの問題で本当に panic している

### 4-4. 後から得た「壁2 の答え」につながる知見

停止後に別トラックで得た事実が、仮説 1 を強く支持している。

- **2026-09-24（Track A）**: この端末の ABL は `vbmeta` の **Chain Partition descriptor** で boot を検証しており、
  **フッター無しのイメージなら検証経路に入らない**（＝素の `mkbootimg` 出力が通る）。AVB は本質的な障壁ではない。
- **2026-09-29（GitHub 調査）**: 同じ SM8650・同じ Lenovo の **Legion Y700（TB321FU）が mainline 7.1.1 でフル動作**しており、
  その起動方式は **stock ABL 直ブートではなく ESP/UEFI 経由（GRUB + `BOOTAA64.EFI` + `QCOMRAMP.EFI`）**。
- **ACLaniakea の mainline 可行性ドキュメント**: stock ABL からの直接ブートは **`PreparePlatformHardware()` の壁**がある。
- 加えて upstream の `sm8650.dtsi` は **8 コア前提**だが実機は **6 コア（SM8650Q）**。
  `/memory` と `/reserved-memory` は実機 FDT から移植必須。

→ **「Android のブートフローに mainline カーネルを乗せようとしていたこと」が壁2 の本質**である可能性が高い。

### 4-5. 次の一手（優先順）

1. **起動経路を ESP/UEFI（GRUB）に切り替える** — 第一候補。
   TB321FU の成果物（`boot.img.7z` = UEFI / `grub.img.7z` = FAT ESP に `BOOTAA64.EFI` + `QCOMRAMP.EFI` + `Image` + DTB /
   `rootfs.img.7z`）と同じ構成を topaz 向けに作る。ABL を書き換えないので 2026-07 の教訓とも両立する。
2. 並行して **壁2 の切り分けを 1 回だけやる**（安価で情報量が大きい）:
   ```bash
   fastboot erase dtbo                                 # バックアップは firmware/dump/dtbo_a.img にあり
   fastboot flash boot_b        topaz-test-boot2.img    # 純 Image.gz + busybox initramfs
   fastboot flash vendor_boot_b topaz-test-vendor_boot.img
   fastboot flash vbmeta_b      vbmeta_disabled.img
   fastboot --set-active=b && fastboot reboot
   # 45 秒待って adb / fastboot を観察。落ちたら:
   fastboot --set-active=a && fastboot reboot
   # Android 起動後「何もする前に」root で:
   su -c 'cat /sys/fs/pstore/console-ramoops-0 > /data/local/tmp/c.log'
   ```
   ※ Android が pstore を上書きする前に読むこと。失敗するなら TWRP 経由が代替。
   ※ 復旧: `fastboot erase dtbo` → `firmware/dump/dtbo_a.img` を書き戻し → `--set-active=a`
3. **DTS を TB321FU（GUF296）のものを雛形に作り直す** — 同じ Lenovo・同じ SM8650 の実機動作例。
   6 コアの扱い（論理番号で `cpu6`/`cpu7` を消さない。実機 FDT から `reg`/MPIDR を取る）に注意。
4. ファームウェア配置（`SpendyYT/linux-firmware-tb710fu` に WiFi BDF / BT / AudioReach トポロジが揃っている）
   - `qcom/sm8650/xiaoxin/gt/…`、`ath12k/WCN7850/hw2.0/board-2.bin`、`qca/hmtbtfw20.tlv`、`tplg/Lenovo-TB710FU-tplg.bin`
5. パネルドライバ自作（NT36532。NT36523 とは別物。GUF296 の `panel-novatek-nt36523.c` が参考）
6. 上流投稿（topaz / TB321FU の DTS は patchwork に投稿が無い。ローカルで固まれば `dtbs_check` を通して投稿できる）

**やってはいけないこと（過去の教訓）**
- ABL の書き換え（2026-07 の文鎮要因）
- stock `boot_a` の上書き
- 未来日付の rollback index
- OTA の適用

---

## 5. 2026-09-26 のバックアップ事故と 2026-09-29 の復元

Track B の作業ディレクトリはノート PC 上にあり、その PC は修理に出ていた。
09-26 にディスクのバックアップが試みられ、**一部失敗していた**ことが 09-29 に判明した。

### 5-1. 何が起きたか

| 項目 | 結果 |
|---|---|
| 方式 | Ugreen 筐体 / USB 2.0 経由で `partclone` + zstd |
| `sdb1-efi` | ✅ 成功（18MB） |
| `sdb3-windows` | ❌ 2% で失敗（1.2GB の部分イメージ、不良セクタ警告） |
| `sdb4-winre` | ❌ `clone: open /dev/sdb4 error`（13 バイト） |
| **`sdb5-cachyos`** | ❌ **`clone: open /dev/sdb5 error`（13 バイト）＝ 中身ゼロ** |

- `sdb4` と `sdb5` の 13 バイトファイルは **SHA256 が完全一致**＝どちらも空の gzip/zstd フレーム（`zstd -t` で 0 バイト）。
- 保存先は 17:23 時点で **87GiB 使用**（部分イメージが存在した）が、
  **再試行ロジックが開始時に `rm -f` する設計**だったため消えた。試行 3 では `ERROR: /dev/sdb が見つかりません`。

### 5-2. btrfs が原因では**ない**

| 証拠 | 意味 |
|---|---|
| partclone のログが `open /dev/sdb5 error` | FS を読む**以前**にデバイスを開けていない。btrfs のスーパーブロック不良などではない |
| 同じ実行で `winre` も同じ `open error`、`windows` は 2% で消失 | パーティション個別ではなく**ディスク全体が落ちた** |
| 試行 3 で `/dev/sdb` 自体が消滅 | USB 切断 |
| `~/DSH/disk-report/07-PCIe方式への切替手順.md` に **USB 切断 5 回**の記録 | 16:49 Windows 36% / 17:21 CachyOS 87% / 17:24 Windows 2% など |
| 同 doc: SMART はメディアエラー 0・スペア 100% | ディスク自体は健全 |

→ 原因は **USB 2.0 接続の不安定さ**（帯域・給電・筐体 75℃）と、**partclone が途中再開できない**こと。

### 5-3. しかし完全なバックアップが別経路で存在した

USB を諦めた後、**Windows 側から RAW イメージを取得する方式**（`backup_laptop_disk.py` + `run-laptop-backup.bat`）に切り替えており、
**こちらは成功していた**。保存先は内蔵 SanDisk 2TB の p5（`D:\laptop-backup`）。

```
laptop-backup/laptop-20260926/
├── p5-cachyos.img.gz   82,293,604,139 B (76.6 GiB)  ← 元 267.3 GiB
├── p3-windows.img.gz   88,098,959,747 B
├── p1-efi.img.gz / p2-msr.img.gz / p4-winre.img.gz
└── manifest.json / SHA256SUMS / RESTORE.md / gpt-primary.bin / gpt-backup.bin
```

検証結果:

- **SHA256 が manifest と一致** — `e7dbde20c057dbd4f63113385eb24e819caaf695a0ce605bc732073c2661abf8`
- 先頭 200KB を展開して **btrfs スーパーブロックが健全**であることを確認
  （magic `_BHRfS_M` @ 0x10000、fsid `cd396379-e0bf-4f7e-8a06-e9034cbf4b0a` = CachyOS パーティション UUID と一致）
- 取得所要 **527 秒**（内蔵/PCIe 経由）→ **USB を捨てた判断が正解だった**

### 5-4. 復元手順（実際に実行したもの）

```bash
# 1) p5 (NTFS) を読み取り専用でマウント（DSH のシェルは最小 /dev で動くため privileged コンテナ経由）
docker run --rm --privileged -v /dev:/dev \
  --mount type=bind,source=/home/ryouta/p5-ro,target=/mnt/p5,bind-propagation=rshared \
  alpine sh -c 'mount -t ntfs3 -o ro /dev/nvme1n1p5 /mnt/p5'

# 2) 作業用に p7 (ext4) を一時的に rw へ（終わったら ro に戻す）
docker run --rm --privileged --pid=host alpine nsenter -t 1 -m -- \
  mount -o remount,rw /mnt/ssd-ro

# 3) イメージをスパース展開（267GB の実体 → 実使用 81GB、所要 4 分）
docker run --rm --privileged -v /dev:/dev -v /home/ryouta/p5-ro:/p5:ro \
  --mount type=bind,source=/mnt/ssd-ro/tmp-cachyos,target=/out,bind-propagation=rshared \
  alpine sh -c 'apk add --no-cache pigz coreutils
    pigz -dc /p5/laptop-backup/laptop-20260926/p5-cachyos.img.gz \
      | dd of=/out/cachyos.raw bs=4M conv=sparse'

# 4) ループマウント（subvolid=5 で .snapshots も含めて見る）
docker run --rm --privileged -v /dev:/dev \
  --mount type=bind,source=/mnt/ssd-ro/tmp-cachyos,target=/src \
  --mount type=bind,source=/home/ryouta/cachy-ro,target=/mnt/cachy,bind-propagation=rshared \
  alpine sh -c 'apk add --no-cache btrfs-progs
    mount -t btrfs -o ro,loop,rescue=all,subvolid=5 /src/cachyos.raw /mnt/cachy'

# 5) 復元（元と同じパスへ）
rsync -a /home/ryouta/cachy-ro/@home/ryouta/products/tb710fu-linux/ /home/ryouta/products/tb710fu-linux/
```

> ハマりどころ: `docker run` の stdout をホスト側のパイプに流すと **26MB/s しか出ない**（dockerd 経由のため）。
> パイプラインをコンテナ内で完結させると 4.4GB/s（書き）/ 2.7GB/s（読み）出る。
> また Alpine の BusyBox `dd` は `conv=sparse` 非対応、`coreutils` を入れると `/bin/dd` が GNU dd に置き換わる。

### 5-5. 復元結果

- `~/products/tb710fu-linux/`（17GB、`rsync` 1 分 23 秒 / 193MB/s で完走）
- `~/tb710fu-recovered-logs/`（104MB）
- カーネルツリーの git 状態は `PROGRESS.md` の記述と完全一致（未コミット変更は 3 点のみ）
  - `M Documentation/devicetree/bindings/arm/qcom.yaml`（`lenovo,topaz` 追加）
  - `?? arch/arm64/boot/dts/qcom/sm8650-lenovo-topaz.dts`
  - `?? arch/arm64/boot/dts/qcom/sm8650-oneplus-caihong.dts`

**後片付け（2026-09-29 実施済み）**: 展開用の一時ファイル `/mnt/ssd-ro/tmp-cachyos/cachyos.raw`（実使用 81GB）、
ループマウント（`/home/ryouta/cachy-ro`）、`p3/p5` の読み取り専用マウントはすべて解除済み。
`laptop-backup` パーティション（p7）は元の `ro,nosuid,nodev,norecovery` に戻してあり、使用量は 1.2GB（元と同一）。
**`p5-cachyos.img.gz` は p5 に無傷で残っている**ので、必要になれば同じ手順で再展開できる。

### 5-6. 教訓

1. **partclone は「使用ブロック全部」を読むので切断に極端に弱い**（途中再開できない）。
   壊れかけ・低速な経路では、**Windows 側からの RAW + gzip** のような単純な方式の方が成功率が高い。
2. **失敗しても再試行前に部分イメージを消さない**（87GiB の部分イメージが消えた）。
3. **btrfs は Linux から問題なく読める**。バックアップ形式として敬遠する理由はない。
4. 復元は **スパース展開 + ループマウント**で、81GB の実使用で済んだ（元 267GB）。
5. `~/products/tb710fu-linux/` は**原本と同じパスに戻した**ので、`PROGRESS.md` の手順がそのまま使える。

---

## 6. 復元した資産のインベントリ

`~/products/tb710fu-linux/`

| パス | 内容 |
|---|---|
| `NOTES.md` | デバイス解析メモ（パネル/タッチ/GPIO/DTB 構造/復旧手段） |
| `PROGRESS.md` | 進捗レポート、壁1/壁2 の記録、**次回セッションの手順**、Phase 2 TODO |
| `linux/` | mainline ツリー（5.4GB、HEAD `45c13f3f9`、`build/` 含む） |
| `linux/arch/arm64/boot/dts/qcom/sm8650-lenovo-topaz.dts` | **自作 topaz DTS（767 行）** |
| `linux/arch/arm64/boot/dts/qcom/sm8650-oneplus-caihong.dts` | caihong パッチ適用で生成 |
| `dts/panel_nt36532_full.dts` | パネル init シーケンス全文（319 行） |
| `dts/dtbo_*_id0.dts`（35 個）/ `dts/dtb_*.dtb`（6 個） | 実機ダンプのデコンパイル結果 |
| `dts/caihong-dts.patch` | LKML パッチ |
| `firmware/dump/`, `firmware/edl_backup/` | 純正パーティションのダンプ（boot/dtbo/vendor_boot/init_boot/vbmeta/recovery/misc など） |
| `firmware/stock_pkg/tb710_cn_new.7z` | CN 純正 ROM（9.5GB） |
| `signing/` | `patch2.py`／`patch_rollback.py`／`testkey_rsa4096.pem`／`vbmeta_new.img`／`recovery_tw.img` ほか |
| `ramdump/` | モデムのクラッシュダンプ |
| `topaz-test-boot.img` / `topaz-test-boot2.img` | 自作 boot（**boot2 = 純 Image.gz + busybox initramfs**、次に焼く用） |
| `topaz-test-vendor_boot.img` / `test-mtp-vendor_boot.img` | ramoops 入り DTB 版 |
| `topaz-boot-cat.img` / `topaz-boot-raw.img` / `topaz-boot-nordisk.img` / `topaz-vendor_boot-v2.img` | 試行錯誤版 |
| `vbmeta_disabled.img` / `vbmeta_a_disabled.img` | flags=3 にパッチ済み |
| `boot_pristine.img` / `vboot_topaz_pristine.img` | 純正保全用 |

`~/tb710fu-recovered-logs/`

| パス | 内容 |
|---|---|
| `opencode/log/opencode.log` + `opencode/opencode.db` | 2026-08-31 の mainline 作業セッション（`sm8650-lenovo-topaz` が 22 箇所） |
| `.commandcode/` | 2026-09-24 のセッション 2 件（jsonl） |
| `.claude/` / `.gemini/` / `.agents/` | 各種エージェント設定・ログ |
| `zsh_history.txt` | ノート PC のシェル履歴（最終 2026-09-24 21:57） |

---

## 7. 未解決・リスク

| 項目 | 状態 |
|---|---|
| **壁2（カーネル即死）の原因** | **未解明**。仮説は「ABL が stock dtbo を自作 DTB に適用しようとして失敗」が最有力 |
| mainline の実機起動 | **未達**（ESP/UEFI 経路が本命） |
| 防回滚のダウングレード経路 | 実装は理解済み、**実地未検証**（ColorOS 移植が初戦） |
| `product_region` ノードによる地域検出 | この端末では**検出できず**（旧来のパターン走査のみ反応） |
| 実機の OTA 自動更新停止 | **未確認**（新ファームでテストキーの穴が閉じる可能性があるため重要） |
| Droidspaces のコンテナ展開 | **未実施**（APK で Install を押すだけ。要件は全 PASS 済み） |
| `boot` 記述子 location 3 / 実フッター location 0 の食い違い | フッターを付けないため**実害なし**と判断 |
| 生命線バックアップの多重化 | **未**（`boot-stock-latest.img` は同一マシンに 1 コピー。別ディスクへ複製したい） |

---

## 8. 付録: 主要な技術値（早見表）

### パーティション / バックアップ

| 対象 | 値 |
|---|---|
| スロット | A/B（現在 `_a`） |
| `boot_a` パーティション | 96MB（純正実イメージ 35,450,880 B、AVB フッター付き） |
| `init_boot_a` / `vendor_boot_a` | `Algorithm: NONE`（hash-only。vbmeta 側のハッシュ記述子で検証） |
| `vbmeta_a` がチェーンする対象 | boot / recovery / vbmeta_system / dtbo / init_boot / vendor_boot / odm / system_dlkm / vendor / vendor_dlkm |
| `vbmeta_system_a` がチェーンする対象 | pvmfw / product / system / system_ext |
| AVB flags | 全て 0（verification / verity を無効化していない） |
| テストキー公開鍵 SHA1 | `2597c218aae470a130f61162feaae70afd97f011`（AOSP `testkey_rsa4096`） |
| `vbmeta.digest` / `vbmeta.size` | `079e2b57…` / 17216 |

### 主要パス

```
~/tb710fu/                              this repo（文書）
~/tb710fu/TB710FU-統合ドキュメント.md    この文書
~/products/tb710fu-linux/               mainline 作業ディレクトリ（復元済み）
~/tb710fu-recovered-logs/               当時のエージェントログ
~/tb710fu-work/                         Droidspaces ビルド環境
~/tb710fu-work/kernel-backup/           純正バックアップ【生命線】
~/DSH/tb710fu-droidspaces/              Droidspaces 手順書・スクリプト（正典）
~/DSH/disk-report/                      2026-09-26 のディスク救出記録
nvme1n1p7 (/mnt/ssd-ro)                 laptop-backup パーティション（ext4 455GiB）
```

### ストレージの見分け方（2026-09-26 時点の記録）

| ディスク | 型番 | 役割 |
|---|---|---|
| MSI M450 500GB | `MSI M450 500GB` | デスクトップの Arch（起動ディスク） |
| SanDisk Extreme 2TB | `SanDisk Extreme 2TB X3N` | Windows + ゲーム + **バックアップ保存先（p5/p7）** |
| SK hynix 512GB | `SKHynix_HFS512GEJ9X162N` | **ノート PC のディスク（復元元、現在は修理中 PC 側）** |

> デバイス名（`nvme0n1` / `nvme1n1` / `sdX`）は起動ごとに入れ替わる。**必ず型番か UUID で判断する。**

### 関連リンク

- note 記事（2026-08-31）: https://note.com/mineral232323/n/nca062003b318
- パネル参考（OnePlus Pad Pro = caihong の mainline パッチ）: https://lkml.org/lkml/2025/5/21/6
- ファームウェア: `SpendyYT/linux-firmware-tb710fu`（WiFi BDF / BT / AudioReach トポロジ / NT36532 タッチ FW）
- mainline の雛形: `GUF296/tb321fu-linux`（Legion Y700 TB321FU。カーネル 7.1.1、DTS 1844 行、GRUB + ESP 起動）
- ColorOS 移植 + 自作カーネル: `ACLaniakea/coloros-pad-fixes`
- ROM / EDL: `miner7222/LTBox`、`morannlx/adnroid_device_TB710FU_recovery`（TWRP）、
  https://mirrors.lolinet.com/firmware/lenowow/2025/Yoga_Tab_2025/TB710FU_CN/
