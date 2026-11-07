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

### 4-4. 壁2 をどう考えるか（2026-09-29 時点の整理）

停止後に別トラックで得た事実:

- **2026-09-24（Track A）**: この端末の ABL は `vbmeta` の **Chain Partition descriptor** で boot を検証しており、
  **フッター無しのイメージなら検証経路に入らない**（＝素の `mkbootimg` 出力が通る）。AVB は本質的な障壁ではない。
- **2026-09-29（GitHub 調査）**: 同じ SM8650・同じ Lenovo の **Legion Y700（TB321FU）が mainline 7.1.1 でフル動作**しており、
  その起動方式は **stock ABL 直ブートではなく ESP/UEFI 経由（GRUB + `BOOTAA64.EFI` + `QCOMRAMP.EFI`）**。
- upstream の `sm8650.dtsi` は **8 コア前提**だが実機は **6 コア（SM8650Q）**。
  `/memory` と `/reserved-memory` は実機 FDT から移植必須。

> **⚠️ 訂正（2026-09-29）**: 「stock ABL 直ブートは `PreparePlatformHardware()` の壁がある」という記述は、
> **ACLaniakea の mainline 可行性ドキュメントには存在しない**（全文＋リポジトリ全体を grep して 0 件。
> `GRUB` / `edk2` / `systemd-boot` / `UEFI` も同文書には一切出てこない）。
> 同ドキュメントが実際に述べているのは「Android/GKI の boot・init_boot・vendor_boot・dtbo・AVB の役割」、
> 「初版 DTS のスコープ」、「サブシステムを開ける順序」、「6 コアの扱い」、「memory の移植」であり、
> **起動経路の代替案（ESP/UEFI/GRUB/ABL 置き換え）には触れていない。**
> したがって `PreparePlatformHardware()` は**出典未確認の情報**として扱い、判断の根拠にしないこと。
> （ESP/UEFI/GRUB の話は TB321FU / GUF296 側の別ソース由来。）

**現時点の作業仮説**: mainline カーネルを Android の `boot` スロット（GKI 分割レイアウト）で起動しようとすると、
ABL が期待する「Android カーネル」との噛み合わせで早期に落ちている可能性がある。
一方 TB321FU は UEFI 経由でこの噛み合わせ自体を回避している。
**これはあくまで仮説であり、実機では未検証**（§4-6 の手順で切り分ける）。

### 4-5. 実機の起動・復旧について確定していること（2026-09-29 追記）

以下はすべて `ACLaniakea/coloros-pad-fixes` の `kernel-compat/刷机事故与救援手册.md` に
**実機で 2 回実証された記録**として残っている（自作カーネルを焼く過程で得た知見）。

| 事実 | 内容 |
|---|---|
| **`fastboot boot` は stock イメージでは使えない** | `Sending 'boot.img' FAILED (Status read failed (No such device))` で転送中にデバイスが落ちる。原因は GKI のラムディスク分割（stock `boot.img` は `ramdisk size: 0` で、実体は `init_boot` / `vendor_boot` 側） |
| **ただし自作イメージは self-contained** | 手元の `topaz-test-boot2.img` は **ramdisk 657,840 B 入り**（`unpack_bootimg` で確認）。`topaz-boot-cat.img` はさらに DTB も結合されている（サイズ差 135,467 B = `sm8650-lenovo-topaz.dtb` と一致）。**「self-contained なら `fastboot boot` が通るかもしれない」という未検証の道が残っている** |
| **スロット B は Android の試験田にならない** | この端末は **Virtual A/B**（`ro.virtual_ab.enabled=true`、lpdump に `virtual_ab_device`）。`super`(19GB) の `_b` 論理分区はメタデータに宣言があるだけで **Extents が空** → slot B で Android を起動すると `DM_DEV_STATUS failed for system_b` → `Kernel panic - not syncing: Attempted to kill init!`（※Android を起動する場合の話。自前 initramfs の Linux なら事情が異なる可能性はあるが未検証） |
| **物理パーティションの A/B 差分は `boot` だけ** | 他の 33 個（abl / aop / … / vbmeta_system / vendor_boot 等）は A と B で同一内容 |
| **pstore は生きている** | `/sys/fs/pstore/console-ramoops-0` に前回起動の console ログが残る（実証済み）。失敗したら**最初にこれを読む**。読む前に再起動を繰り返すと上書きされて消える |
| **救援 fastboot の見分け方** | `getvar partition-size:boot_a` が **0 / unknown**、`max-download-size` が不明、`set_active a` が `FAILED (Invalid Slot)`。この状態では書き込み不能。`fastboot reboot bootloader` で明示的に再進入して再判定する |
| **EDL 単一パーティション復旧** | `boot_a` を 9008 で書き戻す。座標は **LUN 4 / start_sector 112006 / 24576 セクタ / セクタ 4096 B（96MB）**、全行程 約 3 分、データ損失なし（**2 回実証済み**） |
| **復旧の決め手は `fastboot set_active a`** | `boot_a` を書き戻すだけでは不十分。`slot-unbootable:a` を yes→no、retry-count を 6→7 に戻すこの 1 行が本質 |
| **ファイアホースローダは手元にある** | `~/products/tb710fu-linux/firmware/stock_pkg/image/xbl_s_devprg_ns.melf`（**1,573,224 B** = 救援手册の `bin/9008/prog_firehose_ddr-TB710FU.melf` と同サイズ）sha256 `e2a31369975295309b5a75a640eb8776a6c2d99cb47c986850638f4773a5fab0` |
| **パネル初期化は目標ではない** | 初期段階では DPU・GPU・パネル・タッチを切り、pstore / UART / USB gadget でログを取る。誤った DSI コマンドは無表示・画面化け・異常消費電力の危険がある |

**実験の規律（これも実証済みの教訓）**
1. 実験前に `~/tb710fu-work/kernel-backup/` に検証済み boot イメージがあることを確認する
2. 焼いたら**初回の失敗で即座に 音量下 + 電源 で fastboot へ強制進入**する。
   6 回のリトライを使い切るとスロットが `unbootable` になり「救援 fastboot」に落ちて EDL が必要になる。
   リトライ前ならセッションは完全で `fastboot flash boot_a` だけで戻せる
3. 復帰後は**まず pstore を読む**。再起動を繰り返して証拠を消さないこと

### 4-6. 次の一手（2026-09-29 改訂）

1. **`fastboot boot`（書き込みゼロ）を self-contained イメージで試す** — 最優先・低リスク。
   救援手册が「ramdisk を結合すれば通るかも」と残した未検証の道で、成功すれば以後の実験がすべて安全になる。
   `topaz-boot-cat.img`（Image.gz + DTB + initramfs）と `topaz-test-boot2.img` が候補。
2. **起動経路を ESP/UEFI（GRUB）へ切り替える** — 本命。TB321FU の成果物と同構成を topaz 向けに作る。
   ABL を書き換えないので 2026-07 の文鎮の教訓と両立する。
   （具体的な UEFI ペイロードの入手性・ESP の置き場所・書き込み手順は 2026-09-29 セッションで並行調査中）
3. **DTS を作り直す**（ACLaniakea 文書の推奨に従う）
   - ファイル名は同文書の推奨に合わせるなら `sm8650q-lenovo-tb710fu.dts`
   - 初版スコープは ①model/compatible・chosen・aliases ②正確な memory/reserved-memory ③boot CPU・GIC・timer・PSCI
     ④RPMh・基本 regulator/clock/interconnect ⑤TLMM・UART ⑥UFS か USB の最低 1 本 ⑦ramoops/pstore ⑧**残りは全部 `disabled`**
   - **最初は boot CPU のみ**で起動し、ログを見てからセカンダリ CPU と cpufreq を 1 つずつ開放する
     （順序: セカンダリCPU/CPUFreq → UFS と安定 rootfs → USB gadget/host → PMIC・電池(読取専用) → パネル → GPU → WiFi/BT → 音声 → 休眠 → カメラ/ペン）
   - `cpu6`/`cpu7` を**論理番号で消さない**。実機 FDT から `reg`/MPIDR・電源域・周波数域（`policy0/1/3/5` の 4 域）を取って判断する
   - `/memory`・`/reserved-memory`（ramoops、SMEM/TZ/hyp/remoteproc carveout、`no-map`）は実機 FDT から丸ごと移植
   - パネル・DPU・GPU・タッチは初期 `disabled`（ログ経路の確保が最優先）
4. **ログ経路の整備**: pstore を第一手段とし、可能なら initramfs に USB gadget（CDC-ACM か adb）を足す。
   現在の自作 initramfs は busybox の `sh` に落ちるだけで console は `ttyMSM0`（物理 UART 未接続）なので、
   このままでは「起動したかどうか」を目視できない
5. ファームウェア配置（`SpendyYT/linux-firmware-tb710fu`）
   - `qcom/sm8650/xiaoxin/gt/…`、`ath12k/WCN7850/hw2.0/board-2.bin`、`qca/hmtbtfw20.tlv`、`tplg/Lenovo-TB710FU-tplg.bin`
