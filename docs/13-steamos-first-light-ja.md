# 13. SteamOS 初の「カーネル→initramfs→シェル」到達（2026-11-02 朝）

昨夜の仮説（`12-why-not-booting-hypotheses-ja.md` の H1: 埋め込み initramfs の busybox が x86_64）を
**修正版で実機検証した**。結論から:

> **H1 は的中。initramfs を aarch64 busybox に差し替えたら、カーネル 7.2.6-tb710fu が起動し、
> init → diag → USB NCM → telnet シェルまで到達した。** 黒画面の正体は「kernel が init を exec できず
> 停止していた」で、画面・pstore・USB のどれにも痕跡が残らない条件が揃っていた。
> 残る問題は **display（DPU が SMMU フォールトを出し続け、パネルが kShimC のメニュー画像のまま）**。

---

## 1. 実機で確認できたこと（すべて telnet シェル越しの実測）

| # | 事実 | 取得元 |
|---|---|---|
| 1 | `Linux 7.2.6-tb710fu #7 SMP PREEMPT 2026-11-02 00:00:00 UTC aarch64` で起動 | `uname -a` |
| 2 | cmdline に `rdinit=/init tb710fu.diag panic=15` が入り、initramfs の `diag.sh` が実行された | `/proc/cmdline` |
| 3 | **UDC が存在し gadget がバインド済み**: `a600000.usb` state = `configured` | `/sys/class/udc/*/state` |
| 4 | NCM でホスト側に 172.16.42.10 が DHCP で付き、`telnet 172.16.42.1` の diag シェルが動く | PC 側 `ip -br addr` |
| 5 | `PARTNAME=steamos` の sda15（128 GiB）があり、**ext4 を rw でマウントできる** | `mount -t ext4 /dev/sda15 /mnt` |
| 6 | rootfs の `/sbin/init -> ../lib/systemd/systemd`、`systemd` 本体あり、`fstab` も整合 | `ls -l /mnt/sbin/init` 等 |
| 7 | dmesg は 1,376 行・128 KB 回収済み（`work/steamos/diag/dmesg.txt`） | `cat /tmp/dmesg.txt` |
| 8 | **`/proc/fb` に `simpledrmdrmfb`**、`Console: switching to colour frame buffer device 400x125` | dmesg 215-218 行 |
| 9 | 実効 DTB の `/chosen/framebuffer@d5100000` は **`status = "okay"`**（作者 DTB では disabled だが、**kShimC が有効化している**） | `/proc/device-tree/chosen/...` |
| 10 | model = `Lenovo Xiaoxin Pad Pro GT (TB710FU)`、`fixup` も問題なし | `/proc/device-tree/model` |

## 2. 残る問題: 画面が kShimC のメニュー画像のまま固まる

dmesg に **`arm-smmu 15000000.iommu` のコンテキストフォールトが 888 行**（60 秒以降、約 2 秒ごと）。
`SID=0x1c00`、`iova=0xd5xxxxxx`（＝フレームバッファ領域 `0xd5100000` 付近）。

解釈: **ABL が設定した DPU が走査を続けているが、カーネルが SMMU を初期化し直したことで
DPU の変換が失敗 → フレームバッファの更新がパネルに出ない**。だから「メニューが固まった」ように見える。
simpledrm/fbcon 自体は正常なので、**msm が display を引き継ぐ（作者の `tb-native-display`）まで画面は動かない**。

また deferred probe が残っている（`/sys/kernel/debug/devices_deferred`）:

| デバイス | 理由 | 影響 |
|---|---|---|
| `pmic-glink` | `qcom_pmic_glink: failed to initialize pdr`（ADSP の PD が必要） | USB role switch / 充電 PD。今回は `dr_mode=peripheral` 強制で回避 |
| `17d91000.cpufreq` | `qcom-cpufreq-hw: Failed to find icc paths` | cpufreq 無し（性能のみ） |
| `1c00000.pcie` | `-517`（PHY/regulator 待ち） | 未使用なので無害 |
| `aux_bridge.aux_bridge.0` | `failed to acquire drm_bridge` | aux bridge（msm 側） |

