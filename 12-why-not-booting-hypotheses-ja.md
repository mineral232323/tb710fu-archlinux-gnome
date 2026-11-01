# 12. 「なぜ起動しないのか」仮説集と検証計画（2026-11-02 未明）

> **2026-11-02 朝の追記**: この文書の H1（埋め込み initramfs の busybox が x86_64）を修正版で実機検証し、
> kernel→initramfs→diag→USB NCM→telnet まで到達した。結果は `13-steamos-first-light-ja.md`。
> 残る問題は display（DPU の SMMU フォールトでパネルが kShimC のメニュー画像のまま）。

**制約**: この文書を書いた時点では**検証を一切実行していない**（ユーザー指示: 検証は明日）。
今夜やったのは「調査 → 解析 → 仮説 → 検証方法の設計」まで。実機は触っていない。

対象: `TB710FU`（SM8650 / SteamOS on UFS slot B）で、**kShimC メニュー → 選択 → 黒画面（バックライト点灯）
→ USB デバイス一切出ず**という症状。

---

## 0. 3 行で言うと

1. **最有力原因を特定した**: 起動に使っている `Image` の**埋め込み initramfs の `busybox` が x86_64**。
   arm64 カーネルは `/init`（`#!/bin/busybox sh`）を exec できず **"No working init found" で停止**する。
   これは作者 `kernel/build.sh` の `cp /bin/busybox`（ビルドコンテナの arch 依存）という**ホスト依存バグ**で、
   作者は Apple Silicon（arm64 コンテナ）なので踏まず、私たちは x86_64 なので踏んだ。
2. **黒画面は情報ゼロではない**: 作者 DTB の `/chosen/simple-framebuffer` が `status="disabled"`、
   `PANIC_TIMEOUT=0`、`PSTORE_RAM=m`（=モジュール）なので、**パニックしても画面にも pstore にも残らない**。
   `simple-framebuffer` を `okay` にした DTB を作れば **fbcon でパニック本文が画面に出る**（simpledrm は内蔵 =y）。
3. **修正 Image + 3 種の boot イメージを検証済みで用意した**（`work/steamos/boot-fixed/`）。
   明日は「画面付き diag」を焼いて、画面 or telnet で事実を取るのが最短。

---

## 1. 確定した事実（今夜の調査で検証済み）