6. パネルドライバ自作（NT36532。NT36523 とは別物。GUF296 の `panel-novatek-nt36523.c` が参考）
7. 上流投稿（topaz / TB321FU の DTS は patchwork に投稿が無い。ローカルで固まれば `dtbs_check` を通して投稿できる）

**やってはいけないこと（過去の教訓）**
- ABL の書き換え（2026-07 の文鎮要因）
- stock `boot_a` の上書き（唯一の起動可能スロット。実験は必ず復旧手段とセットで）
- 6 回のリトライを使い切るまで放置する（救援 fastboot 行き）
- `super` のメタデータを触る（移植システムの本体。B 槽に論理分区を灌すのも同じ理由で不可）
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

---

## 9. 実機実験記録（2026-09-29）— UEFI 起動ルートの検証と復旧

この章は、2026-09-29 に**実機で実際に試して確定したこと**の記録。失敗も含めて残す。

### 9-1. 実機操作の確定事項

| 項目 | 内容 |
|---|---|
| `fastboot boot` | **未サポート**。`Booting FAILED (remote: 'unknown command')`。転送自体は成功するので USB の問題ではない。**書き込みゼロの検証は原理的に不可能** |
| **slot B は罠** | `set_active b` で slot B が起動失敗すると、リトライを使い切って**救援 fastboot** に落ちる。`set_active b` は二度と使わない |
| 救援 fastboot の見分け | `current-slot` / `slot-*` が `GetVar Variable Not found`、`partition-size` が 0、`set_active` が `Invalid Slot`、`erase` も `FAILED (Check device console.)` |
| **EDL 復旧（実証済み）** | ① 9008 に入る ② `edl w boot_a <純正>` ③ `edl reset` ④ **通常の fastboot に戻る** ⑤ **`fastboot set_active a`** ← 決め手（`slot-unbootable:a` を yes→no、retry を 6→7） ⑥ `fastboot reboot` |
| EDL の座標 | `boot_a` = **LUN 4 / start_sector 112006 / 24576 セクタ / セクタ 4096 B**。書き込み ~40MB/s |
| **EDL には root 権限が要る** | `05c6:9008` に udev ルールが無く一般ユーザーでは `Permission denied`。**udev を汚さずに** `docker run --privileged --pid=host alpine nsenter -t 1 -m -- <venv>/bin/edl ...` で root 実行するのが安全 |
| キー操作 | 電源+音量下（長押し）= 強制電源オフ ／ 電源+音量上 = fastboot ／ **電源+音量下（押しながら起動）= FFBM** |
| FFBM | 赤文字で「Keep Pressing both power and volume down key together to force power off device」+ 左下 `==> FFBM`。工場モードで**危険はない**。長押しで電源オフ |
| ケーブル | 不良ケーブルだと fastboot が無反応/途中で停止する。`getvar max-download-size` が `805306368` を返すかで健全性を判定できる |
| 実験の規律 | 初回の失敗で**即** 音量上+電源 で fastboot に入り、純正を焼き戻す。6 回のリトライを使い切ると EDL が必要になる |

> 状態判定は `~/products/tb710fu-linux/collect/device-state-monitor.sh` で機械化した
> （`adb` / `fastboot` / `edl` / `absent` を分類して遷移を記録。`--expect adb --timeout 300` で待機もできる）。

### 9-2. UEFI 起動ルートで分かったこと

| 検証 | 結果 |
|---|---|
| topaz が `getvar kernel` に `uefi` を返すか | ✅ **返す**（UEFI 方式の前提は成立。`boot_a` 96MiB / `super` 19GiB / `uefi_a,b` 5MiB も TB321FU と一致） |
| **topaz 自身の `uefi_a` を payload に** | ❌ **動かない**。`uefi_a` は XBL チェーンの **DXE ボリューム**（"security core" が `BuildHob` → `Loading DxeCore` する構成）で、XBL の PEI が用意する HOB 環境が前提。BootShim で直接ジャンプしても即死する |
| **Y700 (TB321FU) の Project Mu FD** | **slot B でのみ動く**。白画面になり、**黒背景に白文字の UEFI コンソール出力**を確認（＝UEFI が走っている） |
| 同じ UEFI・同じ ESP を **slot A** で | ❌ **5 秒で fastboot に戻る**（白画面すら出ない）。**スロットが決定的な変数**（`vbmeta` の flags は A/B とも `0x0` で差が無い） |
| カーネルまで到達したか | ❌ **未到達**。USB gadget が出ず、ESP に書き出すはずの `bootlog.txt` も無い（ESP はビルド時のまま） |

### 9-3. 観測手段の制約（重要）

この端末では**「どこまで進んだか」を見る手段がほぼ無い**ことが分かった。

| 手段 | 使えるか | 理由 |
|---|---|---|
| 画面 | ❌ | Y700 FD のパネル設定が 1600x2560 固定で、topaz の 3200x2000 dual-DSI と不一致。文字が極小・ぐちゃぐちゃで、スマホのカメラでも読めない |
| pstore (ramoops) | ❌ | Android が起動した瞬間に上書きされる（105KB 全部 Android のログだった） |
| USB gadget | △ | initramfs に仕込んだが出現せず＝Linux 未到達の証拠にはなる |
| ESP への bootlog 書き出し | △ | カーネルが動けば書かれる。今回書かれていない＝未到達の証拠。読み出しには EDL か Android root が要る |
| UEFI コンソール | △ | 描画はされている（白文字）が解像度が合わず読めない |

→ **次に必要なのは「GRUB が走ったか」「カーネルが起動したか」を確実に残す仕組み**。
例えば ESP に `grubenv` を置いて `save_env` で書き込ませる（GRUB 到達の証明）、
あるいは DTB を実機の `live.dts` から作り直して reserved-memory の不一致を潰す、など。

### 9-4. このセッションで作ったツール

```
~/products/tb710fu-linux/
├── uefi/
│   ├── build-uefi-payload.sh     FV + BootShim スタブ → boot.img（FV 差し替え用）
│   ├── build-esp-qcomramp.sh     TB321FU 方式の ESP (FAT32) を作る
│   ├── build-bootimg.sh          self-contained な boot.img（fastboot boot 検証用）
│   ├── qcomramp.cfg              topaz 固有の direct boot 設定（reserved-memory は実測）
│   ├── grub-chainload.cfg        目視判定用（timeout=30 + 極端な配色）
│   └── refs/                     Y700 の boot.img / 抽出した EFI 部品
├── recovery/
│   ├── edl-recover.sh            EDL 復旧（--check / --dry-run / --with-boot）
│   └── fastboot-unstick.sh       救援 fastboot から EDL なしで抜けられるか試す
├── collect/
│   ├── fetch-device-facts.sh     読み取り専用の事実吸い出し（FDT/CPU/memory/pstore）
│   ├── grab-pstore.sh            Android 起動の瞬間に pstore を掴む
│   └── device-state-monitor.sh   状態分類の監視（adb/fastboot/edl/absent）
└── initramfs/                    initramfs（ESP への bootlog 書き出し + USB gadget + ログ収集）
```

カーネルは initramfs 内蔵 + UFS(`SCSI_UFS_QCOM`) / USB gadget(`USB_CONFIGFS` 等) 組み込みで
このマシンで再ビルドできることを確認済み（`make O=build ARCH=arm64 LLVM=1 -j16 Image`、
clang 22.1.8。release は `7.2.0-g45c13f3f9e3b-dirty`）。

---

## 10. 追記（2026-09-29 夜）— 交絡の発見と ABL 直ブート再検証

### 10-1. 【最重要】`recovery_a` を書き換えると slot A が起動しなくなる

```
recovery_a に自作 ESP（FAT32）+ boot_a に自作 mainline + dtbo 消去 → 起動  ❌ 5秒で失敗
dtbo と boot_a を純正に戻して再起動                                      ❌ まだ fastboot のまま
recovery_a だけ純正に戻して再起動                                        ✅ Android が起動
```

**`recovery_a` の中身が純正でないと slot A が起動しない。** おそらく `vbmeta_a` が `recovery` を
**ハッシュ記述子**でチェーンしているため（`boot` は Chain Partition descriptor なので
フッター無しなら通る、という 2026-09-24 の知見と整合）。

**これが意味すること（過去の結論の訂正）:**

- 「slot A では 5 秒で失敗する」という結論は **交絡していた**。
  slot A のテストは毎回 `recovery_a` に ESP を焼いていた。
- 「Y700 の UEFI は slot B でしか動かない」も **誤りの可能性が高い**。
- ユーザーが悩んでいた **fastboot ループの正体**もこれだった可能性が高い。
- **ESP を `recovery_a` に置くのは不可**。ESP を置くなら `super` / `userdata` / USB / SD。

### 10-2. ABL 直ブート再検証（クリーンな条件）

caihong の手順（`fastboot erase dtbo` + mainline boot.img）を、**`recovery_a` を触らずに**試した。

