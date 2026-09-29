# TB710FU (Lenovo Xiaoxin Pad Pro GT 11.1) に Droidspaces を入れる

純正 ZUI のまま、root 済みの Lenovo Xiaoxin Pad Pro GT 11.1 に
[Droidspaces](https://github.com/ravindu644/Droidspaces-OSS) を導入するための一式です。

対象端末のカーネル: `6.1.128-android14-11-g5c2cea985a84-ab13606743`（純正のまま）

---

## 0. 前提と、確定している事実

| 項目 | 値 |
|---|---|
| 端末 | TB710FU（Lenovo Xiaoxin Pad Pro GT 11.1） |
| ROM | `TB710FU_ROW_OPEN_USER_Q00019.0_A16_ZUI_17.5.04.070_ST_260621`（Android 16 / ZUI 17.5.04.070、ROW） |
| スロット | `_a`（A/B 構成。`03` のスクリプトは現在のスロットを自動で見る） |
| SoC / プラットフォーム | SM8650Q / pineapple（Adreno 750 系） |
| カーネル | GKI 6.1.128、build `13606743`、commit `5c2cea985a84` |
| vendor モジュール | 289 個（Lenovo 純正） |
| 必要な root | KernelSU-Next（LKM。`init_boot` 側に入っている） |
| Droidspaces | v6.6.0 |

> 実機で `uname -r` が `6.1.128-android14-11-g5c2cea985a84-ab13606743`、
> `su -c id` が `uid=0 ... context=u:r:ksu:s0` であることを確認済み（前提条件は充足）。

### 純正カーネルで足りないもの

公開されている純正 config と、実機で検証済みの Droidspaces 版 config を diff した結果、
**不足は次の 8 項目だけ**でした。逆に namespace / cgroup / netfilter / OverlayFS などは
純正のまま既に揃っています。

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

そのため **APK を入れるだけでは動かず、カーネルの再ビルドが必要**です。

### この端末の「当たり」な点

- 純正 config と、実機で動いている Droidspaces 版 config が両方公開されている
  （[ACLaniakea/coloros-pad-fixes](https://github.com/ACLaniakea/coloros-pad-fixes) の
  `kernel-compat/configs/`）
- そのカーネルは Lenovo の 289 個の vendor モジュールに対して
  **3615 個の (シンボル, CRC) 対で不一致 0** を実測済み
- 純正のソース commit・ツールチェーン・ABI 基準がすべて特定できている

---

## 1. 危険な落とし穴（先に読む）

### 1-1. kABI パッチは必須

`CONFIG_SYSVIPC` / `CONFIG_POSIX_MQUEUE` / `CONFIG_IPC_NS` を有効にすると
`struct task_struct` のレイアウトが動き、**エクスポートされた全シンボルの CRC が変わり**、
289 個の vendor モジュールが全部ロードを拒否されます。結果、**起動第一画面で再起動**します。

対策として、SysV IPC のフィールドを GKI がベンダー向けに予約している
`ANDROID_KABI_RESERVE` スロットへ退避させるパッチを当てます（`01-prepare.sh` が自動で適用）。
既定ではこの端末専用に書かれた ACLaniakea 版を使います。

### 1-2. `TRIM_UNUSED_KSYMS` と `DEBUG_INFO_BTF` は絶対に触らない

この 2 つを片方でも切ると、同じく CRC が公式とずれて vendor モジュールが全滅します。
`01-prepare.sh` は最終 `.config` を検査し、落ちていれば**ビルド前に停止**します。

### 1-3. release 文字列（vermagic）を一致させる

vendor モジュールは `6.1.128-android14-11-g5c2cea985a84-ab13606743` という
release 文字列でビルドされています。自ビルドの release が 1 文字でも違うと
vermagic 不一致でロードが拒否され、画面・カメラ・WiFi が死ぬか起動しません。

tar 展開したソースには `.git` が無いため接尾辞が自動生成されません。
`01-prepare.sh` は `LOCALVERSION` を明示的に渡し、`prepare` 後の
`include/config/kernel.release` を期待値と照合して、違えば**ビルド前に停止**します。

### 1-4. ネット上に転がっている手順は信用しない

`CONFIG_DEVTMPFS` を有効にするために `init/Kconfig` を `sed` で書き換える手順が
出回っていますが、**android14-6.1 の GKI では不要**です。DEVTMPFS は
`drivers/base/Kconfig` に `depends on` 無しで定義されており、そのまま有効にできます。
（実際、その手順を使ったリポジトリは CI が連続失敗しています。）

---

## 2. 必要なもの

- Linux PC（x86_64）
- `adb` / `fastboot`、`python3`、`curl`、`tar`
- ディスク空き **40GB 程度**（ソース 5GB、ツールチェーン 3GB、out 20GB、DL 数 GB）
- 初回ダウンロード: ソース 227MB + Clang 1GB 超 + その他
- bootloader unlock 済み、KernelSU-Next が動作していること
- 端末側で「USB デバッグ」を有効化し、PC を許可しておくこと

> **`WORK` を `/tmp` に置かないでください。** Linux の `/tmp` は tmpfs（RAM）の
> ことが多く、ソースとツールチェーンで RAM を食い潰します。実ディスク上
> （例 `$HOME/tb710fu-work`）を指定してください。

---

## 3. 手順

### ステップ 0: 純正ファームと復旧手段を確保

Lenovo タブは **EDL（9008）での復旧**が効くので、純正ファーム一式を先に手元へ
落としておいてください。そのうえで最優先はバックアップです。

```bash
export WORK=$HOME/tb710fu-work
bash scripts/03-repack-and-flash.sh backup
```

`$WORK/kernel-backup/` に `boot` / `init_boot` / `dtbo` / `vendor_boot` が退避されます。
**`boot-stock-latest.img` は絶対に消さないでください。**

### ステップ 1: 準備（ソース取得・パッチ・config）

```bash
bash scripts/01-prepare.sh
```

ここで以下が検証され、問題があればビルド前に停止します。

- 実機の `uname -r` が `6.1.128-android14-11-g5c2cea985a84-ab13606743` か
- 必須オプションがすべて `.config` で `y` になったか
- `TRIM_UNUSED_KSYMS` / `DEBUG_INFO_BTF` / `MODULE_SIG` が維持されているか
- `kernel.release` が期待値と一致するか

### ステップ 2: ビルドと ABI ゲート

```bash
bash scripts/02-build.sh
```

- `Image` をビルド（5〜30 分）
- `vmlinux.symvers` を生成
- `verify-abi.py` が公式 `Module.symvers` と突き合わせ

**`PASS` が出るまで絶対に書き込まないでください。** `FAIL` の場合は
原因（config の取りこぼし / ツールチェーン違い）を潰してからやり直します。

### ステップ 3: 再パックと書き込み

```bash
bash scripts/03-repack-and-flash.sh repack
bash scripts/03-repack-and-flash.sh flash
```

`repack` は**純正 boot.img のヘッダをそのまま使い、kernel だけ差し替え**ます。
`init_boot`（KernelSU-Next 本体）と `vendor_boot` には触りません。

### ステップ 4: 検証

```bash
bash scripts/03-repack-and-flash.sh verify
```

見るべき点:

- `uname -r` が期待どおり
- `su -c id` が通る（KernelSU-Next が生きている）
- vermagic 不一致 / Unknown symbol のログが**空**
- vendor モジュールがロードされている

### ステップ 5: Droidspaces 本体

1. [Droidspaces v6.6.0 APK](https://github.com/ravindu644/Droidspaces-OSS/releases/latest) をインストール
2. root を許可して起動（初回に backend を自動配置）
3. **Settings → Requirements → Check Requirements** が全 PASS を確認
4. Containers タブ → クラウドアイコン → リポジトリから Debian を選んで Download → Install

GPU は Adreno なので **Turnip** が本命です（VirGL は Mali / PowerVR 向け）。
v6.3.0 以降は X サーバーがコンテナ起動時に自動で立ち上がるため、
Termux 側の操作は不要です。

---

## 4. トラブルシューティング

| 症状 | 原因 | 対処 |
|---|---|---|
| 起動第一画面で再起動を繰り返す | kABI パッチが効いていない | `rollback` で戻し、`PATCH_FILE=droidspaces-6_7_8` など別版で再ビルド |
| 起動するが画面 / カメラ / WiFi が死ぬ | release 文字列（vermagic）不一致 | `kernel.release` を確認し `LOCALVERSION` を調整 |
| `dmesg` に `disagrees about version` | CRC 不一致 | ABI ゲートを再実行。`TRIM_UNUSED_KSYMS` / `DEBUG_INFO_BTF` を確認 |
| `mkbootimg` が署名関連で失敗 | boot に GKI 署名が付いている | `args.txt` から `gki_signing_*` を外して再パック |
| AVB で起動拒否 | vbmeta の検証 | 純正 `vbmeta` を書き戻すか、検証無効の vbmeta を使う |
| Requirements で項目が赤い | その config が足りない | `.config` を確認し、`config-droidspaces.fragment` と突き合わせる |
| どうしても復旧できない | — | EDL（9008）で純正ファームを書き戻す |

### 別の kABI パッチを試す

```bash
PATCH_FILE=droidspaces-6_7_8 bash scripts/01-prepare.sh
bash scripts/02-build.sh
```

`01-prepare.sh` は次を `$WORK/patches/` に用意します。

- `aclaniakea-sysvipc-slots`（既定。この端末専用、`ANDROID_KABI_RESERVE` の 5/6/7 を使用）
- `droidspaces-6_7_8` / `droidspaces-1_2_3` / `droidspaces-3_4_5`（Droidspaces 公式の代替版）

---

## 5. ファイル構成

```
tb710fu-droidspaces/
├── README.md                        この手順書
├── config-droidspaces.fragment      純正 → Droidspaces の config 差分（9 項目）
└── scripts/
    ├── 01-prepare.sh                取得・パッチ適用・config 適用と検証
    ├── 02-build.sh                  ビルドと ABI ゲート
    ├── 03-repack-and-flash.sh       バックアップ / 再パック / 書き込み / 復旧
    └── verify-abi.py                公式 Module.symvers との CRC 照合
```

作業ディレクトリ（既定 `$HOME/tb710fu-work`）:

```
tb710fu-work/
├── src/                 カーネルソース（android14-6.1 @ 5c2cea985a84）
├── out/                 ビルド成果物（Image, vmlinux.symvers, .config）
├── toolchain/           公式 Clang r487747c
├── ref/                 公式 Module.symvers / 実機 config
├── patches/             kABI パッチ 4 種
├── mkbootimg/           AOSP の再パックツール
└── kernel-backup/       純正パーティションのバックアップ（消さないこと）
```

---

## 6. 免責

カーネルの書き換えは**文鎮化のリスク**を伴います。ここに書いた内容は
公開情報と実機で検証済みのレシピを突き合わせて組み立てたものですが、
**あなたの端末での動作を保証するものではありません**。
必ずバックアップを取り、EDL 復旧手段を確保したうえで、自己責任で実行してください。

特に次の 2 点は、この手順で意図的に純正から変更している箇所です。

- `CONFIG_MODULE_SIG_PROTECT` を `n` に落とす（未署名モジュールを許す方向。セキュリティは僅かに緩む）
- カーネルに SysV IPC / 追加 namespace を有効化する（カーネル攻撃面が広がる）