| # | 事実 | どう確認したか |
|---|---|---|
| E1 | デバイスの現状: slot **b**、`boot_b` = **`boot_b-diag-ncm.img`（壊れた Image 入り）**、`steamos` パーティション = **payload 適用済み rootfs** | 今夜こちらで flash した順序 + `fastboot getvar current-slot` |
| E2 | 使用中の `Image`（`work/lichwang/out/Image`, 49,154,560 B）の埋め込み initramfs は **gzip→cpio** で、`/bin/busybox` が **ELF machine 62 = x86_64** | Image 内 `__initramfs_start/__initramfs_size`（`0xffff80008266d9c4` / `+0x104796`）から gzip を厳密長で展開し cpio を解析 |
| E3 | initramfs の中身は `bin/busybox`, `init`, `diag.sh`, `nbdroot.sh` + 6 dir のみ（13 エントリ）。`init` の先頭は `#!/bin/busybox sh` | 同上（cpio 全エントリ列挙） |
| E4 | 原因は作者ビルドスクリプトの**ホスト arch 依存**: `kernel/build.sh` が `cp /bin/busybox ../initramfs/busybox`、`docker/kernel-build/Dockerfile` は `FROM debian:trixie` + `busybox-static` → ビルドホストの arch の busybox が入る | 両ファイル読解。作者の作業は macOS（Apple Silicon）なので arm64 で当たり、x86_64 では外れる |
| E5 | **過去に焼いた kShimC 系 boot イメージは全部 x86_64 busybox**（`boot_b-steamos-clean.img`, `boot_b-steamos.img`, `boot_b-mainline-kshim.img`, `boot_b-mainline-kshim-initrd.img`, `boot_b-steamos-fixed` 以外の全 kShimC 版） | `verify_boot_image.py` 相当の走査で全 `.img` を総当たり（cpio を再帰抽出して busybox の e_machine を判定） |
| E6 | 一方、Debian 系 initramfs を持つイメージ（`work/mainline/boot_b-mainline-initrd.img`, `boot_b-nobb.img`, `boot_b-vendorDTB.img`, `init_boot_b-test.img`）は aarch64 | 同上。→ 過去に「画面にログが出た」実験はこちら側 |
| E7 | boot ヘッダは **v4 / `ramdisk_size = 0`**。つまり **init の供給源は Image 内蔵 initramfs だけ**（kShimC の initrd blob はこのビルドでは未対応） | ヘッダ実測 + BUILD-NOTES |
| E8 | 作者 DTB の `/chosen/framebuffer@d5100000`（`simple-framebuffer`, 3200×2000, stride 0x3200, a8r8g8b8）は **`status = "disabled"`** | DTB を dtc で逆コンパイルして確認 |
| E9 | その一方 `CONFIG_DRM_SIMPLEDRM=y` / `SYSFB_SIMPLEFB=y` / `FB=y` / `FRAMEBUFFER_CONSOLE=y` / `DRM_FBDEV_EMULATION=y` は有効。`drivers/of/platform.c:581` が `/chosen` の `simple-framebuffer` を拾い、`drivers/gpu/drm/sysfb/simpledrm.c` が `of_match "simple-framebuffer"` で束ねる | カーネルツリー（`tb-kwork` ボリュームの 7.2.6 ツリー）を grep |
| E10 | `CONFIG_PANIC_TIMEOUT=0` → init 失敗パニックは**再起動せず停止**。`CONFIG_PSTORE_RAM=m`（モジュール）→ **userspace が ramoops をロードする前のパニックは pstore に残らない**。`PSTORE_DEFAULT_KMSG_BYTES=10240` | 旧 Image に埋め込まれた IKCONFIG から config 抽出（329,915 B） |
| E11 | モジュールは Image と整合: `vermagic = 7.2.6-tb710fu SMP preempt mod_unload aarch64`、`CONFIG_MODVERSIONS` なし（CRC 照合なし）、`MODULE_SIG` なし、rootfs に **1653 個の .ko** + `modules.dep` | modules tar の `msm.ko` から vermagic 抽出、config/イメージのラー表と照合 |
| E12 | USB 側: `USB_DWC3=y` `USB_DWC3_QCOM=y` `PHY_QCOM_QMP_USB=y` `PHY_QCOM_EUSB2_REPEATER=y` `QCOM_PMIC_GLINK=y` だが `TYPEC_QCOM_PMIC=m` `UCSI_PMIC_GLINK=m` → **role switch は ADSP とモジュールが要る**。作者 DTS は `usb-role-switch` のみ（`dr_mode` 無し）で role 未決定のまま待つ形 | config 抽出 + DTS 逆コンパイル |
| E13 | 作者 DTB が要求するファームは `qcom/sm8650/xiaoxin/gt/{adsp.mdt,cdsp.mdt,gen70900_zap.mbn,vpu33_4v.mbn,*.jsn}`、`novatek/novatek_nt36532_fw.bin`、`qcom/sm8650/Lenovo-TB710FU-tplg.bin`、`aw882xx_acf.bin`、`awinic/aw88461_tb710fu.bin`。**手元に無い**（SteamOS イメージには generic な `qcom/sm8650/adsp.mbn` 等だけ） | DTB の `firmware-name` 全列挙 + rootfs の `/usr/lib/firmware` 実査 |
| E14 | 修正 Image `work/steamos/kernel-out/Image-fixed2`（49,089,024 B）は **旧 Image と同一 config**（IKCONFIG 329,915 B、`DRM_MSM=m` `DRM_MSM_KMS_FBDEV=y` 等）で、**initramfs busybox = aarch64** | IKCONFIG 抽出比較 + cpio 解析 |
| E15 | ただし**途中で 1 回 config を壊した**: クロスコンパイラの無い `kernel-build` イメージで `make olddefconfig` を実行 → `DRM_MSM` 等が消えた 30 MB の Image ができた。**これは焼いてはいけない**（`Image-initramfs-fixed`） | IKCONFIG の差（329,915 → 245,957 B）で検出し、旧 Image から config を復元して再ビルド |
| E16 | rootfs 側は適用済み・検証済み（`11-steamos-payload-ja.md` §4）: モジュール 1653、`tb-*` 8 ユニット、`home.mount`/`expand-home` mask、`gamescope-session` パッチ、sshd + 鍵、永続ジャーナル、`tb-bootlog`、`e2fsck` クリーン | docker loop mount で実査 |

---

## 2. 観測チャネルが死んでいる理由（症状の解釈）

| チャネル | 状態 | 帰結 |
|---|---|---|
| 画面 | `/chosen/simple-framebuffer` **disabled**、msm は module かつ blacklist（userspace が順序ロード） | **カーネルが何を言っても見えない**。バックライトだけ点くのは ABL の残り |
| pstore | `PSTORE_RAM=m`（モジュール） + `PANIC_TIMEOUT=0`（停止） | init 失敗やパニックは**残らない**。Android 起動で上書きもされる |
| USB | gadget は**userspace（initramfs の diag.sh か SteamOS の tb-usb-ncm）が configfs で組む**もの | **USB が無い = USB スタックが壊れた証拠にはならない**。init が走っていないだけかもしれない |
| UART | 未接続（ピン特定も未了） | 使えない |
| kShimC | メニュー描画までは動く（過去実績）。カーネル以降の失敗は握り潰し | 情報なし |