| 項目 | 内容 |
|---|---|
| イメージ | `topaz-mainline-ab.img` = `Image.gz` + 修正済み DTB を結合 + 観測 initramfs |
| DTB の修正 | ① `/memory` を実機 live.dts の実マップに置換（upstream はサイズ 0 のプレースホルダ）② `cpu@100`/`cpu@500` を `enable-method = "none"` に（実機はヒューズオフ） |
| 結果 | ❌ **5〜10 秒で fastboot に戻る**。USB gadget も出ず、カーネルはユーザー空間に未到達 |

**未検証の有力候補**: mkbootimg の**ロードオフセット**。LKML の caihong 手順は
```
mkbootimg --base 0x00000000 --kernel_offset 0x00008000 --ramdisk_offset 0x01000000 \
          --second_offset 0x00f00000 --tags_offset 0x00000100 --pagesize 4096 --header_version 4
```
を明示している。我々は既定値で作ったため、ABL が期待するアドレスとずれている可能性がある。
**次に試すべきはこれ**（stock boot.img の `unpack_bootimg --format mkbootimg` と突き合わせる）。

### 10-3. 実機操作の追加知見

- **失敗したら即復旧**。モニタを続けるとリトライ（6回）を使い切って救援 fastboot 行きになる。
- `dtbo_a` を消したままにすると fastboot のフラッシュが
  `Requested download size is more than max allowed` で失敗する。EDL で書き戻すか、
  セッションが通常に戻るのを待つ（実際、数十秒後に通常セッションへ戻って成功した）。
- **EDL は何度でも使える**（このセッションで 3 回）。座標は `boot_a` = LUN4 / sector 112006。
  `dtbo_a` など他のパーティションも `edl w` で書ける。

### 10-4. ドライバ・パネル調査の結論（サブエージェント2本）

**パネル — 真偽の判定**

| 主張 | 判定 |
|---|---|
| OnePlus Pad 2 / Pad Pro (`caihong`) とパネルモジュールが同一 | ❌ **別物**（caihong=CSOT PPC100HB1-1 12.1" 3000x2120 / topaz=11.1" 3200x2000） |
| DDIC と DSI 構成が同一 | ✅ **NT36532、dual-DSI bonded + dual-DSC、4lane×2、slice-per-pkt=2、DSC v1.2** |
| 基板配線まで一致 | ✅ reset 133 / TE 86 / led_en 89 / bais_enp 90 / bais_enn 91 / touch reset 161・irq 162 |
| 旧メモの「同一チップ構成」 | **DDIC の意味では正しい**（パネル流用可の意味では誤り） |

**新規ドライバは不要**

| 対象 | 状況 |
|---|---|
| パネル | 上流に **`panel-novatek-nt36532.c`**（2026-08-31 drm-misc-next、7.4-rc1 予定）。**`panel_info` を1つ足すだけ**。`slice_per_pkt=2` の DPU/DSI 対応は**我々のツリーに既に入っている**（確認済み） |
| タッチ | レジスタマップ一致を 3 情報源で検証（`chip_ver_trim_addr = 0x1FB104`）。**`lolipuru/kernel_lenovo_sm8650` に topaz 専用の下流ドライバ**（`CONFIG_ARCH_TOPAZ=y`、`NT36XXX_SPI/nt36xxx.c` 4091行＋mem_map 703行、ペン対応） |
| バックライト | 最大のギャップと思われたが解決。`aw37504` は輝度 IC ではなく**バイアス(VSP/VSN)レギュレータ AW3750x**。Lenovo 下流に `drivers/regulator/aw3750x.c`(2271行)。輝度は panel DCS 0x51（12bit, max 0xFFF） |
| DTS の雛形 | `RubyLegend/opd2403-postmarketos`（OnePlus Pad 2、Display/Touch 動作報告）がほぼそのまま使える |

**重要な注意**（サブエージェントの指摘）:
- 上流 `panel-novatek-nt36532.c` は **`ctx->dsi[1]` から DCS/PPS を送る**前提。
  topaz の `qcom,master-dsi` の向きが逆だと画面が出ない（未確定）。
- caihong の out-of-tree パッチ（`0004` sync-mode / `0005` slice_per_pkt / DPU 系）は
  **上流とコンフリクトするので持ち込まない**。
- `tb371fc-desktop/devicetree` は **同じ NT36532** を使う Lenovo 兄弟機（SM8250）で、
  dual-DSI DSC video の DTS 例として参考になる。

---

## 11. 追記（2026-09-30）— ROW 復旧の全記録と「リージョンマーカー」の発見

### 11-1. 【最重要】ABL の互換性チェックは `vendor_boot` の FDT 内マーカーを見ている

CN ハード（MTM `ZAG60074CN`）に **ROW ファーム（.082）** を入れると、起動時に
Lenovo ロゴ画面で赤字で

> **The current system is not compatible with hardware.The device will power off automatically**

が出て起動しない（電源が落ちる）。**この原因は `vendor_boot.img` の中の 6 箇所の文字列**だった。

```
端末の元（CN ハードで動いていた .070）: 6 × ".PRC"   ← これでないと通らない
ROW ROM の .082                      : 6 × ".ROW"   ← これだと弾かれる
```

FDT プロパティとして、**前後のバイトが完全に同一**の形で入っている:

```
03 00 00 00 04 00 00 00 | 2e 50 52 43 (".PRC") | 00 00 00 00 03 00 00 00 04 00 00 00
03 00 00 00 04 00 00 00 | 2e 52 4f 57 (".ROW") | 00 00 00 00 03 00 00 00 04 00 00 00
```

**プロパティ長が 4 で同じなので、その場で書き換えても FDT の構造は壊れない**（実測で `.PRC` 8 / `.ROW` 2
になり、動いていた端末と完全一致。サイズも不変）。

→ **LTBox の「リージョン変換」が `vendor_boot` の `.PRC`↔`.ROW` を書き換えるのは、まさにこのチェックを
通すためだったと確定。** 変換方向は「ハードウェアの地域に合わせる」向き。

**注意**: この6箇所は **ROM ごとに位置が違う**（.070 と .082 で約 70KB ずれる）。必ず前後24バイトの
パターンで置換すること。

### 11-2. ROM の入手経路（確定）

| 経路 | 内容 |
|---|---|
| **Lenovo 公式 LSA API**（要 Lenovo ID） | `getNewResourceBySN.jhtml` / `getNewResourceByImei.jhtml` / `getNewResource.jhtml`（モデル+countryCode）。`X-Device-Fingerprint` は `common/rsa.jhtml` の公開鍵で `"{unix_ms}\|{Authorization}\|{InterfaceName}interface"` を RSA PKCS#1 v1.5 暗号化して base64。**フィンガープリントは1回使い切り**（2回目は `413 Fingerprint used.`）。ログインは `POST dictionary/getApiInfo.jhtml` に `{"key":"TIP_URL"}` → 返る OAuth2 URL をブラウザで開き、`SoftwareFix://callback?...` を取得 |
| **LTBox** | `RomFiles/` に ROM を置いて焼く（`Users/<user>/Downloads/RomFiles/<ROM名>/` を作る） |
| lolinet ミラー | `https://mirrors.lolinet.com/firmware/lenowow/2025/Yoga_Tab_2025/TB710FU_ROW/` に **.059** のみ |
| 手元 | Windows SSD の `Users/ryout/Downloads/RomFiles/` に .082 があった（現在は空） |

**ROW の正式名は `Lenovo Yoga Tab (TB710FU) - Type ZAG6`**。`getPadFlashingMachine`（CN の QFIL 配布）は
CN の MTM でしかヒットしない（ROW の MTM は存在しない）。

### 11-3. 【バグ】`super` の書き戻しは「パーティション相対」で組むこと

`rawprogram_unsparse0.xml` の `start_sector` は**ディスク絶対セクタ**。`super` は**絶対セクタ 9608
(0x2588000) から始まる**ので、チャンクを素直に書くと **39MB ずれる**。

```
誤: super_1.img → sector 9608（絶対値そのまま）  → 39MB ずれ、geometry が 0x2589000 に
正: super_1.img → sector 0   （9608 を引く）    → geometry が仕様どおり 0x1000 に来る
```

検証方法: 組んだイメージの **offset 4096 に `0x616C4467`（LP geometry）**、
**offset 12288 に `0x414C5030`（LP metadata header）** があれば正しい。
`lpunpack` で論理パーティション名（`system_a` 等）が読めればさらに確実。

`edl w <partition> <file>` は GPT から開始セクタを解決して書くので、**この罠は手動で `super` を
組み立てるときだけ**発生する。

### 11-4. 復旧の実績（今日の最終形）

最終的に **手元の ROW .070 フル ROM を焼いて復旧**した。結果:

```
ビルド  : TB710FU_ROW_OPEN_USER_Q00019.0_A16_ZUI_17.5.04.070_ST_260621（元と同一）
slot    : _a   verifiedbootstate: orange
userdata: 2.6GB そのまま残存 ✓
root    : 失われた（init_boot が純正に戻ったため。LTBox で再取得可能）
```

