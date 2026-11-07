# 10. SteamOS 導入セッションの引き継ぎメモ（2026-11-01）

次セッションで**ここから再開**するための状態・成果物・次の手の一覧。
（この日のセッションは `bash` ツールが「UNKNOWN: unknown error, write」で壊れたため中断）

---

## 1. 端末の現在の状態（重要）

| 項目 | 状態 |
|---|---|
| slot | **B がアクティブ**（kShimC + 作者の Linux 7.2.6 + 内蔵 SteamOS） |
| 起動結果 | kShimC メニュー → 選択 → **画面真っ黒（バックライトのみ点灯）で停止** |
| Android（slot A） | 残っている。ただし **userdata を 86.7 GiB に縮小済み**なので、起動時に /data は初期化される |
| 内蔵パーティション | **GPT 変更済み・検証済み**: `userdata` 86.7 GiB（`5105064..27836415`）/ `steamos` 128 GiB（`27836416..61390842`、名前 `steamos`）。プライマリ・バックアップ両方の CRC 一致確認済み |
| `steamos` の中身 | SteamOS ARM v1.4 sm8650 の ext4 ルート（12.1 GB）を `fastboot flash steamos` で書込済み（13 分割・247 秒・全部 OKAY） |
| `boot_b` | `work/kshim-build/boot_b-steamos-clean.img`（kShimC + Linux 7.2.6 + 作者の埋め込み initramfs） |
| 復旧（Android に戻す） | 電源 15 秒長押し → **音量下＋電源で fastboot** → `fastboot --set-active=a` → `fastboot reboot` |

> 黒画面のままなので、**fastboot に入るには物理キー操作が必要**（kShimC メニューからも Advanced → Fastboot 可）。

---

## 2. 今回分かったこと（重要な技術的事実）

1. **kShimC の構成は動く**: 作者の DTB + kShimC + 7.2.6 カーネルで、**メニュー表示 → カーネル → 埋め込み initramfs まで到達**。
   - 以前「メニューで止まる」のは**作者 init が NBD 待ち**していたため（`tb710fu.nbd`）。`steamos` パーティションがあればそちらを優先する。
2. **initramfs は kShimC の Blob では渡せない**（この kShimC ビルドは非対応）。**カーネル Image に焼き込む**方式（`CONFIG_INITRAMFS_SOURCE=initramfs.list`）。
3. Meteoric の 7.2.0 カーネルは当機で 0.3 秒台に `platform_probe` の WARN 連発 → リセット（原因未特定）。
4. `sgdisk`（Android の gptfdisk 1.0.9.2）は**マウント中の GPT 変更で失敗**する（`Error: UNKNOWN: unknown error, write`）。
   → **GPT を Python で生成して `dd` で書く**方式に切り替えて成功（`work/device/gpt_primary.bin` / `gpt_backup.bin`）。
5. 生の `dd` は通る（書いた内容の md5 一致を確認済み）。
6. USB メモリ起動は断念: 手持ちが USB-A のみ＋ハブが給電されず、タブレットの USB-C に直挿し不可。
7. PC は `sudo` が使える（**ユーザーがパスワードを入れれば**）。私（エージェント）は非対話なので使えない。ブロックデバイス書込も不可（`/dev/sda` は root:disk、私は disk 外）。

---

## 3. 次にやるべきこと（優先順）

### 最有力: カーネルモジュールを SteamOS にインストールする
作者のビルド成果物には **`work/lichwang/out/modules-7.2.6-tb710fu.tar`（94 MB）**があるが、**まだ rootfs に入れていない**。
SteamOS イメージ内のモジュールは 7.2.8 用なので、**ディスプレイ（msm/panel）等が module なら黒画面の直接原因**。

```bash
# SteamOS が起動して adb が通る場合
adb push work/lichwang/out/modules-7.2.6-tb710fu.tar /tmp/
adb shell su -c 'tar xf /tmp/modules-7.2.6-tb710fu.tar -C /lib/modules && depmod -a 7.2.6-tb710fu'
```
→ 起動してこない場合は、**事前に rootfs へ入れてから再 flash** する（PC 側で `debugfs` は大量ファイルに向かないので、`e2fsck`+`mount` できる環境か、`mkfs.ext4 -d` で作り直すのが早い）。