→ **「黒画面 + USB 無し」は H1（init が exec できない）と完全に整合し、かつ他の多くの仮説とも整合する**。
だから明日は「見える化」を最優先にする（§5）。

---

## 3. 仮説一覧（根拠・反証・検証方法つき）

確率は主観だが「今夜の証拠の重み」を反映。★ = 明日の第一手で判別できる。

### A. initramfs / init 層

| # | 仮説 | 根拠 | 反証・不確実性 | 検証方法 | 判定 |
|---|---|---|---|---|---|
| **H1** ★ | **埋め込み initramfs の busybox が x86_64 で `/init` を exec できず、"No working init found" で停止** | E2/E3/E4/E5。決定論的（arch 不一致で必ず失敗） | ほぼ無し。ただし「他にも死因がある」可能性は残る | 修正 Image で焼き直す（§5 S1）。さらに **visible-diag** なら画面に panic 本文が出る | 画面/ログに `No working init found` が出れば確定。修正後 USB or 画面に init の `===== TB710FU Linux (kShimC) =====` が出れば H1 は解決 |
| H2 | busybox は arch が正しくても applet 欠け（`sh` 無し等）で `/init` が失敗 | init の shebang は `sh` | Debian busybox は `sh` 有り（E: applet 確認済み）。旧 image は x86 なので判別不能 | 修正 Image の cpio を再確認（`sh` applet 一覧） | init が途中まで走れば棄却 |
| H3 | initramfs の展開失敗（圧縮方式/サイズ上限） | — | 今夜 gzip 展開に成功し cpio も正常。`RD_GZIP=y` | 修正 Image で同様に検証済み（`verify_boot_image.py`） | ほぼ棄却 |
| H4 | `rdinit=/init` が DTB の bootargs から届いていない | bootargs は DTB の `/chosen` 由来 | ヘッダ cmdline に `rdinit=/init` が入っているのを実測（E7）。`CONFIG_CMDLINE=""`・`CMDLINE_FORCE` 無し | ヘッダ cmdline 実測（済） | 棄却 |

### B. kShimC → Image 受け渡し層

| # | 仮説 | 根拠 | 反証・不確実性 | 検証方法 | 判定 |
|---|---|---|---|---|---|
| H5 | kShimC の payload（gzip）展開/転送に失敗し、Image に到達していない | kShimC はメニュー後に Image を展開して飛ぶ | 今夜 payload を gzip 展開し、**中に Image と DTB がバイト一致で入っている**のを確認（E14, `verify_boot_image.py` で dtb embedded=yes） | 画面上で kShimC の挙動を見る／修正 Image で挙動が変わるか | 挙動が変わらなければ疑う |
| H6 | kShimC が DTB を渡せていない（kShimC が継承 initrd を消す仕様の副作用など） | BUILD-NOTES に「kShimC は initrd プロパティを消す」 | DTB バイト一致は確認済み。ただし*kShimC が実際に渡したか*は未確認 | visible-diag の画面（DTB の bootargs が効いていれば fbcon が出る） | fbcon が出れば「DTB は渡っている」 |
| H7 | ABL/kShimC のサイズ制限（kernel 18 MB は 96 MiB 内） | — | boot_b パーティション 96 MiB、イメージ 18 MB | `fastboot flash` が OKAY すること（済） | ほぼ棄却 |
| H8 | スロット/パーティション取り違え | — | slot b / boot_b / steamos を実測で確認（E1） | `getvar current-slot`, `sgdisk` 実査（済） | 棄却 |

### C. カーネル早期（init 以前）

| # | 仮説 | 根拠 | 反証・不確実性 | 検証方法 | 判定 |
|---|---|---|---|---|---|
| **H9** ★ | **init より前に死ぬ（ファーム/ハイパーバイザの起動タイマー等）** | 過去セッションで「ABL 直ブート + Meteoric カーネルは約 11 秒で fastboot に戻る」を観測。**ただし kShimC 経由では再起動せず停止**（今回の観測と一致: 3 分待っても黒のまま） | kShimC 経由のデータは無い。もし早期死なら H1 を直しても何も変わらない | visible-diag で画面を見る（simpledrm は late_initcall、fbcon まで行けば「早期死ではない」）。加えて diag の telnet | 画面に何も出ず、telnet も来なければ H9 が浮上 |
| H10 | レギュレータ/クロック/電源ドメイン不足で early boot ハング | 過去に Meteoric で議論 | 作者の DTS は実機で動いた実績（作者の主張） | 同上 | 同上 |
| H11 | `simple-framebuffer` の領域が reserved-memory と衝突して映射で停止 | FB 0xd5100000 / 0x186a000、reserved 0x1900000 | 通常は問題にならない | visible 変種で確認（まさにこの検証） | 画面が出れば棄却 |
| H12 | `console=tty0` の console 登録で固まる（ドライバ無し） | — | 通常は登録できないだけで停止しない | 同上 | 画面が出れば棄却 |
| H13 | KASLR/イメージ再配置（`RANDOMIZE_BASE=y`）で kShimC の想定とズレる | config に `RANDOMIZE_BASE=y` | cmdline に `nokaslr` は無い（過去の mainline 版は付けていた） | visible-diag で挙動を見る。必要なら `nokaslr` を bootargs に追加して再パック | 画面/ログに relocation 関連が出れば疑う |