**教訓**:
- `super` を消しても、**同じビルドの ROM さえあれば userdata は無傷で戻せる**
- `recovery_a` を書き換えると slot A が起動しなくなる（AVB のハッシュ記述子）
- リージョン違いの ROM は「互換性チェック」で止まる（`vendor_boot` のマーカー）
- **EDL は何度でも使える**。`edl w` は絶対パスで、`setactiveslot`/`reset` に `--memory=ufs` を付けない

---

## 12. 追記（2026-09-30 続き）— mainline 再挑戦と「ABL の即時拒否」

### 12-1. ACLaniakea の文書群から公式ロードマップを入手

`ACLaniakea/coloros-pad-fixes`（TB710FU 専用の ColorOS 16 移植プロジェクト、★29）の
`docs/` に**そのまま使える設計文書**があった。ローカルに保存済み（`~/tb710fu-research/coloros-ref/`）。

| 文書 | 内容 |
|---|---|
| `主线Linux内核与ArchLinux启动可行性说明.md`（396行） | **本プロジェクトの設計書そのもの**。二路線（A: 既存 Lenovo 6.1 カーネルで鎖を検証 / B: 主线 + 最小DTS）、六核の MPIDR 警告、reserved-memory を実機 FDT から移植せよ、**セキュアブート優先順位**、M0〜M4 の検収条件 |
| `内核兼容性与后续移植说明.md`（25KB） | ベースライン確定（GKI ビルド `13606743` / common commit `5c2cea985a84…` / `MODVERSIONS=y`）、外掛モジュールの A/B/C 級分類、**禁止事項**（別ビルドの `.ko` を載せるな／**回帰検証前に唯一起動スロットを書くな**） |
| `修复汇总.md`（105KB）／`LSPosed-…md` | 修正の全記録 |

**同プロジェクトの kernel-compat/configs/** には **端末の純正カーネル config**（`stock-6.1.128-ab13606743.config`）、
Droidspaces 化 config（r2/r3）、ABI シンボルリストがあった。**純正 config との差分はわずか21行**で、
中身は `SYSVIPC` / `POSIX_MQUEUE` / `IPC_NS` / `USER_NS` / `PID_NS` / `DEVTMPFS` などの
**コンテナ用オプションだけ**。つまり「Lenovo 純正カーネル + 21行 = Droidspaces カーネル」。

**前提 ROM の正体**: `OPD2513` = **OnePlus Pad 3 Pro（SoC は SM8850）** の ColorOS 16 を
TB710FU（SM8650Q）へ移植したもの。**SoC をまたぐ移植**なので、リポジトリは修正側だけを配布し、
移植 ROM 自体は配布していない（フォークでもない）。

### 12-2. 【実装】実機 reserved-memory の移植と DTB の修正

`live.dts` から **54 ノードの reserved-memory** を抽出し、そのうち **37 ノード**（reg 付き）を
`sm8650-lenovo-topaz.dts` に移植した。**決定的な食い違い**が見つかった:

| 領域 | upstream `sm8650.dtsi` | **実機** |
|---|---|---|
| **`hwfence`** | `0xe6440000` | **`0xd4e23000`** ← アドレスが全く違う（サイズは同じ 0x2dd000） |
| `mpss@8bc00000` | 0xf400000 | **0x0**（未使用） |
| `qdss` / `trust-ui-vm` / `oem-vm` | no-map | **shared-dma-pool** |
| `splash_region@d5100000` / `chipinfo@81cf4000` / demura | **無い** | あり |

→ upstream のままだと**本当に守るべきファームウェア領域が未予約**になり、カーネルが踏んで即死しうる。
移植後は DTB で `hwfence-shmem reg=<0x00 0xd4e23000 0x00 0x2dd000>` を確認済み。
`/memory`（実機の穴あきマップ）と CPU（`cpu@100`/`cpu@500` を `enable-method="none"`）も再確認。

### 12-3. 【重要な気づき】路線Aは「設計ミス」で失敗していた

「純正カーネル + 我々の initramfs」で鎖を検証する路線Aは失敗したが、原因は**我々の側**だった:

- **GKI の UFS/USB ドライバはモジュールで、その実体は `init_boot` のラムディスクの中にある**
- 我々はそれを busybox に**置き換えた** → UFS も USB も動かない → **gadget も ESP ログも出ない**
- `retry 7→6`（＝カーネルは起動した）ので、**鎖自体は通っていた**と判断できる
- 正しい路線Aは「GKI ラムディスクを保ったまま、init をフックする」形（KernelSU/Magisk と同じ）

### 12-4. 【訂正】「1秒未満で拒否」は測定アーティファクトだった

当初「ABL が我々のイメージを1秒未満で拒否している」と書いたが、**これは誤り**。
1秒刻みで観測した時点で **`getvar` が全て空**（＝すでに**救援 fastboot**）であり、
**起動を試みていない状態を測っていた**。つまり証拠になっていない。

正しい事実:
- 起動を試みた場合は `slot-retry-count` が減る（実測: 7→6）
- 失敗は**数秒以内**（10秒刻みの観測で fastboot に戻っている）が、正確な時間は未測定
- 救援 fastboot は `getvar` 全滅 + `reboot` 不能で判定できる（これは確立済み）

正しい測定手順（次回）:
1. **正常な fastboot** であることを検証（`getvar max-download-size` が答えること）
2. `set_active a` で **retry=7 を確認**
3. **再起動の前に**1秒刻みの監視を開始する
4. 再起動して USB が消えている時間を測る（瞬時 = 拒否 / 数秒 = カーネルが動いた）

### 12-5. 副産物（今日確定した技術的事実）

| 事項 | 内容 |
|---|---|
| AVB vbmeta の flags オフセット | **`AVB0` + 120**（4バイト BE）。112 は rollback_index（8バイト）で**間違いやすい** |
| `avbtool --prop` の書式 | **`KEY:VALUE`**（コロン。`=` は Malformed property になる） |
| flags=3 の作り方 | 既存 vbmeta の flags を 3 に書き換えるだけでは**署名が無効**になる。`avbtool make_vbmeta_image --flags 3` + **chain 記述子（testkey 公開鍵）で再署名**するのが正しい |
| 端末の vbmeta 署名鍵 | **AOSP testkey**（`2597c218aae470a130f61162feaae70afd97f011`）。秘密鍵は手元（`signing/testkey_rsa4096.pem`）にあり、**再署名可能** |
| `init_boot` の中身 | `kernel_size: 0` + ramdisk のみ（Android 13+ の GKI ラムディスク格納先）。UFS/USB などのモジュールもここ |
| 復旧手順（実証） | EDL で `boot_a`/`dtbo_a` を書き戻し → `setactiveslot a` → `reset` → **そのまま Android が起動**（`set_active` すら不要なことがある） |

### 12-6. 【朗報】ABL のコードを展開してロジックを直接読めるようにした

`abl_a` は ELF だが**中身が圧縮**されていて（エントロピー 7.964/8.0）オフラインでは読めなかった。
しかし **ELF のセグメント内 offset 4216 に LZMA ブロック**があり、`lzma.decompress(data[4216:],
format=FORMAT_ALONE)` で **671,944 バイトに展開できた**（文字列 2,568個）。

```python
import lzma
d=open('abl.elf','rb').read()
open('/tmp/abl_decomp.bin','wb').write(lzma.decompress(d[4216:], format=lzma.FORMAT_ALONE))
```

**ビルドパスも判明**: `/home/buildslave/jenkins_build/**topaz_w_mp_row_wifi_db**/.../QcomModulePkg/...`
＝この ABL は ROW/WiFi 版 topaz 用。

**リージョンチェックの正体（コード内の文字列で確定）**:
```
"The current system is not compatible with hardware.The device will power off automatically "
"region is not match,shutdown device!"          ← 判定メッセージ
"GetBoardRegion gpio %d = %d"                   ← 基板のリージョンを GPIO で読む
"readcountry from devinfo: %a" / "DevInfo.device_info_region.region:%a"
" androidboot.region=" / " androidboot.countrycode="
```
→ **ABL は「基板のリージョン（GPIO ストラップ＝この個体は CN）」と「イメージ側のリージョン」を照合**し、
不一致なら電源を切る。**2026-09-30 の実機での発見（`vendor_boot` の `.ROW`→`.PRC` で直った）が
ABL のコードで裏付けられた。**

**カーネル/DTB 読み込みのロジック（文字列から読める）**:
```
"Kernel mode check 32/64: KernelLoadAddr->magic_64 (%x) KERNEL64_HDR_MAGIC = %x"
"Single appended DTB found" / "Not the single appended DTB"
"DTB offset is incorrect, kernel image does not have appended DTB"
"Kernel size is over the limit"                     ← ★サイズ上限が存在する
"Not Enough space left to load kernel image"
"Patched kernel detected"
"Boot image header OS version == 0"
"the input data is not a gzip package."
"Decompressing kernel image failed!!!"
"Kernel Size 1/2/Actual: 0x%x" / "Kernel Load Address: 0x%x"
```

**分かったこと**:
- ABL は **appended DTB を扱える**（"Single appended DTB found"）→ caihong 方式は理にかなっている
- **カーネルサイズ上限がある**。動作実績のあるイメージは全て **35MB 前後**
  （純正 .070=35.4MB / .082=35.6MB / Droidspaces=35.0MB）に対し、**我々の mainline は 42.4MB**
- `os_version` は**全イメージで 0**（純正も含む）なので原因ではない
- boot ヘッダは全イメージで同一（hdr 4 / hdr_size 1584 / sig 0）なので原因ではない

**次の一手**: ABL 自身のログを読む。この端末は `LOGFS` パーティションを持ち（UEFI 設定の
`SpecialLogPartition = "LOGFS:\"`）、ABL もログを残すはず。**EDL で `logfs` と `misc` を吸い出せば、
拒否理由がそのまま書かれている可能性が高い。**