### ログを取る手段（黒画面の原因究明）
1. **USB を挿して `adb devices`**（SteamOS には `adbd.service` がある）— 通れば `journalctl -b` で一発
2. **`tb710fu.diag` を DTB の bootargs に追加**して再パック → 作者の `/diag.sh` が走る（画面には出ないが、USB NCM 経由の情報が出る可能性）
3. 作者のカーネルには**パネルへの早期コンソールが無い**（Meteoric 版の `tbfb` コンソールは入っていない）ので、画面でログを見るのは無理。**USB 側の経路を作るのが正道**
4. 必要なら `work/initramfs/`（USB シリアル ACM コンソール付き initramfs）を焼き込んだカーネルをビルドし直す

### 代替案
- **Arch Linux ARM を `steamos` 128 GiB に入れる**（`work/arch/ArchLinuxARM-aarch64-latest.tar.gz` 取得済み）
- Meteoric 版の U-Boot ルート（`linboot` を作れば GPT 変更は不要になった: `steamos` を使える）

---

## 4. 成果物（すべて `/home/ryouta/tb710fu/` 配下）

| パス | 内容 |
|---|---|
| `work/lichwang/out/Image` | 作者の Linux 7.2.6（49 MB、kShimC 用） |
| `work/lichwang/out/sm8650-lenovo-tb710fu-kshim.dtb` | 作者の DTB（bootargs に `tb710fu.nbd`） |
| `work/lichwang/out/modules-7.2.6-tb710fu.tar` | **未インストールのモジュール（94 MB）** |
| `work/kshim-build/boot_b-steamos-clean.img` | kShimC + 7.2.6 + 埋め込み initramfs（18 MB） |
| `work/kshim-build/out/tb710fu/kShimC.bin` | kShimC 本体（4 MiB） |
| `work/kshim-build/pack_boot_kshim.py` / `pack_boot_kshim_initrd.py` | 梱包スクリプト（kShimC 用 boot イメージ生成） |
| `work/steamos/steamos-root.ext4` | SteamOS ルート（fstab 修正済み: `/home` 行を削除、overlay 側も修正） |
| `work/steamos/steamos-arm-port-sm8650-v1.4.img` | 元イメージ（16.3 GB、SHA256 検証済み） |
| `work/device/gpt_primary.bin` / `gpt_backup.bin` | 適用済みの新 GPT（検証済み） |
| `work/device/backup/boot_b-stock-*.img` | boot_b 純正バックアップ |
| `work/kbuild/linux-src/` | Meteoric 7.2.0 + 49 パッチ適用済みツリー（`panic=-1` 等を実験） |
| `work/initramfs/` | USB シリアル ACM コンソール付き initramfs（`init_boot_b-test.img`） |
| `05`〜`09` の md | FCC・2 リポジトリ・Arch 計画・Phase A 手順 |

---

## 5. 参考コマンド

```bash
# 現状確認（Android 起動中）
adb shell su -c 'sgdisk --print /dev/block/sda'

# Android に戻す（fastboot から）
fastboot --set-active=a && fastboot reboot

# SteamOS を焼き直す（PC）
fastboot flash steamos work/steamos/steamos-root.ext4

# kShimC イメージを作り直す
cd work/kshim-build
python3 pack_boot_kshim.py --boot ../device/backup/boot_b-stock-*.img \
  --shim out/tb710fu/kShimC.bin --linux ../lichwang/out/Image \
  --dtb ../lichwang/out/sm8650-lenovo-tb710fu-kshim.dtb \
  --packer src/DBKP/build/MultiBootKernelPatcher --avbtool src/avb/avbtool.py \
  --key src/avb/test/data/testkey_rsa4096.pem --out . --linux-name SteamOS --no-sign
```

---

## 6. 次セッションの最初の一手（おすすめ）

1. 電源長押し → 音量下＋電源で **fastboot** → ケーブル接続
2. **USB を挿したまま起動**して `adb devices` を確認（SteamOS の adbd が上がるか）
3. 上がれば `journalctl -b` / `dmesg` で黒画面の原因を特定
4. 上がらなければ **`modules-7.2.6-tb710fu.tar` を rootfs に組み込んで再 flash**（ディスプレイ関連 module の欠落が最有力）
5. それでもダメなら **`tb710fu.diag` を bootargs に足した DTB** で再パックし、`/diag.sh` 経由で情報を取る