### D. rootfs / switch_root 層

| # | 仮説 | 根拠 | 反証・不確実性 | 検証方法 | 判定 |
|---|---|---|---|---|---|
| H14 | `PARTNAME=steamos` が見つからず NBD 待ち→diag に落ちる | init は `/sys/class/block/sd*/uevent` の PARTNAME を 15 秒探す | `EFI_PARTITION=y`（config 実測）、GPT のパーティション名は検証済み（10 番 doc） | diag の telnet で `cat /proc/partitions` / `ls /dev`（§5 S2） | diag に入れれば判別可能 |
| H15 | ext4 マウント失敗（UFS ドライバ・feature 不一致） | `EXT4_FS=y` `SCSI_UFSHCD_PLATFORM=y`。fs は 64bit/metadata_csum | 作者は同じイメージ構成で動かしている（NBD 経由） | diag: `mount -t ext4 /dev/sda15 /newroot` を手で叩く | mount できれば棄却 |
| H16 | `switch_root` 先の `/sbin/init` が無い/壊れている | rootfs 実査で `/sbin/init → /usr/lib/systemd/systemd`（22 B リンク）、`systemd` 本体 128 KB 存在 | — | 既に実査済み | 棄却 |
| H17 | rootfs の `/etc` overlay 事情で systemd が起動直後に失敗 | 作者 lessons #6。/etc 下層に mask/wants を書いた | 今回は mask 済み・wants 済み | ssh が通れば `systemctl --failed` で一発 | ssh が来ないと判別不能 |

### E. userspace 以降（黒画面の残り）

| # | 仮説 | 根拠 | 反証・不確実性 | 検証方法 | 判定 |
|---|---|---|---|---|---|
| H18 | display bring-up が失敗（`tb-native-display` の modprobe 順序/闩鎖競合） | 作者も「初回は DRM off/on しないと黒」と記録 | スクリプトは rootfs に入れた（`tb-panel-cycle-py` 含む） | ssh で `/run/tb-native-display.log` と `modprobe` 成否 | ログで判別 |
| H19 | GPU がファーム（zap）不足で `-ENODEV` → gamescope/sddm が描けない | zap は本機署名必須と作者明記。**※ファームはもう rootfs に入れた（§10）ので、残る争点は「署名が通るか」だけ** | display (KMS) 自体は GPU 無しでも出る可能性 | ssh: `dmesg | grep -i zap/msm`, `/dev/dri` 枚数 | 判別可 |
| H20 | USB NCM が上がらない: UDC 不在（dwc3 probe 失敗/遅延） | `usb-role-switch` のみで role 未決定 → dr_mode=peripheral に強制した（修正版） | 修正版は未検証。PHY は内蔵 =y なので probe は通りやすい | diag: `ls /sys/class/udc`、`cat /sys/kernel/debug/devices_deferred` | 判別可 |
| H21 | gadget は張れたが host 側 IP 設定が無く繋がらない | 我々の PC は usb0 を持たない（DHCP 待ち） | 明日は `ip addr replace 172.16.42.2/24 dev usb0` を明示（`usb-tools.sh ncm-up`） | ping/telnet/ssh | 判別可 |
| H22 | SteamOS 側 `tb-usb-ncm` が udev/systemd の順序で失敗 | サービスは `After=systemd-modules-load` | rootfs には入っている（実査済み） | ssh or 画面 | — |
| H23 | NetworkManager が usb0 を握って udhcpd と衝突 | `90-tb710fu-usb0.conf` で unmanaged 側にしている（要確認） | ファイルは導入済み。中身は未読 | ssh: `nmcli device`, `ip a` | 判別可 |
| H24 | firewalld が usb0 の DHCP/ssh を落とす | 作者は trusted zone に追加 | rootfs に `firewalld/zones/trusted.xml` 導入済み | ssh/`firewall-cmd --zone=trusted --list-all` | 判別可 |
| H25 | sshd は動くが鍵/権限でログイン不能 | root の `authorized_keys` と `PermitRootLogin prohibit-password`（既定） | 実査済み。`/home/steamos` も作成済み | `ssh -vvv` | 判別可 |
| H26 | ファーム欠落で ADSP/pmic-glink 連鎖が userspace を待たせる（audio/battery/USB PD） | 作者は本機 vendor ファーム前提 | **E13 の欠落は §10 で解消（rootfs に注入済み）**。残るのは認証/ロード失敗の可能性 | ssh: `journalctl -b | grep -i adsp\|glink\|remoteproc` | 判別可 |

