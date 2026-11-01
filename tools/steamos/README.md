# tools/steamos — TB710FU の SteamOS(UFS) を PC 側で組み立てる道具

実機が手元に無くても、`work/steamos/steamos-root.ext4`（SteamOS ARM v1.4 sm8650 の
ext4 ルート 12.1 GB）に対して作者 `lich-wang/tb710fu-hyperos-steamos` の payload を
適用できる。ホストに有効な `sudo` が無いので、特権 Docker コンテナ内で loop マウントする。

| スクリプト | 作用 |
|---|---|
| `apply_payload.sh` | 作者の `steamos/install_payload.sh` をオフライン適用（7.2.6 モジュール + `depmod`、`steamos/rootfs` オーバーレイ、`/etc` 下層へのコピー、`.wants` リンク、SSH 鍵）。作者スクリプトは `/home/steamos` が無いと `chown` で止まるので、ここで失敗する前提 |
| `finalize_image.sh` | 冪等な後始末: `/home/steamos` 作成 + 鍵、`sshd` 有効化、`home.mount` / `steamos-sm8550-expand-home` の mask（**下層 `/etc`**）、`systemd-hwdb`、`gamescope-session` の touch-mode パッチ、`tb-bootlog.service` 追加、永続ジャーナル、`e2fsck` |
| `fetch_vendor_firmware.sh` | **Android 起動中**に実行。vendor ファームを tar で吸い出し、`/sys/fs/pstore`（= 前回起動のカーネルコンソール）を回収。`--steamos-dd` で steamos パーティション先頭 12 GiB も吸い出す |
| `map_vendor_firmware.py` | 吸い出した tar を作者 DTB が要求するパス（`qcom/sm8650/xiaoxin/gt/...` 等）に配置。Lenovo の音声トポロジに作者の I2S_SINK→TDM_SINK 修正を当てる |
| `inject_firmware.sh` | `work/steamos/firmware/` を rootfs イメージへコピーし、DTB が要求するパスの有無を検証 |
| `extra/` | rootfs に入れる追加ユニット: `tb-bootlog.service` + `/usr/local/sbin/tb-bootlog`（黒画面ブートでも `/var/log/tb-boot/` に診断を残す） |
| `verify_boot_image.py` | boot v4 イメージの検証: `ramdisk_size`、cmdline、**埋め込み initramfs の busybox が aarch64 か**、指定 DTB がバイト一致で埋まっているか |
| `pack_boot_fixed.sh` | kShimC 用 boot_b を 3 種生成（`normal` / `diag` / `visible-diag`）+ 全数検証 + SHA256SUMS |
| `usb-tools.sh` | DBH シェルのサンドボックスに `/dev/bus/usb` が無いための迂回: 特権 docker（host network）で `fastboot`/`adb`/`usb0` 設定/ssh |
| `read_bootlog.sh` | Android から dd した steamos パーティションの写しから `/var/log/tb-boot` を回収 |
| `flash.sh` | sha256 照合して `steamos` + `boot_b` を書き、active=b で再起動 |

## 絶対に忘れないこと: kernel/build.sh の busybox はホスト arch 依存

作者の `kernel/build.sh` は `cp /bin/busybox ../initramfs/busybox` をやるだけで、
`docker/kernel-build` は `FROM debian:trixie` + `busybox-static`。**x86_64 ホストでビルドすると
initramfs に x86_64 の busybox が入り、arm64 カーネルは `/init` を exec できず「No working init found」で無言停止**する
（2026-11-01 の黒画面の真因）。ビルドは必ず `kernel-build-x`（aarch64 クロスコンパイラ入り）で、
`ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-` を付け、**生成後に `verify_boot_image.py` で busybox=aarch64 を確認**する。

## 順番

```bash
# 1. オフライン（実機不要）
bash tools/steamos/apply_payload.sh          # 作者 payload 適用（既適用なら No-op 相当）
bash tools/steamos/finalize_image.sh         # 仕上げ + 検証 + fsck

# 2. 実機: Android に戻して回収（黒画面の原因究明が先。pstore は上書きされる前に）
adb devices && bash tools/steamos/fetch_vendor_firmware.sh
python3 tools/steamos/map_vendor_firmware.py
bash tools/steamos/inject_firmware.sh

# 3. 実機: fastboot
fastboot flash steamos work/steamos/steamos-root.ext4
fastboot flash boot_b  work/kshim-build/boot_b-steamos-clean.img
fastboot --set-active=b && fastboot reboot
```

## メモ

- `work/steamos/`（イメージ・鍵・ファーム）は `.gitignore` 済み。秘密鍵 `work/steamos/keys/` は絶対にコミットしない。
- `--privileged` コンテナは loop デバイスのノードを作る必要がある（`mknod /dev/loop-control c 10 237`）。
- `systemd-hwdb` は Debian trixie では `udev` パッケージ。生成した `hwdb.bin` の形式がイメージ内の systemd と
  合わない場合があるため、`finalize_image.sh` は magic (`KSLPHHRH`) を比較して不一致なら元に戻す。
