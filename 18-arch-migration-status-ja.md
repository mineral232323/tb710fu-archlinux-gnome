# 18. Arch Linux ARM 移行の途中経過と、次に起動を観測するための手順

## 1. いまの状態（2026-11-02 22:00 時点）

| 項目 | 状態 |
|---|---|
| `steamos` パーティション | **Arch Linux ARM の rootfs を書き込み済み**（12 GiB イメージ、fsck クリーン、LABEL=arch-root） |
| `boot_b` | ポリシールーティング有効の 7.2.6 カーネル（usb-peripheral DTB）。**Arch 用に差し替え不要** |
| slot | `fastboot --set-active=b` 済み（b = Arch） |
| **実機** | **USB から完全に消えて停止**（panic_timeout=0 のため、起動失敗＝halt で復帰しない） |
| 復旧手段 | 電源 15 秒長押し → 音量下＋電源で fastboot。`fastboot --set-active=a` で Android に戻れる |

SteamOS の rootfs は実機からは消えたが、**イメージと手順はローカルに保持**（`work/steamos/steamos-root.ext4`, sha256 `cd5e5b21…`）。
Android（slot A）は無傷。

## 2. 何が起きたか（推定）

- Arch rootfs の書き込み自体は成功（fastboot `OKAY`、`e2fsck` クリーン、イメージ検証済み）。
- 再起動後、**USB NCM も ssh も出ず、約 5 分で端末が USB から消えた**（＝カーネル/init が停止）。
- 同じカーネルで SteamOS は起動できていたので、**rootfs 側（systemd 起動 or switch_root 後）で止まった可能性が高い**。
- ただし panic しても `PANIC_TIMEOUT=0` で再起動しないため、**ログがどこにも残らず目視もできない**。

## 3. 切り分け用に用意したもの（`work/arch/boot/`）

| ファイル | 内容 | sha256 |
|---|---|---|
| `boot_b-arch-debug.img` | Image-archdbg + usb-peripheral DTB + **`panic=15`**。通常どおり rootfs へ進むが、**`switch_root` 前にバックグラウンドで NCM + telnetd を起動**するので、userspace が死んでもシェルが残る | `1b52aa3a…` |
| `boot_b-arch-diag.img` | Image-archdbg + diag DTB（`tb710fu.diag`）。rootfs に入らず diag シェル（NCM + telnet） | `01ca2099…` |

`Image-archdbg` の変更点は initramfs の `init` に 3 行（各 `switch_root` の直前に `sh /diagbg.sh &`）を足しただけ。
`/diagbg.sh` は NCM gadget（172.16.42.1）+ udhcpd + telnetd を張り、**switch_root 後もプロセスとして生き残る**
（telnetd の子シェルは新 root の `/bin/sh` を使うので Arch 側でも動く）。

## 4. 次の手順（実機が戻ったら）

```bash
# 1) 電源 15 秒長押し → 音量下＋電源で fastboot
fastboot devices
fastboot flash boot_b work/arch/boot/boot_b-arch-debug.img
fastboot --set-active=b && fastboot reboot

# 2) 50 秒ほどで NCM が上がる（ホスト側）
ip -br addr | grep 172.16.42          # enp... = 172.16.42.x が付く
# telnet でシェル（diagbg）
python3 tools/steamos/tb-telnet.py "uname -a" "ls /dev/sda15" "mount -t ext4 /dev/sda15 /mnt && ls /mnt/usr/lib/systemd/systemd"
```

シェルが取れたら、Arch rootfs を調べる：

```sh
mkdir -p /mnt; mount -t ext4 /dev/sda15 /mnt
ls /mnt/sbin/init /mnt/usr/lib/systemd/systemd
cat /mnt/etc/fstab; cat /mnt/etc/machine-id
ls /mnt/var/log/journal 2>/dev/null && journalctl --root=/mnt -b --no-pager | tail -50
chroot /mnt /usr/bin/systemd-analyze verify 2>&1 | head -30
chroot /mnt /usr/lib/systemd/systemd --test --system 2>&1 | head -40   # ユニット読み込みの不備
```

- `journalctl --root=/mnt` に何か残っていれば、そこで systemd の失敗箇所が分かる。
- 何も残っていなければ **switch_root 直後〜journald 起動前**に死んでいるので、
  `systemd --test` の出力と `/etc/fstab`・`/etc/machine-id`・`/sbin/init` を確認。
- 画面（パネル）は kShimC のメニュー画像が残っているだけの可能性が高い（fbcon は出ていない）。

### 復旧（Arch をいったん諦める場合）

```bash
fastboot --set-active=a          # Android に戻す
# または SteamOS に戻す
fastboot flash steamos work/steamos/steamos-root.ext4
fastboot flash boot_b  work/steamos/boot-fixed/boot_b-steamos-fixed-normal.img
```

## 5. 事前に確認済みの「Arch イメージの中身」

- `/sbin -> usr/bin`、`/usr/bin/init -> ../lib/systemd/systemd`（initramfs の `switch_root /sbin/init` と整合）
- `/usr/lib/systemd/systemd` (200 KB)、`systemctl`、`bash`、`/etc/os-release`（Arch Linux ARM）、`/etc/ld.so.cache` すべて存在
- `/etc/machine-id` は空ファイル（systemd が初回生成する仕様）
- `/etc/fstab` = `LABEL=arch-root / ext4 defaults,noatime 0 1`、fs の LABEL も `arch-root` で一致
- モジュール `7.2.6-tb710fu`（1,653）、ファーム 3,595 ファイル（`gen70900_sqe.fw`・`zap`・`novatek_ts_fw` 含む）
- `multi-user.target.wants`: `sshd tb-growfs tb-usb-ncm tb-usb-route`、`systemd-firstboot`/`networkd` は mask
  （※ `sshd` は絶対パスリンクのため、マウントした中から `-e` で見ると存在しないように見える点に注意）

## 6. 仮説（次の観測で潰す）

| # | 仮説 | 見分け方 |
|---|---|---|
| H1 | systemd がユニット読み込みで死ぬ（`systemd --test` で判明） | diag シェルで `systemd --test` |
| H2 | rootfs のマウントに失敗し、NBD 経路で固まる | diag で `mount` を手動実行。NCM が出ていたかで判別 |
| H3 | `resize2fs`（tb-growfs）が初回起動時に失敗して停止 | `journalctl` に残る。unit を無効化して再試行 |
| H4 | カーネルが init 前に停止（kShimC/DTB 要因） | `panic=15` で再起動が起きるか、シェルが来ないかで判別 |
| H5 | console/fb の問題で「動いているのに見えない」だけ | シェルが来れば確定。画面は stale でも可 |

## 7. 現時点の成果物

- `work/arch/rootfs-arch/`（展開済み Arch rootfs・調整済み）
- `work/arch/img/arch-root.img`（12 GiB、`9c9ce9fc…` は最終編集前。以後 sha は都度 `SHA256SUMS` に記録）
- `work/arch/boot/boot_b-arch-{debug,diag}.img`
- `work/arch/Image-archdbg`（diagbg 入りカーネル）
- この文書と `17-arch-gnome-plan-ja.md`