### F. 「もう検証済み／過去に排除済み」の仮説（再テスト不要）

- `mem=1600M`（RAM マップ）→ 過去に変化なし（統合ドキュメント §16-3）
- UFS ドライバ全無効化 → 変化なし（同）
- `dr_mode="peripheral"` を DTS に入れる → Meteoric 版では変化なし（同）。※今回は kShimC 経路で再検証する価値あり
- Gunyah watchdog 有効化 → 変化なし（同）
- コンソール全廃（loglevel=3）→ 変化なし（同）
- `CONFIG_PANIC_TIMEOUT` を疑う説 → 元から 0 で、再起動しないのはむしろ想定どおり（§15-1 の訂正済み）
- 「kShimC の Blob で initrd を渡す」→ この kShimC ビルドは非対応（BUILD-NOTES）
- logfs に ABL のログが残る → 空だった（§15-2）
- pstore を読む → Android 起動で上書きされる／`PSTORE_RAM=m` で初期化もされない（E10）

---

## 4. 仮説の依存関係（どこで切るか）

```
[ABL] → [kShimC メニュー] → [Image 展開] → [カーネル起動]
   ├─(H5,H6,H7,H8) ここで死ぬ?     → 画面も USB も出ない（H9 と区別不能）
   └→ [initramfs 展開] → [/init 実行]
          ├─(H1,H2,H3) ここで死ぬ?  ← ★最有力（x86_64 busybox）
          └→ [rootfs mount] → [switch_root]
                 ├─(H14,H15) ここで死ぬ → diag.sh に落ちる（NCM telnet が上がるはず）
                 └→ [systemd] → [tb-native-display / sddm / tb-usb-ncm]
                        ├─(H18,H19) 画面が出ないが ssh は来る
                        └─(H20..H26) ssh が来ない
```

**切り分けの鍵**: 「init が走ったか」を**画面 or telnet で直接見る**。両方死んだ場合に初めて「init 以前」を疑う。

---

## 5. 明日の検証計画（実行は明日。今夜は回していない）

### S0. 事前確認（オフライン、1 分）

```bash
cd /home/ryouta/tb710fu
python3 tools/steamos/verify_boot_image.py work/steamos/boot-fixed/*.img
# 3 本とも busybox=aarch64 / RESULT: OK、sha256 が §6 の表と一致することを確認
sha256sum work/steamos/steamos-root.ext4
# 2ff5f64bbbb7d46c9e495acd1fd86f352a904f736d545ee7075f4440335b1cfa（ファーム注入後）
fastboot devices        # 実機が fastboot に見えること
```

**焼いてはいけないもの**: `work/steamos/kernel-out/Image-initramfs-fixed`（30 MB、config 破損版）と、
それ以前の `work/lichwang/out/Image`（49 MB だが x86_64 busybox）。

### S1. 第一手: `visible-diag` を焼く（画面 + telnet の二重化）

```bash
# rootfs も更新されている（ファーム注入済み）ので両方焼く
fastboot flash steamos work/steamos/steamos-root.ext4          # 12.1 GB / 約4分
fastboot flash boot_b work/steamos/boot-fixed/boot_b-steamos-fixed-visible-diag.img
fastboot --set-active=b && fastboot reboot
# 画面を 5 / 15 / 30 / 60 秒で写真に撮る（スマホで可）
# 同時に PC 側:
tools/steamos/usb-tools.sh ncm        # usb0 が出るか（15〜30 秒で出るはず）
tools/steamos/usb-tools.sh ncm-up     # 172.16.42.2/24 を振る
bash -c 'exec 3<>/dev/tcp/172.16.42.1/23; timeout 20 cat <&3'   # telnetd のバナー
```

| 観測 | 結論 | 次の手 |
|---|---|---|
| 画面にカーネルログ/panic 本文が出た | **simpledrm/fbcon 成功。H1 は画面で確定できる**。`No working init found` なら H1 確定、`===== TB710FU Linux (kShimC) =====` なら init 到達 | 本文に従う。修正版なら次は S3 |
| 画面は黒いが telnet が繋がる | init は走っている（画面経路の問題）。diag の出力（UDC 有無、devices_deferred、dmesg grep）を回収 | H20 系を潰す → S3 |
| 画面も telnet もダメ | **init 以前で死んでいる**（H9 浮上） | S2 へ |

### S2. 「init 以前」だった場合の切り分け（この順）

1. **`visible-diag` で fbcon が出ない原因を確認**: そもそも simpledrm が probe したかは画面では分からないので、
   **`PSTORE_RAM=y` に変えた Image** を作り（`CONFIG_PSTORE_RAM=y`, `CONFIG_PSTORE_CONSOLE=y`）、
   さらに `panic=5` を bootargs に足す → パニックで再起動 → Android 起動後に `/sys/fs/pstore/console-ramoops-0` を読む。
   ※ Android 起動は userdata 初期化（工場出荷状態）を伴う。実行はユーザーと相談。
