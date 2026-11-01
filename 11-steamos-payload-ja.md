# 11. SteamOS ルートへの payload 適用（オフライン）と黒画面の見立て（2026-11-01 続き）

`10-steamos-handoff-ja.md` の続き。実機は**このセッションでは未接続**（`adb` / `fastboot` とも空）だったので、
PC 側でできることを全部やった。対象は `work/steamos/steamos-root.ext4`（SteamOS ARM v1.4 sm8650 の ext4 ルート、
12,095,324,160 B、UUID `2fbb40dc-…`、ラベル `root`）。

---

## 1. 結論（先に）

1. **黒画面の最有力原因を特定した**: 昨日 flash したルートには**作者の payload が入っていなかった**。
   このカーネルは `CONFIG_DRM_MSM=m` / `panel-nt36532-…=m` / `dispcc-sm8550=m` / `sy7758=m` /
   `aw37503-regulator=m` で、しかも `modprobe.d/tb710fu-display.conf` が**全部 blacklist + `install … /bin/false`**。
   それらを順番に `modprobe -i` する `tb-native-display.service` も payload 側にしか無い。
   → **モジュールもユニットも無い昨日のルートでは KMS も fbcon も一切上がらない**。バックライトだけ点くのは ABL の残り。
   さらに作者の記録では**初回のパネル有効化に「闩鎖競合」があり、DRM を 1 回 off/on しないと黒のまま**
   （`tb-panel-cycle-py`）。これも payload にしか無い。
2. **payload 適用を完了した**（モジュール 1653 個 + `modules.dep`、`tb-*` 8 ユニット、`/etc` 下層への設定、
   `gamescope-session` パッチ、`sshd`、UFS 用 mask、起動ログ永続化）。`e2fsck` クリーン。
3. **黒画面でも拘束されない観測路を 2 本用意した**:
   - **USB NCM + ssh**（`172.16.42.1`）。`usb-role-switch` を DTS に入れてあるので、**ADSP/UCSI が無くても
     dwc3 は peripheral 固定に落ちる**＝ gadget は張れる（作者のパッチコメントで確認）。
   - **pstore（ramoops）**。作者 DTB の `ramoops@ac300000` は **Android の DTB と同一アドレス・同一レイアウト**
     （`record/console 0x40000`, `pmsg 0x80000`）。つまり **黒画面で止まった SteamOS のカーネルコンソールは
     Android を起動して `/sys/fs/pstore/console-ramoops-0` を読めば取れる**（`work/device/pstore-console-0.txt`
     が同じ経路で取れた実績）。**次に実機へ触るときは、何かを flash する前にこれを回収する**（上書きされる）。
4. **足りないのは vendor ファームだけ**。SteamOS イメージには generic な
   `qcom/sm8650/adsp.mbn` / `cdsp.mbn` / `gen70900_{sqe,aqe}.fw` / `gmu_gen70900.bin` は入っているが、
   作者 DTB が要求するのは **`qcom/sm8650/xiaoxin/gt/`** 配下の**本機 vendor 版**
   （`adsp.mdt`+`adsp.bNN`, `cdsp.mdt`+…, `gen70900_zap.mbn`, `vpu33_4v.mbn`, `novatek/novatek_nt36532_fw.bin`,
   `Lenovo-TB710FU-tplg.bin`, `aw882xx_acf.bin`, `awinic/aw88461_tb710fu.bin`）。
   zap は本機署名でないと GPU が上がらず、GPU が無いと gamescope は描けない（＝黒）。
   → **Android 起動 + root で吸い出す**手順をスクリプト化した（下記）。

---

## 2. ホスト環境の制約（実測）