---

## 13. 【最重要・2026-09-30 最終】mainline カーネルは起動していた — 5秒でパニックしている

### 13-1. 今日のテストがすべて無効だった理由

ABL の A/B スロット制御には**独特の挙動**があり、これが今日一日の実験をすべて無効にしていた。

```
slot-unbootable:a    : yes      ← 起動に1回失敗すると即座に立つ
slot-retry-count:a   : 4
```

| 事実（実測） | 意味 |
|---|---|
| **起動に1回失敗すると ABL は即 `slot-unbootable: yes` を立てる** | リトライ残数に関係なく1回でマークされる |
| `slot-unbootable: yes` の間、ABL は**起動を試みずに** fastboot へ直行する | ＝ サブ秒の「瞬時 fastboot」。これを image 拒否と誤認していた |
| 解除できるのは **`fastboot set_active a`** だけ | `edl setactiveslot a` **では解除されない**（今日何度もこれで嵌まった） |
| `misc` を丸ごとゼロにしてはいけない | BCB の command 以外は元から空だが、**先頭32バイトだけ**を消すのが正しい |
| BCB の `bootonce-bootloader` は `fastboot reboot` では消えない | fastboot ループの一因 |

**正しいテスト手順（確立）**:
```
1. fastboot set_active a      → unbootable:no / retry:7 を必ず確認
2. fastboot flash <partition> <image>
3. fastboot erase dtbo        （自前 DTB に overlay を当てさせない場合）
4. fastboot set_active a      → ★もう一度（フラッシュ後も状態を確定）
5. fastboot reboot
6. 1秒刻みで USB を監視（消えている秒数を測る）
```
**この手順を踏まない実験は「そもそも起動していない」ので無意味。** 今日の最初から最後までの mainline
テストはこれを欠いていた。

### 13-2. 決定的な測定結果

手順を守って実行したところ（2026-09-30 17:01）:

```
17:01:01  usb=18d1:d00d   （fastboot）
17:01:02  usb=absent      ← 再起動
17:01:03  usb=absent
17:01:05  usb=absent
17:01:06  usb=absent
17:01:07  usb=18d1:d00d   ← 約5秒で fastboot に戻る
```

**デバイスは約5秒間 USB から消えた。** ABL のイメージ拒否はサブ秒なので、これは
**カーネルが実際に走って約5秒で死んでいる**ことを意味する。

**そして「5秒」は決定的な数字**: Android カーネルは `CONFIG_PANIC_TIMEOUT=5` なので、
**パニック → 5秒後に自動再起動** の挙動と完全に一致する。

### 13-3. 結論と次の一手

**mainline カーネルは起動する。ただし約5秒でパニックしている。**

- DTB（`/memory` 実機値 + 6コア + reserved-memory 37ノード移植）は効いている（ABL は受理している）
- パニックの原因は**未観測**。コンソールが無く、`panic_timeout=5` で即再起動するため

**次の一手（提案）**: **recovery 経由で pstore を読む**
```
fastboot set_active a
fastboot reboot recovery      ← recovery の adb は root で動く
adb shell cat /sys/fs/pstore/dmesg-ramoops-0
```
カーネルはパニック時に dmesg を `record-size`(0x40000) の ramoops レコードに保存する。
Android 本体は起動していないので**上書きされていない可能性が高い**。ここに mainline が
死んだ理由がそのまま残っている。

### 13-4. 今日作った資産

```
uefi/out/topaz-routeB-noramdisk.img   mainline Image(非圧縮) + 実機DTB、ramdisk 0
uefi/out/topaz-routeB.img             gzip 版（ABL は非圧縮の方が素直）
uefi/out/topaz-routeB-raw.img         同上
abl-log/abl_decomp.bin                ABL を LZMA 展開したコード（671KB、文字列 2,568）
abl-log/misc_bcb_clear.img            BCB の command だけ消した正しい misc
routeA-backup/                        路線A検証時の init_boot / vbmeta の退避
~/tb710fu-research/coloros-ref/       ACLaniakea の設計文書4本（本プロジェクトの設計書）
```

**ABL のリージョンチェック実装（コード内文字列で確定）**:
```
"GetBoardRegion gpio %d = %d"        ← 基板リージョンを GPIO で読む（この個体は CN）
"region is not match,shutdown device!"
"The current system is not compatible with hardware.The device will power off automatically "
```

---

## 14. 追記（2026-09-30 深夜）— root 取得とパニック痕跡の不在

### 14-1. KernelSU Next を導入（アンチロールバックの懸念は不要）

`init_boot` に KernelSU Next（LKM）を焼いて root を取得した。

**アンチロールバックは関係ない**（理由を vbmeta の構造で確認）:
```
vbmeta の init_boot 記述子 = Hash descriptor（Salt + Digest + Flags）で rollback_index を持たない
→ rollback protection は vbmeta 側の rollback_index で効くので、init_boot の差し替えでは発動しない
唯一の影響は「vbmeta のハッシュと不一致」だが、この端末は unlocked（verifiedbootstate=orange）で
検証がスキップされ、実際に売却時の構成が KernelSU 入り init_boot で動いていた
```

### 14-2. 【診断】mainline は「最初の1秒以内」に死んでいる

root が入ったので `/sys/fs/pstore/` を読んだ結果:

| ファイル | 内容 |
|---|---|
| `console-ramoops-0` | 122,740 バイト。**中身は Android カーネルのログのみ**（`Linux version` は 6.1.128-ab13606743 の1件だけ） |
| `dmesg-ramoops-*` | **存在しない** |
| `pmsg-ramoops-0` | 772 バイト |

mainline の痕跡（`7.2.0` / `Machine model` / `Booting Linux` / `initramfs`）は **0件**。

**解釈**: ramoops のコンソールダンパーはドライバ初期化（~1-2秒）で登録されるため、
**それより前にカーネルが死ぬと何も記録されない**。つまり mainline は
**「起動はするが1秒以内に死ぬ」**。USB が3〜5秒消えるのは watchdog か `panic_timeout=5` による
リセットまでの時間と解釈できる。

### 14-3. 次にやるべきこと（観測手段の確保）

**① フレームバッファをコンソールにする**
ABL は起動ロゴ用のフレームバッファを持つ（`splash_region@d5100000`, 43MB）。
DTB に `simple-framebuffer` ノードを追加し、`CONFIG_DRM_SIMPLEDRM` + `fbcon` + `console=tty0` にすれば
カーネルのメッセージが画面に出る。UEFI の白文字が見えていた経路と同じなので、画面に文字が出るはず。

**② カーネルを最小構成にする（ACLaniakea 文書の推奨どおり）**
現在の Image は defconfig+ で 42MB。最小 config（Qualcomm + GIC/timer/PSCI + RPMh + TLMM + UART +
UFS/USB + ramoops のみ、他は全部 off）にすれば:
- 早期ハングの原因そのものを消せる可能性が高い
- サイズが縮んで ABL の「Kernel size is over the limit」にも余裕ができる
- ramoops まで到達すればパニック理由が `dmesg-ramoops-0` に残る

**root は既に入ったので、カーネルが数秒でも生存すれば理由が読める。**

### 14-4. 今日確立した運用知識（まとめ）

| 項目 | 内容 |
|---|---|
| **テスト手順** | `set_active a` → flash → `erase dtbo` → **`set_active a`** → reboot → 1秒刻み監視 |
| **`slot-unbootable`** | 起動失敗1回で即立つ。ABL は起動を試みずに fastboot へ直行（サブ秒の「瞬時 fastboot」） |
| **解除** | `fastboot set_active a` のみ。`edl setactiveslot a` では解除されない |
| **`misc`** | 丸ごとゼロにしない。**先頭32バイト(command)だけ**消す |
| **`bootonce-bootloader`** | `fastboot reboot` では消えない（fastboot ループの一因） |
| **recovery の adb** | **使えない**（`adbd` が SELinux context エラーで SIGABRT）。ただし **fastbootd (`18d1:d001`) は使える** |
| **root の復活** | KernelSU Next (LKM) を `init_boot` に焼くだけ。アンチロールバックは無関係 |
| **ABL のコード** | `abl.elf` 内 offset 4216 の LZMA を展開すると 671KB のコード＋2,568文字列（判定ロジックが読める） |