2. **`nokaslr` を足した DTB** で再試行（H13）。
3. **最小構成カーネル**（過去の `topaz-min` の手法）で early boot を削る。11 秒リセットが再現するかを見る。
4. **UART**（最終手段。分解/テストポイント）。

### S3. init まで到達した場合: SteamOS 本体

```bash
# diag から抜けて通常起動（もう一度 fastboot に入れて焼き直す）
fastboot flash boot_b work/steamos/boot-fixed/boot_b-steamos-fixed-normal.img
fastboot reboot
# 15〜30 秒後
tools/steamos/usb-tools.sh ncm-up
ssh -i work/steamos/keys/tb710fu_ed25519 -o StrictHostKeyChecking=no root@172.16.42.1 \
  'journalctl -b -o short-monotonic | tail -300; systemctl --failed; \
   cat /run/tb-native-display.log; ls /sys/class/udc; ls -l /dev/dri; \
   lsmod | head; ip -br a; df -h /'
```

判定表:

| 観測 | 意味 | 次の手 |
|---|---|---|
| ssh が通る | userspace まで到達。**H1 の解決を実証** | 表示系: `/run/tb-native-display.log`、`dmesg | grep -i msm/panel`、`/dev/dri` 枚数を確認 → H18/H19 |
| ssh は通るが画面は黒 | display bring-up か GPU/zap | ファーム注入（S4）→ 再起動 |
| ssh が通らないが画面にログ | fbcon は動くので画面から読む | ログの最終行で切り分け |
| どちらも無い | rootfs mount/switch_root で失敗（H14/H15）。diag の telnet から手で mount を試す | §5 S2-1 へ |

### S4. ファーム注入 — **もう終わっている**（§10）

`work/steamos/steamos-root.ext4` には 2026-11-02 01:4x 時点で vendor ファーム一式が入っている
（`/usr/lib/firmware` 91 ファイル / 42 MB、`e2fsck` クリーン）。**Android を起動して吸い出す工程は不要**。
再注入したいときだけ:

```bash
bash tools/steamos/inject_firmware.sh    # work/steamos/firmware/ → rootfs イメージ
```

### S5. 起動後の後始末

```bash
# 128 GiB パーティションに対して fs が 12 GB しか無い
ssh ... root@172.16.42.1 'resize2fs /dev/sda15 && df -h /'
```

---

## 6. 今夜用意した成果物（sha256 付き・検証済み）

| ファイル | 用途 | sha256 |
|---|---|---|
| `work/steamos/kernel-out/Image-fixed4` | **正典の修正カーネル**（config は旧 Image とバイト一致、initramfs busybox=aarch64、`KBUILD_BUILD_TIMESTAMP` 固定で**再ビルド再現**） | `6b7e12c5a7e857d8ca1b78173b3e169dfc4c488f3b0d8aeb0b2934ec5f1c667d` |
| `work/steamos/boot-fixed/boot_b-steamos-fixed-normal.img` | 通常起動（dr_mode=peripheral、diag 予備付き） | `3fbdc69082f1f20eb5993a43b4351df527b1ca2f690de161aaebeca77b6848b7` |
| `work/steamos/boot-fixed/boot_b-steamos-fixed-diag.img` | `tb710fu.diag` 強制（NCM + telnetd） | `8d493182db6549cabc8a562bdc247959e4b25d3b6cc64b3e0e3abc28553bdc3f` |
| `work/steamos/boot-fixed/boot_b-steamos-fixed-visible-diag.img` | diag + `simple-framebuffer` 有効（画面にログ） | `6f7ad0a0a8e20d344349a1628b173d509cc22ab60b0ba290954d034d7e7d1cfa` |
| `work/steamos/dtb/{usb-peripheral,diag,visible-diag}.{dts,dtb}` | DTB 3 種（差分は §7） | `06ab5695…`, `9ec14d85…`, `49bd408d…`（`work/steamos/dtb/`） |
| `work/steamos/steamos-root.ext4` | **ファーム注入済み rootfs**（payload + 91 ファームファイル） | `2ff5f64bbbb7d46c9e495acd1fd86f352a904f736d545ee7075f4440335b1cfa` |
| `work/steamos/firmware/` | 作者 DTB が要求するファーム一式（91 files / 42 MB、tplg は TDM 化済み） | — |
| `work/steamos/kernel-out/config-good.txt` | 旧 Image から抽出した正しい config（再ビルドの正典） | — |
| `tools/steamos/verify_boot_image.py` | boot イメージ検証（busybox arch / DTB 埋込 / cmdline） | — |
| `tools/steamos/pack_boot_fixed.sh` | 上記 3 本を再生成 + 検証 | — |
| `tools/steamos/read_bootlog.sh` / `fetch_vendor_firmware.sh` | ログ回収 / ファーム回収 | — |