| 項目 | 結果 |
|---|---|
| `sudo` | **使えない**（`/etc/sudo.conf` が uid 65534、setuid フラグ付きで sudo 自体が起動不可） |
| Docker | 使える。ただし `/dev/loop*` が無いので `mknod /dev/loop-control c 10 237` + `mknod /dev/loopN b 7 N` が必要 |
| ext4 マウント | 特権コンテナ + loop で問題なく rw マウントできた |
| `systemd-hwdb` | Debian trixie では **`udev` パッケージ**。生成した `hwdb.bin` は形式が合わず（magic 比較で不一致）、**元の `hwdb.bin` に戻した**（`61-tb710fu-pen.hwdb` はソースとして置いてある） |
| `debugfs` だけでの注入 | 可能だが `symlink` の扱いが怪しく、`/etc` overlay や `depmod`/`hwdb` を回すのに不向き → **Docker 方式を採用** |

---

## 3. 作者 `install_payload.sh` の落とし穴と、こちらで補ったこと

作者スクリプトは `set -euo pipefail` のまま **`chown -R $ROOT/home/steamos/.ssh`** を実行する。
UFS インストール直後のルートには `/home/steamos` が無いので**ここで必ず落ち**、
それ以降（hwdb 再生成・`gamescope-session` パッチ・`sshd` 有効化）が**実行されない**。

`tools/steamos/finalize_image.sh` が冪等に補うもの:

| 補った内容 | 理由 |
|---|---|
| `/home/steamos`（uid 1000）+ `root`/`steamos` 両方の `authorized_keys` | スクリプトが落ちる原因の除去。ssh は root でも入れるように |
| `sshd.service` / `sshdgenkeys.service` を `multi-user.target.wants` に（**下層 `/etc`**） | `/etc` は overlay。systemd は overlay マウント前にユニットを読むので下層に書く（作者の lessons #6） |
| `home.mount` → `/dev/null`、`steamos-sm8550-expand-home.service` → `/dev/null` | 作者の `steamos_install_ufs.sh` がやっている UFS 用 mask。**これを忘れると全ログインセッションがデバイスタイムアウトで黒画面** |
| `systemd-hwdb update --usr --root=…` + magic 検証 | ペン用 hwdb。合わなければ元に戻す |
| `gamescope-session` に touch-mode パッチ | 作者の `steamos/patches/` |
| `/var/log/journal` 作成（`Storage=auto` → 永続化） | 黒画面ブート後の調査用 |
| `tb-bootlog.service` + `/usr/local/sbin/tb-bootlog` | 0/60/180/300 秒で `journalctl -b`・`dmesg`・`lsmod`・DRM connector・UDC 状態・`tb-native-display.log` 等を **`/var/log/tb-boot/<snap>/report.txt.gz` に保存**。ssh が来なくても、あとで Android からパーティションを dd して読める |

---

## 4. 適用結果（検証済み）

```
/usr/lib/modules/7.2.6-tb710fu/kernel/...       .ko 1653 個（modules.dep 1653 行）
  drm/msm/msm.ko, drm/panel/panel-nt36532-wqhd-dual-dsi-dsc.ko,
  video/backlight/sy7758.ko, regulator/aw37503-regulator.ko, clk/qcom/dispcc-sm8550.ko  … あり
/etc/systemd/system/multi-user.target.wants/    tb-* 8 個 + sshd + sshdgenkeys + tb-bootlog
/etc/systemd/system/home.mount                  -> /dev/null
/etc/systemd/system/steamos-sm8550-expand-home.service -> /dev/null
/usr/lib/steamos/gamescope-session              touch-mode パッチ済み
/var/lib/overlays/etc/upper/fstab               下層と同じ（UUID ルート、`/home` 行なし）
e2fsck -fn                                      エラーなし（234,366 inode / 2,603,926 block 使用）
```

イメージの控え: `work/steamos/backup/steamos-root.ext4.pre-payload(2)`（reflink、12 GB 表示）。
適用後のイメージの sha256: `816b12e878d5b71639130d7ce43aaf64293c8cb529e57eb08b8b4f60086b98c6`
（`work/steamos/SHA256SUMS-payload`。flash 前に照合する）。

---

## 5. 追加した道具（`tools/steamos/`、すべて追跡対象）