---

## 15. 追記（2026-09-30 夕方）— 進捗確認と「最小構成カーネル」の制作

### 15-1. 進捗確認で判明した「文書の誤り」2 点（訂正）

**① §13-2 の「5秒 = CONFIG_PANIC_TIMEOUT=5」は誤り。**
我々のビルド（`linux/build/.config`）は **`CONFIG_PANIC_TIMEOUT=0`**。「パニック→5秒後に自動再起動」の想定は成り立たない。
したがって観測された「約5秒で fastboot に戻る」は **panic_timeout ではなく、ファーム／ハイパーバイザ要因のリセット**（15-4）と解釈すべき。

**② §14-2 の「mainline は最初の1秒以内に死んでいる」は根拠が弱い。**
pstore を読んだのは **Android に復帰した後**で、Android のカーネルが起動時に ramoops を自分のログ（`console-ramoops-0` 122KB、6.1.128 のみ）で上書きしている。
§14-2 の表に見えているのは「mainline の痕跡が無い」のではなく「**Android が上書きした後のログ**」。よって「1秒以内に死亡」は断定できない。
（デバイスは「起動して数秒後にリセット」されている可能性が高い）

### 15-2. logfs は空だった（§12-6 の調査線はクローズ、ただし新たな観測路に転用）

`~/tb710fu-work/abl-log/logfs.img`（8MB、EDL 吸い出し）を解析:
- 非ゼロバイトは先頭 497 バイトのみ（FAT12 のブートセクタ文字列だけ）
- → **ABL は LOGFS にログを残していない。「LOGFS から拒否理由を読む」は不要**

一方「**空 = 誰も使っていない安全なスクラッチ領域**」であることが判明。
ramoops と違い **リセットで消えない**（DRAM ではない）ため、**initramfs が dmesg を生で書く観測チャネルに転用**した（15-5）。

### 15-3. 最小構成カーネル（§14-3 の②）— 制作結果

スクリプト: `tools/topaz-minimal.sh`（リポジトリに追加。`--build` / `--no-init-patch` 付き）

| 項目 | 参照（全部入り） | 最小構成 |
|---|---|---|
| config 行数 | 4,924 | **2,096**（591 シンボル無効化） |
| Image サイズ | 42,301,952 bytes | **22,532,608 bytes（約47%減）** |
| boot.img | topaz-routeB-noramdisk.img 42.4MB | **topaz-min.img 22.7MB** |

- 他 SoC 43 個の ARCH を無効化 → pinctrl/PHY/SCSI HBA/USB ホストが芋づる式に消える
- 巨大サブシステム（DRM/FB/SOUND/MEDIA/WLAN/BT/PCI/MMC/HID/THERMAL/各種 FS）を無効化
- **観測チャネルはビルドインで死守**: UFS(SCSI_UFS_QCOM + PHY_QCOM_QMP_UFS)、USB gadget(configfs+ACM)、VFAT/EFI partition、PSTORE_RAM/CONSOLE/PMSG、GENI serial console
- 産物: `uefi/out/topaz-min-Image` / `topaz-min.dtb` / `topaz-min.img`、`linux/build-min/`（作業ツリー。参照の `build/` は触っていない）

### 15-4. 新事実: 5秒リセットの候補と、この構成で「できないこと」

**watchdog 説は DTS で否定された。**
- downstream DT（dtb_0.dtb 等）に APSS watchdog ノード無し。PMIC PON（pon@1300, `qcom,pmk8350-pon`）にも wdt 子ノード無し。
- mainline 側も pmk8550.dtsi の pon は pwrkey/resin のみ。
- → `qcom-wdt` / `pm8916-wdt` は**バインド先が無い**（=m のままでも影響なし）。
- 残る候補は Gunyah ハイパーバイザ側の watchdog（downstream の `qcom,gh-watchdog`）や ABL の内部タイマー。**mainline 側から直接握る手段は今のところ無い**。

**USB gadget 経路は最小構成では期待できない。**
- `QCOM_PMIC_GLINK` は **`depends on DRM`**（DP altmode のため）。DRM を落とした本構成では有効化不可。
- この端末の DTS は `dr_mode="otg"` + `usb-role-switch` + pmic_glink 接続なので、ロールスイッチ無しでは **UDC が生えない**。
- → 15-5 の **logfs 観測路が本命**。ガジェットは「出たらラッキー」程度。

### 15-5. initramfs の観測性修正（`init.orig` にバックアップ）

元の init は最後に無条件で `exec /bin/sh` する。この端末には UART が繋がっておらず、コンソールが開けない場合 `sh` は即 exit → カーネルは "Attempted to kill init" で停止 → ハング → 数秒後にファーム要因のリセット。**このため「起動できても見えずに死ぬ」状態だった。**

修正内容（`tools/topaz-minimal.sh` が適用、再実行でも冪等）:
1. **logfs へ dmesg を生書き出し**（本命）: `/sys/class/block/sd*/uevent` から `PARTNAME=logfs` を探し、先頭に `TOPAZ-LOGFS v1` マジック＋dmesg を書く。Android 復帰後に
   `adb shell su -c 'dd if=/dev/block/by-name/logfs bs=1M | grep -a -m1 -A200 TOPAZ-LOGFS'`
   で回収できる。
2. **コンソールが開けない場合は exit せず永久に居座る** → カーネルが生きていれば USB デバイスも出たまま。
3. `/dev/ttyGS0` が生えていればそこにシェルを生やす（対話手段）。

### 15-6. 次の一手（実機テスト）

最小構成カーネル（topaz-min.img）を焼いて以下を観測する:
1. **logfs 回収（本命）**: initramfs 到達の有無と dmesg 全文が取れる。生きていれば「死因の特定」はここで決着する。
2. USB 監視（§13-1 の手順どおり `set_active a` → flash → `erase dtbo` → `set_active a` → reboot）
3. initramfs 到達を確認できたら ⇒ パネル/フレームバッファ（§14-3 の①）に進む。DRM は落としているが、CONFIG_DRM=y にすれば QCOM_PMIC_GLINK も戻り USB も復活する（「USB と画面」は PMIC_GLINK 経由で同じ DRM 依存にぶら下がっている）。

復旧は従来どおり `boot-stock-latest.img` を boot_a に書き戻すだけ。

### 15-7. 今日の成果物リスト

```
tools/topaz-minimal.sh                       最小構成 config+ビルドスクリプト（リポジトリ）
uefi/out/topaz-min-Image                     最小 Image（22.5MB）
uefi/out/topaz-min.dtb                       同 DTB（138,680 bytes、参照と同一）
uefi/out/topaz-min.img                       boot.img（22.7MB、Image+DTB、ramdisk 0）
linux/build-min/                             最小構成のビルドツリー
initramfs/init.orig                          修正前の init（バックアップ）
initramfs/init                               観測性修正済み（logfs + idle + ttyGS0）
```

---

## 16. 追記（2026-09-30 夜）— 最小構成カーネルの実機テスト結果（仮説の排除）

### 16-1. テスト手順の確立（再現可能にした）

`tools/topaz-test-cycle.sh <boot.img> [--watch N]`：
flash → erase dtbo → set_active a → reboot → 1秒刻み USB 監視 → 自動で純正へ復旧 →
Android 起動後に logfs / pmsg を回収。1サイクル約 5〜6 分。

### 16-2. 最小構成カーネルの実機挙動（確定）

| 観測 | 結果 |
|---|---|
| ABL の受理 | ✅（ロゴが 10〜30 秒表示される＝カーネルは起動している） |
| USB 不在 | **約11秒 →（fastboot 1秒）→ 約14秒 → fastboot で安定**（2回試行構造） |
| initramfs 到達 | ❌ logfs 書込みなし・pmsg 痕跡なし・USB gadget (1d6b:0104) 出ず |
| スロット | `unbootable:a=no` のまま（失敗しても即 unbootable にはならない場合がある） |

→ **カーネルは起動するが init に届く前に毎回 ~11秒で死ぬ。しかも不可視（全チャネル空）。**

### 16-3. 仮説の排除（全部「変化なし」＝11s/14s が不変）

| 仮説 | 試したこと | 結果 |
|---|---|---|
| RAM マップ（高域領域） | `mem=1600M` | 変化なし |
| UFS ドライバ | `SCSI_UFSHCD/QCOM` 等を全無効化 | 変化なし |
| USB ロールスイッチ | `dr_mode="peripheral"`（diag DTS） | ガジェット出ず、変化なし |
| Gunyah watchdog | `CONFIG_GUNYAH_WATCHDOG=y`（SMCCC 経由） | 変化なし |
| シリアル printk の詰まり | コンソール全廃 `loglevel=3` | 変化なし |
| panic_timeout | 元々 `CONFIG_PANIC_TIMEOUT=0` | —（誤りは §15-1 で訂正済み） |