---

## 7. DTB 3 種の差分（作者 DTB からの変更点だけ）

```diff
# 1) 共通: USB を peripheral 固定（ADSP/UCSI 無しでも UDC を出すため）
-			usb-role-switch;
+			dr_mode = "peripheral";

# 2) diag / visible-diag のみ: diag を強制
-	bootargs = "... rdinit=/init tb710fu.nbd nbd.max_part=8";
+	bootargs = "... rdinit=/init tb710fu.nbd nbd.max_part=8 tb710fu.diag";

# 3) visible-diag のみ: simpledrm を有効化（fbcon で画面にログ）
-			status = "disabled";   （/chosen/framebuffer@d5100000, simple-framebuffer）
+			status = "okay";
```

注意: `dr_mode="peripheral"` は **ADSP ファームが入った後も USB-C を device 固定**にする。
ホスト（キーボード/ハブ）用途が要るときは、ファーム注入後にこの変更を戻すこと（`usb-role-switch` + UCSI）。

---

## 8. リスク・注意

1. **Android を起動すると `/data` は初期化される**（userdata を 86.7 GiB に縮小済みのため）。S2-1 と S4 はその前提。
2. **pstore は Android 起動で上書きされる**。前回黒画面ブートのログはもう残っていない可能性が高い（端末は今オフ）。
3. 物理キー（電源長押し 15 秒 → 音量下＋電源）が必要な場面がある。**1 回の flash サイクルを無駄にしない**よう、
   `visible-diag` から入る（画面と telnet の両方が同時に試せる）。
4. PC 側は `tools/steamos/usb-tools.sh`（docker + host network）で `usb0` に IP を振る。ホストに sudo は無い。
5. **`Image-initramfs-fixed`（30 MB）は絶対に焼かない**（config 破損で `DRM_MSM` 等が無い）。
6. 今夜の作業で `tb-kwork` のカーネルツリーの `.config` は**正しい config に復元済み**、`/build/initramfs/busybox` は
   aarch64 に差し替え済み。次にビルドする場合は `kernel-build-x`（クロスコンパイラ入り）を使い、
   `ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-` を必ず付ける（`kernel-build` は x86 用で不可）。

---

## 9. 参照

- 端末の状態・payload 適用の記録: `11-steamos-payload-ja.md`, `10-steamos-handoff-ja.md`
- 過去の 11 秒リセット仮説の一次記録: `TB710FU-統合ドキュメント.md` §15-1, §16-2, §16-3
- 作者のカーネル/ビルド手順: `work/lichwang/docs/linux-kernel.md`, `work/lichwang/kernel/build.sh`,
  `work/lichwang/docker/kernel-build/Dockerfile`
- kShimC の制約: `work/kshim-build/BUILD-NOTES.md`

---

## 10. 追加調査（2026-11-02 01:00 頃）— 作者リポジトリのローカルクローンとファーム

このリポジトリの隣に **`tb710fu-hyperos-steamos/`（40 GB）** がある（`lich-wang/tb710fu-hyperos-steamos` の
クローン、HEAD `499d7f9`）。**ビルド成果物と入力が丸ごと入っていた**ので、これを調査した（`.gitignore` に追加済み）。

### 10-1. 中身

| パス | 内容 |
|---|---|
| `work/firmware/` | **本機 vendor ファーム**（`qcom/sm8650/xiaoxin/gt/adsp.mdt` + 分割セグメント、`cdsp.mdt` + …、`*_dtb.mdt`、`*.jsn` ×5、`gen70900_zap.mbn`、`novatek/novatek_nt36532_fw.bin`） |
| `work/port/x_vendor_a/` | **本機 vendor パーティションの抽出**（`firmware_mnt/image`, `firmware/`, `etc/audio/sku_pineapple*` など） |
| `work/hyperos4_yupei/`（19 GB）、`work/yupei-ota_*.zip`（9.3 GB） | HyperOS 4 ポートの入力 |
| `work/tb710fu-linux/` | Meteoric リポジトリのクローン（`board/`, `firmware/`, `kernel/sources/.../aw882xx_acf.bin`） |
| `work/tb710fu-linux/firmware/tb710fu-firmware-20261005.tar.gz` | **Meteoric のファーム束**（37 MB）: `vpu33_4v.mbn`, `Lenovo-TB710FU-tplg.bin`, `aw882xx_acf.bin`, `awinic/aw88461_tb710fu.bin`, `qca/*`（BT）, `ath12k/WCN7850/hw2.0/board-2.bin(.community)` |
| `work/boot_b-steamos-clean.img` | ここにも kShimC boot イメージがあった（**やはり x86_64 busybox**, sha `70962caf…`） |
| `tools/patch_tplg.py` | tplg の `I2S_SINK(0x0700100A) → TDM_SINK(0x0700100E)` パッチャ（作者のもの） |
| `docs/*.ja.md`, `AGENT.ja.md`, `README.ja.md` | 作者ドキュメントの日本語版（未追跡。参照は英語版でも可） |