| ファイル | 用途 |
|---|---|
| `apply_payload.sh` | 作者 `install_payload.sh` のオフライン適用（Docker + loop） |
| `finalize_image.sh` | 上記 §3 の後始末 + 検証 + `e2fsck` |
| `fetch_vendor_firmware.sh` | **Android 起動中**に vendor ファームを tar 回収 + **pstore 回収** + `--steamos-dd` |
| `map_vendor_firmware.py` | 作者 DTB のパスへ配置（`qcom/sm8650/xiaoxin/gt/…`）、tplg の I2S→TDM 修正 |
| `inject_firmware.sh` | `work/steamos/firmware/` をイメージへ注入して検証 |
| `extra/…/tb-bootlog` + `tb-bootlog.service` | 起動ログ永続化 |

---

## 6. 実機が繋がったら（この順番を守る）

```bash
# A. まず「今 pstore に残っている前回の黒画面ブート」を回収（flash すると消える）
#    slot B が active のままなので、音量下＋電源で fastboot → Android へ
fastboot --set-active=a && fastboot reboot
adb wait-for-device
bash tools/steamos/fetch_vendor_firmware.sh          # pstore + vendor ファーム + listings

# B. 回収した pstore を見る（SteamOS カーネルの console/dmesg）
tar xf work/device/pstore-*/pstore.tar -C /tmp/ps
grep -E 'initramfs|switch_root|EXT4|steamos|Kernel panic|dwc3|msm|dispcc|panel' -m50 /tmp/ps/sys/fs/pstore/*

# C. ファームをルートへ入れる
python3 tools/steamos/map_vendor_firmware.py         # 欠けは MISSING で列挙される
bash tools/steamos/inject_firmware.sh

# D. 書き込み（USB ケーブルを挿したまま起動して NCM を待つ）
fastboot flash steamos work/steamos/steamos-root.ext4
fastboot flash boot_b  work/kshim-build/boot_b-steamos-clean.img
fastboot --set-active=b && fastboot reboot
# 15 秒ほどで dwc3 が device になり、PC 側 usb0 が 172.16.42.2 を取る
ssh -i work/steamos/keys/tb710fu_ed25519 -o StrictHostKeyChecking=no root@172.16.42.1 \
    'journalctl -b -o short-monotonic | tail -200; systemctl --failed; cat /run/tb-native-display.log'
# 入れなければ: 3 分待って電源長押し → Android → fetch_vendor_firmware.sh --steamos-dd
#   → dd した 12 GiB を docker+loop でマウントして /var/log/tb-boot/ を読む

# E. ssh が通ったら最初にやる（パーティション 128 GiB を fs が 12 GB しか使っていない）
ssh -i work/steamos/keys/tb710fu_ed25519 root@172.16.42.1 'resize2fs /dev/sda15 && df -h /'
```

---

## 7. 残っている不明点・次の判断

- **GPU zap が無いと gamescope は描けない**。まず「ファーム無しでどこまで行くか」を見るより、
  §6 の A→C でファームを揃えてから flash した方が 1 回で済む（ただし pstore の回収は先）。
- generic な `adsp.mbn` を `.mdt + .bNN` に分割して `qcom/sm8650/xiaoxin/gt/` に置く手はあるが、
  **ADSP/CDSP は TZ の認証があるので他機の署名では通らない可能性が高い**（zap は作者も「本機署名必須」と明記）。
  実験するなら GPU ではなく USB role/音声のため。優先度は低い（USB は ADSP 無しでも peripheral 固定で動く）。
- `hwdb.bin` は今回は元のまま。ペンの解像度 hwdb を効かせるには、SteamOS 側の systemd と同じ版の
  `systemd-hwdb` が要る（実機起動後に `systemd-hwdb update` を流すのが確実）。
- `fstab` は `UUID=2fbb…` のまま（作者の UFS 版は `LABEL=steamos-root`）。イメージのラベルは `root` なので
  **UUID 参照のままで正しい**。`/boot`（`LABEL=BOOT`）は本機に無いが `nofail`。
- 昨日の黒画面が「payload 欠落だけ」で説明できるかを、pstore の console/dmesg で裏取りする（§6 B）。