参考: 全部入りカーネルは **約5秒**で死ぬ（§13）→ 最小構成だと 11-14秒まで延びる。
「小さくすると長生きするが、ある時点で必ず死ぬ」＝**固定タイマー的なリセット**の存在を強く示唆。

### 16-4. 新事実（今回はっきりしたこと）

- **ストック Android のカーネルには watchdog デバイスドライバが一切無い**（`/proc/config.gz`）。
  → 「watchdog ドライバ無しで死ぬ」は誤り。ストックは別経路で回避している。
- ストック dmesg にも gunyah / hypervisor の記録なし → 通常起動で Gunyah 系は休眠の可能性。
  `hypervisor { qcom,gh-watchdog }` ノードは存在するが、devlink は pmic-pon-log への依存のみ。
- ABL コード内の watchdog は **「Fastboot: Couldn't disable watchdog timer」1箇所のみ**（fastboot 時）。
- XBL SC ログ: `boot_wdog_disable_check` あり。リセットは常に **"PM: Reset by PSHOLD / Hard Reset"** で、
  クラッシュ・パニック・TZ の記録は無い。
- `pstoredump`（128MB, FAT32）は pstore ではなく **部品の保管場**（IMAGE=旧カーネル等）だった。
- Android の live FDT: `splash_region = 0xd5100000 / 0x2b00000`（我々の値**と一致**＝FB アドレスは正しい）、
  パネル = `qcom,mdss_dsi_nt36532_wqhd_dual_dsi_dsc_vid`（NT36532, dual-DSI+DSC）。
- **レスキュー fastboot の発現と復帰**: 連続起動失敗後、getvar 全滅＋ダウンロード拒否になることがある。
  復帰は `fastboot reboot` を打つと**通常 fastboot に戻る**（これを発見）。

### 16-5. 現時点の最有力仮説と残る手段

**最有力**: 「~11秒の固定リセット」はファーム/ハイパーバイザ側の OS 起動タイマーで、
  ストックは downstream 固有の何か（smem 通知等）で解除しているが、mainline はそれをしていない。
  カーネル側のドライバ調整では消せない可能性が高い（ここまでの全試行で不変のため）。

残る可視化手段（優先度順）:
1. **FB コンソールのジオメトリ試行**（1600x2000 / 24bpp 等。splash アドレスは確定済みなので、フォーマットさえ合えば見えるはず）
2. **UART テストポイント**（ハード。分解 or テスタ針が必要）
3. **UEFI/GRUB ルート再開**（README の「本命」。ESP はスロットB + recovery_b 戦略で slot A を汚さない）
4. ドライババイセクトの継続（注: 11s が不変なので、原因がドライバでない可能性が高い）

### 16-6. 今日（夜）の成果物

```
tools/topaz-test-cycle.sh       実機テスト自動化（flash→監視→自動復旧→回収）
linux/build-min/.config         GUNYAH_WATCHDOG=y / UFS 有効 の最終形
arch/arm64/boot/dts/qcom/sm8650-lenovo-topaz-diag.dts   USB peripheral 強制（診断用）
arch/arm64/boot/dts/qcom/sm8650-lenovo-topaz.dts.bak-2051  DTS 修正前バックアップ
/tmp 配下の variant 一覧        mem1600 / nosmp / clkip / mc4 / noufs / gwdt / quiet / diag
```

---

---

## 15. 追記（2026-09-30 深夜2）— UEFI ルートの本命原因を特定（EnableShell）

### 15-1. 参照元の正体を再確認

| 項目 | 内容 |
|---|---|
| 型番 | **TB321FU** = Lenovo **Legion Y700**（`kirby`、同じ SM8650） |
| 成果物の出所 | `GUF296/mu_aloha_platforms` branch **`8650-test`** / `Platforms/LanaiPkg`（Project Mu） |
| カスタム GRUB | `GUF296/grub2` branch `qcom-rampartition-directboot`（`linuxdirect` / `qcomfdtmem`） |
| ESP 構成 | `GUF296/ubuntu-y700-build-ci` |

**今回 clone して判明したこと**: `Platforms/LanaiPkg/Device/qcom-8650/Binaries/` に
**SM8650 の DXE バイナリ一式が公開されている**（`DisplayDxe.efi` 等）。
一方 `build_cfg/` には `sm8550.json` / `sm8850.json` はあるが **`sm8650.json` が無い**。
→ **バイナリは揃っているがビルド設定だけが欠けている**（再ビルドの余地あり）。

### 15-2. ★ 真犯人: ` EnableShell = 0x1 `

`uefiplatLA.cfg` は FD 内に**平文の RAW セクション**として入っている（0xD03C 付近、3873 バイト）。
全文を読んだところ、**決定的な行**があった:

```
[Config]
Version = 3
MaxMemoryRegions = 74
[ConfigParameters]
ConfigParameterCount = 64
PlatConfigFileName = "uefiplatLA.cfg"
OsTypeString = "LA"
# Force booting to shell whilst in pre-silicon phase
EnableShell = 0x1                    ★★★ 強制的に UEFI Shell へ
SecPagePoolCount = 0x800
SharedIMEMBaseAddr = 0x14680000
NumCpus = 8
NumActiveCores = 8                   ★ topaz は6コア
SpecialLogPartition = "LOGFS:\"
MaxLogFileSize = 0x400000
DefaultChargerApp = "QcomChargerApp"
DefaultBDSBootApp = "LinuxLoader"
EarlyInitCoreCnt = 2
EnableDisplayThread = 0x1            （並行初期化。0 にすると同期化されて悪化するので触らない）
EnableDisplayImageFv = 0x0
EnableMultiCoreFvDecompression = 1
```

**`EnableShell = 0x1` は「pre-silicon 段階で強制的に Shell に入る」設定**。
9/29 に画面に出ていた黒地の白文字は **UEFI Shell** であり、**Shell に入ると BDS が ESP を探して
`\EFI\BOOT\BOOTAA64.EFI` を起動する流れに進まない**。これが「GRUB が動かなかった」原因。

### 15-3. パネル: topaz と同じ NT36532 が既に入っていた

`DisplayDxe.efi` には **3 つのパネル定義**が平文 XML で埋め込まれている:

```
dsi_kirby_nt36523_csot_dsc_vid        ← Y700 のパネル
lapis_tianma_nt36532_dsc_3k_video     ← Lenovo Lapis（BOE/Tianma の NT36532、2944x1840）
lapis_boe_nt36532_dsc_3k_video
"MDPPlatformSelectPanelConfig boe check by lcd id"
"Detected panel id:%08x"
```

| | topaz (TB710FU) | lapis |
|---|---|---|
| DDIC | **NT36532** | **NT36532**（同じ!） |
| 解像度 | **3200x2000**（実機 `wm size` = 2000x3200） | 2944x1840 |
| Dual-DSI | ✓ | ✓ |
| DSC | slice **800**x20, 2/pkt | slice **736**x20, 2/pkt |
| モード | video | video |

**DDIC が同じで DSC 構成も近い** → パネル XML を topaz のタイミングに書き換えれば
**UEFI のコンソールが読めるようになる可能性が高い**（XML は平文なので編集可能）。
現状は解像度不一致で**真っ白**になり、文字が読めない。

### 15-4. 実機テスト結果（2026-09-30 21:53）

2 バイトだけパッチした FD（`EnableShell=0x0` / `NumActiveCores=6`）で boot_a を焼いて起動:

```
21:53:53  usb=absent   ← 再起動
21:54:00  usb=absent
21:55:00  usb=absent
21:57:02  usb=absent   ← 3分以上、fastboot に戻らない
```

**これまでは 3〜5秒で fastboot に戻っていた**のが、**fastboot に落ちてこなくなった** ✓
（＝ UEFI が制御を握り続けている）。ただし:

- 画面は **真っ白**（パネルは駆動されているが解像度不一致で文字が読めない）
- **USB gadget は出ず** → mainline カーネルの initramfs までは到達していない

**成果物（書き込み済み）**:
```
uefi/out/uefi-topaz-fdpatched.img   EnableShell=0x0 / NumActiveCores=6 の FD 入りペイロード
pstoredump                          ESP 96MB を最新 DTB で書き直し済み（TOPAZBOOT）
```

### 15-5. 次にやること

1. **パネル XML を topaz 用に書き換える**（`DisplayDxe.efi` 内の平文 XML の解像度・porch・
   DSC slice を 3200x2000 / slice 800x20 に変更）→ **画面が読めるようになる**（最大の観測手段）
2. **USB キーボード + OTG で UEFI Shell に入る**（`EnableShell=0x1` に戻せば Shell が使える。
   UEFI が USB host になれば**画面上で直接デバッグできる**）
3. `build_cfg/sm8650.json` を自作して**正規の再ビルド**に挑戦（バイナリは揃っている）
4. `/dtb/platform.dtb` と `/Image` を ESP で差し替えながら段階的に切り分け
   （GRUB の `timeout` を長くして、GRUB メニューが出るかどうかだけでも見る）