## 3. 失敗したこと・学んだこと

- **diag シェル（PID 1 でない）から `switch_root` はできない**（busybox が "PID must be 1" で拒否）。
  しかもその前に `mount --move /dev /mnt/dev` 等を実行してしまい、**その起動では telnet が死んだ**
  （`/dev` を移したため）。→ **非 PID1 からは mount --move をしない**。復旧は再起動のみ。
- **fastboot 無しで boot_b を書き換える手が使える**: diag シェルは root で、busybox に
  `wget` / `nc` / `sha256sum` / `dd` / `sync` / `reboot` がある。PC 側で HTTP サーバを立てて
  172.16.42.10:8000 から落とし、`dd of=/dev/sda?`（`PARTNAME=boot_b`）で書ける。
  今回は（mount を壊したため）使えなかったが、次回はこれで**物理キー不要のイテレーション**が可能。

## 4. 今日の成果物・状態

| 物 | 内容 |
|---|---|
| `work/steamos/kernel-out/Image-fixed4` | 正典カーネル（config=作者config、initramfs busybox=aarch64、再現ビルド） `6b7e12c5…` |
| `work/steamos/boot-fixed/boot_b-steamos-fixed-{normal,diag,visible-diag}.img` | 起動用 3 種（Image-fixed4 + DTB 3 種） |
| `work/steamos/boot-paint/boot_b-steamos-paint.img` | **今回の実機検証に使った計測版**（+`init/main.c` に画面ペイント、`panic=15`） `09627d67…` |
| `work/steamos/steamos-root.ext4` | payload + vendor ファーム入り rootfs `2ff5f64b…` |
| `work/steamos/diag/dmesg.txt`, `telnet-0*.log` | 実機から回収したログ |
| 実機の現在 | **Android（slot a）で正常起動**（`sys.boot_completed=1`、`su` = uid 0、/data 87G 初期化済み）。boot_b は paint 版のまま |

## 5. 次回の手順（実機が手元にあるとき）

1. **fastboot で `set_active=b`**（または diag 起動後に `/proc/cmdline` を確認）
2. `boot_b` に **`boot_b-steamos-fixed-normal.img`** を焼く（diag 無し）
   - fastboot が使えない場合は diag 起動 → `wget http://172.16.42.10:8000/boot_b-steamos-fixed-normal.img -O /tmp/b.img`
     → `sha256sum` 確認 → `dd if=/tmp/b.img of=/dev/sda<boot_b> bs=1M conv=fsync` → `reboot -f`
3. 正常起動では init が PID1 として `/dev` `/proc` `/sys` を移して `switch_root` するので、
   SteamOS の systemd が立ち上がる。期待される観測:
   - 画面: `tb-native-display` が msm/panel をロード → **DPU が再設定され画面が出る**
   - ネットワーク: `tb-usb-ncm` が gadget を張る（initramfs が既に張っていればスキップ）
   - ログ: `ssh -i work/steamos/keys/tb710fu_ed25519 root@172.16.42.1`
4. 画面が出ない場合の次の一手:
   - `journalctl -b | grep -iE 'msm|panel|dispcc|dpu|smmu'`、`/run/tb-native-display.log`
   - DPU の SMMU フォールトが続くなら、`tb-native-display` の modprobe 順序（aw37503→sy7758→dispcc→panel→msm）
     と `simpledrm` の解除（conflicting framebuffer の削除）を確認
   - aux_bridge / pcie の deferred は無害なので後回し
5. 画面が出たら `resize2fs /dev/sda15` で 128 GiB を使い切る

## 6. 仮説 12 の更新

- H1（busybox arch）: **実証で確定**（修正版で init まで到達）
- H9（早期死/ファームタイマー）: **棄却**（カーネルは 140 秒以上生存し、timer・USB・NCM・shell が動いた）
- H18/H19（display/GPU）: **主因は DPU と SMMU**。GPU/ファーム以前に、display の引き継ぎが問題
- H20/H26（USB/ファーム）: USB は `dr_mode=peripheral` で動作。ADSP は pmic-glink が deferred なので
  ファームを入れても PD が上がるまでは role switch 不可（今回は不要）