### 10-2. ファームは「手元で完全に揃う」ことが判明

- 作者 DTB が要求する `.mdt + 分割セグメント` は `work/firmware` に**そのまま**入っている。
  欠けて見える `adsp.b25`, `adsp.b55`, `cdsp.b14` は **`p_filesz = 0` のゼロ長セグメント**で、
  カーネルの `drivers/soc/qcom/mdt_loader.c` が `if (phdr->p_filesz)` で**読み飛ばす**（該当行を確認済み）→ 欠落ではない。
- 足りない `vpu33_4v.mbn`, `Lenovo-TB710FU-tplg.bin`, `aw882xx_acf.bin`, `awinic/aw88461_tb710fu.bin` は
  Meteoric のファーム束から取れる。**tplg は作者の `patch_tplg.py` と同じ I2S→TDM 置換を適用**
  （`I2S=1 → TDM=1` を確認）。
- これを `work/steamos/firmware/`（**91 files / 42 MB**）に staging し、**rootfs イメージへ注入済み**
  （`e2fsck` クリーン、新 sha256 `2ff5f64bbbb7d46c9e495acd1fd86f352a904f736d545ee7075f4440335b1cfa`、
  イメージ内 tplg も `I2S=0 / TDM=1` を確認）。

→ **「Android を起動してファームを吸い出す」工程は不要になった**（Android 起動が要るのは pstore 回収など別目的のみ）。
→ H19（GPU zap 欠落）と H26（ADSP 由来）は「ファームがある」前提に変わり、残る争点は**署名/認証が通るか**だけ。

### 10-3. この調査で補強されたこと / 変わったこと

- **クローンの `work/boot_b-steamos-clean.img` も x86_64 busybox**。素性（作者のリリース物か、x86 ホストでの
  ローカルビルドか）は不明だが、**「x86_64 ホストでこのレシピを回すと必ずこの壊れ方をする」**という H1 を補強する。
- ファームが揃ったので、明日の検証は **「rootfs にファーム入り + 修正 Image の boot」** の 1 回で
  「init が走るか」「display が出るか」「gamescope まで行くか」を同時に見られる。
- 一方で**ベースラインが 1 本しか無くなる**（ファーム無しの切り分けは後退）。もし起動がファーム起因で
  乱れるようなら、`work/steamos/backup/steamos-root.ext4.pre-payload2` からファーム無し版を作り直せる。

---

## 11. ビルド検証（2026-11-02 朝）

「ARM 対応カーネルは正常にビルドできているか」を次の 6 点で確認した。**すべて OK**。

| 検査 | 結果 |
|---|---|
| arm64 Image ヘッダ | `magic = 0x644d5241`（"ARM\x64"）、`text_offset=0`、`flags=0xa` |
| リンカ整合 | ヘッダの `image_size`（`0x2fa0000`）が `System.map` の `_end - _text` と**完全一致**（ファイルが短いのは .bss を格納しないためで正常） |
| 埋め込み config | `IKCONFIG` から抽出した 329,915 B が `config-good.txt`（旧 Image = 作者のビルド時 config）と**バイト一致**。`DRM_MSM=m`, `DRM_MSM_KMS_FBDEV=y`, `INITRAMFS_SOURCE="initramfs.list"`, `LOCALVERSION="-tb710fu"` |
| 埋め込み initramfs | `bin/busybox` = **aarch64 静的**（machine 183）。`init`, `diag.sh`, `nbdroot.sh` あり（13 エントリ） |
| 再現性 | `KBUILD_BUILD_TIMESTAMP="2026-11-02 00:00:00 UTC"` + `KBUILD_BUILD_USER/HOST` 固定で **2 回ビルド → 完全同一ハッシュ** `6b7e12c5…`。固定しない場合にハッシュが毎回変わるのは version 文字列にビルド日時が入るため（異常ではない） |
| モジュール整合 | `vermagic = 7.2.6-tb710fu SMP preempt mod_unload aarch64`、`CONFIG_MODVERSIONS` なし（CRC 照合なし）、`MODULE_SIG` なし → rootfs の 1653 個の .ko はそのまま使える |

ツールチェーンは `kernel-build-x` の `aarch64-linux-gnu-gcc (Debian 14.2.0-19)`、
`ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-`。**`kernel-build`（x86 用）では絶対にビルドしない**
（`olddefconfig` で config が壊れた 30 MB Image ができる）。

`Image-fixed2`（`f0cc4836…`）と `Image-fixed3`（`fcfd42f9…`）は同じ config / initramfs の
非固定タイムスタンプ版で、**正典は `Image-fixed4`**。boot 3 種は `Image-fixed4` から作り直した。