---

## 16. 追記（2026-09-30 深夜3）— LOGFS ログ有効化テストの結果

### 16-1. パッチ版（3バイト）でテスト

```
EnableShell             = 0x0   ← 強制 UEFI Shell を解除
NumActiveCores          = 6     ← topaz は6コア
EnableLogFsSyncInRetail = 0x1   ← UEFI のログを LOGFS へ
```

boot_a に焼いて起動（22:01:13）→ **USB が 160 秒以上消えたまま**（fastboot に戻らず）✓
＝ UEFI が制御を握り続けている。ただし:

- **画面は真っ白**（文字なし）
- **USB gadget は出ず**（mainline カーネルの initramfs まで未到達）
- **LOGFS は完全に空のまま** ✗（差分 0 バイト、ファイルなし）

### 16-2. 「真っ白」の解釈（9/29 との違い）

| 設定 | 画面 |
|---|---|
| 9/29 `EnableShell = 0x1` | **黒地に白文字**のコンソールが見えた |
| 今回 `EnableShell = 0x0` | **真っ白**で文字なし |

→ **Shell が画面を初期化していた**。BDS は画面を描き直さないため、パネル解像度不一致
（UEFI は kirby/lapis の解像度、topaz は 3200x2000）と相まって真っ白になる。
**「真っ白」は異常ではなく、Shell を止めた結果として説明がつく。**

### 16-3. LOGFS にログが出なかった理由（推定）

Qualcomm の cfg の注記:
```
## LogFs partition
## NOTE: Ensure logfs bin is flashed from /Tools/binaries ##
```
→ **専用ツール（/Tools/binaries）で整形した logfs パーティションが必要**な可能性が高い。
我々の logfs は mkfs しただけの FAT12（8MB、非ゼロ 497 バイト＝メタデータのみ）で、
**ABL も UEFI も一切書き込んでいない**（before/after で差分ゼロ）。

### 16-4. 次にやるべきこと（優先順）

1. **USB OTG + キーボードで UEFI Shell に入る** ★最有力
   - `EnableShell = 0x1` に戻す（Shell に入る。9/29 に画面が出ていたのはこの設定のため）
   - USB キーボードがあれば **UEFI の中で対話的にデバッグできる**
   - `map` / `fs0:` / `ls` で **ESP が見えているか**を確認
   - ESP が見えれば `\EFI\BOOT\BOOTAA64.EFI` を**直接実行**して GRUB を起動
   - `bcfg boot add` で**ブートエントリを作成**できる（固定ディスクでは BootXXXX が必要な可能性）
2. **パネル解像度を合わせる**（`DisplayDxe.efi` 内の平文 XML を topaz 用に書き換え）
   - ただし FD 内では **LZMA 圧縮**されているため、FFS を再構築して差し替える必要がある
   - リポジトリ側には**非圧縮の `DisplayDxe.efi`** があるので、UEFITool 等で置換できる可能性
3. **`DefaultBDSBootApp = "LinuxLoader"` を見直す**
   - 起動オプションが無いとき BDS は Qualcomm の `LinuxLoader` を起動する。
     これが ESP の GRUB ではなく LinuxLoader に入って止まっている可能性がある
4. `build_cfg/sm8650.json` を自作して**正規の再ビルド**（バイナリは repo に揃っている）

### 16-5. 成果物（すべて保存済み）

```
uefi/out/uefi-topaz-fdpatched.img    3バイトパッチ版 FD 入りペイロード（最新）
uefi/out/esp-topaz-v2.img            最新 DTB 入り ESP 96MB
pstoredump（端末内）                 上記 ESP を書き込み済み（TOPAZBOOT）
abl-log/logfs-after-uefitest.img     UEFI テスト後の LOGFS（空であることの証拠）
abl-log/logfs-before-uefitest.img    テスト前の LOGFS
uefi-patch/y700-fd-topaz.bin         パッチ版 FD 本体（差分3バイト）
```

---

## 17. 追記（2026-10-01 未明）— UEFI 観測の全滅と UART への収束

### 17-1. UEFI のログを取る試み（失敗）

`uefiplatLA.cfg` の以下を有効化した FD を作って実機テスト:

```
EnableShell = 0x1                    （Shell に入る）
NumActiveCores = 6
EnableLogFsSyncInRetail = 0x1        （LOGFS へ同期）
UARTLogBufferSize = 0x19000          （★コメントアウトを解除＝ログバッファ有効）
EnableUefiSecAppDebugLogDump = 0x1   （TZ ログ）
```

**結果: LOGFS は完全に空のまま**（差分 0 バイト、ファイルなし）。
cfg の注記 `## NOTE: Ensure logfs bin is flashed from /Tools/binaries ##` の通り、
**logfs は専用ツールで整形したバイナリを焼く必要があり、普通の FAT12 では認識されない** と判断。

### 17-2. 試して失敗した観測手段（まとめ）

| 手段 | 結果 | 理由 |
|---|---|---|
| 画面を読む | ✗ | パネル解像度不一致（UEFI は kirby/lapis の解像度、topaz は 3200x2000）で文字が極小。50MP のカメラでも焦点距離が足りず読めない |
| USB キーボード | ✗ | UEFI が USB ホストモードにならず、VBUS が出ない（＝デバイスモードのまま） |
| HDMI / DP 出力 | ✗ | DP Alt Mode も立ち上がらない |
| LOGFS ログ | ✗ | 専用フォーマットが必要 |
| `startup.nsh` 自動実行 | ✗ | ESP のルートに置いたが実行されず（fs0 でない / `-nostartup` の可能性） |
| `pstore` / `ramoops` | ✗ | カーネルが ramoops 初期化前に死ぬため痕跡なし |

**ただし「UEFI が動いている」証拠はある**（§15 の対照実験）:
`EnableShell` の1バイトを 1→0 に変えただけで画面の挙動が「黒地に白文字」→「真っ白」に変化した。
**ABL は FD 内の cfg を読めない**ので、これは **UEFI が cfg を読んで動いている証明**。

### 17-3. ★ UART が最強の観測手段（ピンまで特定）

`live.dts` の `stdout-path` が **デバッグ UART を明示**していた:

```
stdout-path = "/soc/qcom,qupv3_2_geni_se@8c0000/qcom,qup_uart@89c000:115200n8"
```

そして **mainline の `sm8650.dtsi` では、そのアドレスのノードがこう定義されている**:

```dts
uart15: serial@89c000 {
    compatible = "qcom,geni-debug-uart";     // ★ デバッグ UART そのもの
    ...
};
```

**我々の topaz DTB も既に一致している**:
```
serial0 = "/soc@0/geniqup@8c0000/serial@89c000"
stdout-path = "serial0:115200n8"
```

**→ UART を取れば ABL / XBL / UEFI / mainline カーネルの全部が同じ線に出る。**

**ピン（`qupv3_se15_2uart`）**:

| 信号 | GPIO | 接続先 |
|---|---|---|
| **TX** | **GPIO30** | USB-UART アダプタの **RX** |
| **RX** | **GPIO31** | USB-UART アダプタの **TX** |
| GND | 基板 GND | アダプタ GND |

**⚠️ レベルは 1.8V**（5V/3.3V を直結すると SoC を壊す）。1.8V 対応の USB-UART か、
レベルシフタを挟むこと。**115200 8N1**。

（他の UART: `qupv3_se14_4uart` = gpio24-27〔4線〕、`qupv3_se7_2uart` = gpio62/63 は周辺機器用）

### 17-4. 次にやること

1. **分解写真を探す**: `TB710FU` / `Xiaoxin Pad Pro GT` / `TB321FU`(Y700) の分解記事・修理動画に
   **テストパッドの写真**があることが多い（GPIO30/31 のラベルや、SoC 近くの小さいパッド）
2. 見つからなければ **背面を開けて基板を撮影**（カメラはこの距離なら問題ない）→ 写真から判断
3. **1.8V USB-UART** を接続 → コンソール取得

**まだ試していないソフト側の道**:
- `startup.nsh` を `logfs` / `rawdump` / `boot_b` にも置く（fs0 をカバーする）
- `DisplayDxe.efi` のパネル XML を topaz 用に書き換えて FFS を再構築（UEFITool）
- `build_cfg/sm8650.json` を自作して正規リビルド

（追記 2026-10-01）— UEFI 再起動と写真撮影の実施

`uefi-topaz-log.img`（EnableShell=0x1）を boot_a に焼いて再起動。
- USB は 2分半以上 fastboot に戻らず（UEFI が制御を保持、§16 と同じ）
- 画面は**黒地に白文字の UEFI コンソール**（写真撮影 OK。ただし解像度不一致で文字は読解不能＝既知の制約）
- 復旧: 電源+音量下（強制オフ）→ 電源+音量上（fastboot）→ 純正 boot_a 書き戻し → set_active a → Android 復帰（hash 照合一致）
- pstoredump は ESP（TOPAZBOOT）のまま（Android 起動には影響なし＝この状態がデフォルト化している）
