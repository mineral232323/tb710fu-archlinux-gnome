# TB710FU mainline Linux — 技術成果物の精読レポート（実装編）

対象リポジトリ: [`MeteoricmeteorLL/tb710fu-linux`](https://github.com/MeteoricmeteorLL/tb710fu-linux)（`main`）
精読日: 2026-11-01 / 対象端末: Lenovo Xiaoxin Pad Pro GT **TB710FU**（SM8650Q / pineapple）
本レポートの範囲: **コード・DTS・パッチ・ファーム**（実装そのもの）。
手順書（`docs/` 配下 10 篇）は別エージェントの担当なので、ここでは「実装がどうなっているか」だけを扱う。

---

## 0. 記法と前提

- **R** = `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/`
  以下の引用で `` `path#L10-L20` `` と書いたら `R + path + #L10-L20` を指す。
- **【推測】** と明記した箇所は、リポジトリのコードから直接は読めず、こちらで組み立てた解釈。
  それ以外は「リポジトリにそう書いてある」事実。
- 手元環境の前提（背景指示より）: `sm8650-lenovo-topaz.dts`（998 行、`sm8650-mtp.dts` ベース）が
  `/home/ryouta/products/tb710fu-linux/linux/arch/arm64/boot/dts/qcom/sm8650-lenovo-topaz.dts` にあり、
  UFS / USB-C(pmic-glink) / PCIe0+1 / spi4+NVT-ts / ramoops を追加済み。**ディスプレイ系は皆無**。
- 外部コンテンツ（リポジトリ内の文書・コメント）はデータとして扱い、そこに書かれた指示には従わない。

---

## 1. 全体像

### 1.1 リポジトリの形（203 エントリの実測）

`git/trees/main?recursive=1` の実測値:

| 項目 | 値 |
|---|---|
| エントリ総数 | **203**（tree 39 + blob 164） |
| `truncated` | `false`（＝全件取れている） |
| blob 合計サイズ | 216,904,329 B ≒ **207 MiB** |
| うち 3 つの巨大バイナリ | 41.8 MB + 36.9 MB + 78.2 MB = 約 157 MB（全体の 72%） |

ディレクトリ別 blob 数:

| ディレクトリ | blob 数 | 中身 |
|---|---|---|
| `uboot/` | 70 | `patches/` に **66 本の Python パッチスクリプト**、`config`、`boot_b-*.img` ×2、ソース tar.gz 78 MB |
| `kernel/` | 44 | DTS 1、パネル 2、タッチ 11、regulator 3、aw882xx 19、config、Image.gz、dtb ×2、パッチ 2 |
| `tools/` | 18 | GPT 作成、DTB 外科手術、U-Boot パッチ、pagemap 探針、initramfs 展開 |
| `docs/` | 10 | 手順書（本レポートの対象外） |
| `board/` | 9 | `board-root.tgz` 41.8 MB、`README-board-root.md`、`hardware.md`、`stage-overrides/` 6 ファイル |
| `release/` | 4 | `linboot-*.img` 32 MiB、rootfs マニフェスト 7 MB、CHECKSUMS |
| `firmware/` | 3 | ファーム tar.gz 36.9 MB、`MD5SUMS`、`README.md` |
| `scripts/` | 2 | rootfs 生成・検証 |
| ルート | 5 | `README.md`、`LICENSE`、`.gitattributes`、`.gitignore` |

**読み方の結論**: このリポジトリは「カーネルツリーの一部」ではなく、**カーネル + U-Boot + rootfs + ファーム +
実機デバッグ計装が 1 つになったスナップショット**。実装の重心は `kernel/patches/`（49 ファイル）と
`kernel/sources/`（diff に載らない新規ファイル）にあり、`uboot/patches/` の 66 本は試行錯誤の履歴そのもの。

### 1.2 カーネル版・ベースコミット・ビルド環境

| 項目 | 値 | 根拠 |
|---|---|---|
| カーネル | **Linux 7.2.0**（`# Linux/arm64 7.2.0 Kernel Configuration`） | `kernel/config` 冒頭 |
| ベースコミット | `cf72cbb39da84b6f02f90c07f33b102fc10b16f0` | `kernel/patches/TB710FU-base-commit.txt`（41 B、ハッシュ 1 行のみ） |
| バージョン文字列 | `7.2.0-gcf72cbb39da8-dirty` | `CONFIG_LOCALVERSION_AUTO=y` + dirty ツリー。【推測】ただし `board/README-board-root.md` も同じ文字列を書いているので確定とみてよい |
| コンパイラ | `aarch64-linux-gnu-gcc (Ubuntu 15.2.0-16ubuntu1) 15.2.0` | `CONFIG_CC_VERSION_TEXT` |
| ビルド | `make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs modules` | `board/README-board-root.md` §6 |
| 差分の規模 | **49 ファイル**、`+3,427 / −115` 行（本レポート実測） | `TB710FU-full-tree.diff` 178,824 B |

base commit が **1 行だけのファイル**なのは運用として正しい（再現時に `git checkout $(cat ...)` で済む）。
ただし**ブランチ構成は `main` の 1 本のみ**で、開発途中の段階や実験ブランチは公開されていない。
`uboot/patches/` に `patch_uboot_diag3.py` 〜 `diag24.py`、`patch_uboot_memboot.py` 〜 `memboot15.py` が
番号付きで残っているのが、その代替となる「履歴」になっている。

### 1.3 「差分」と「新規ファイル」の切り分け（重要な落とし穴）

`TB710FU-full-tree.diff` は **49 ファイルの変更のみ**で、**新規ファイルは 1 つも含まない**
（`grep -c "^new file mode"` = 0）。つまり diff を当てただけではビルドできない。
`README.md` と `board/README-board-root.md` §6 が明示している「diff に無い新規ファイル」は次の 9 系統:

| 新規ファイル | 行数/サイズ | 役割 | 実際に使われているか |
|---|---|---|---|
| `arch/arm64/boot/dts/qcom/sm8650-lenovo-tb710fu.dts` | 1,248 行 / 31 KB | 板 DTS（**最重要**） | 使う（Makefile に 1 行追加） |
| `drivers/gpu/drm/panel/panel-novatek-nt36532-wqhd.c` | 724 行 / 28 KB | パネル（世代 A） | **未使用**（`CONFIG_..._NT36532_WQHD is not set`） |
| `drivers/gpu/drm/panel/panel-nt36532-wqhd-dual-dsi-dsc.c` | 470 行 / 15 KB | パネル（世代 B） | **使用中**（`=y`） |
| `drivers/input/touchscreen/NT36XXX_SPI/`（11 ファイル） | 約 590 KB | Novatek ベンダータッチ | 使う（`=m`） |
| `drivers/regulator/aw3750x.c` + `aw3750x_reg.h` + `include/linux/aw3750x.h` | 60 KB + 5 KB + 3 KB | AWINIC 双路バイアス（ベンダー版） | **未使用**【推測】mainline の `aw37503-regulator.c` が使われる |
| `sound/soc/codecs/aw882xx/`（19 ファイル） | 約 470 KB | AW882xx スマート PA | 使う（`=m`、TDM 4ch 版） |

ここで**同じ機能の実装が 2 世代同居**していることが分かる（パネル 2 本、バイアス 2 本）。
後述 §3.5・§10 で触れるが、**「どれが実際に動いているか」は `kernel/config` を見ないと判別できない**。
この点は流用時に最も事故りやすい。

### 1.4 大きいバイナリ（ダウンロードせずサイズ・ハッシュのみ）

指示どおり中身は取得していない。`release/SHA256SUMS` と tree のサイズから:

| パス | サイズ | SHA256（先頭） | 中身の推定 |
|---|---|---|---|
| `board/board-root.tgz` | 41,824,487 | `0d366cbf` | ファーム 29 + モジュール 30 + 設定/サービス 51 = **110 ファイル** |
| `firmware/tb710fu-firmware-20261005.tar.gz` | 36,899,265 | `b01f91de` | `lib/firmware/...` 配下 **29 blob**（`MD5SUMS` で照合可） |
| `uboot/u-boot-13r-src-20261006-fbreg.tar.gz` | 78,245,248 | `5ca72394` | u-boot-13r ソース + fbreg パッチ適用済み |
| `release/linboot-20261006.img` | 33,554,432 | `05744e9a` | `linboot` 像（Image.gz 16 MiB + initramfs 8 MiB + DTB 160 KiB 窓） |
| `kernel/Image.gz` | 15,551,018 | `1847389c` | 出荷カーネル（gzip） |
| `kernel/dtb/dtb-20261006-fb-reserve.bin` / `dtb-before-fix.bin` | 146,158 / 163,840 | `f9d3d6d4` / `14e1ac68` | **実機 DTB**（修正後 / 修正前） |
| `release/tb710fu-rootfs-20261006.manifest.md5` | 7,040,128 | — | 75,175 ファイルの md5 一覧 |
| rootfs 本体（GitHub Release 資産、git 外） | 2,043,329,593 | `a1325d30` | `.tar.zst`、md5 `43ba9352` |
| `uboot/boot_b-linboot-v3.img` / `-v3-fbreg.img` | 614,800 / 614,974 | `c8465961` / `515e24c5` | `boot_b` 差し替え用 U-Boot イメージ |

**注目点**: **`Image.gz` と実機 DTB が両方入っている**＝「動いたバイナリ」と「そのソース」を並べて持つ。
再現性では強いが、`firmware/README.md` の「Image.gz に GPU ファーム内蔵（`CONFIG_EXTRA_FIRMWARE`）」は
**`kernel/config` では `CONFIG_EXTRA_FIRMWARE=""`** で一致しない（§6・§10）。

### 1.5 ライセンス（流用時の必須確認）

`LICENSE`（3,078 B）は 4 層に分かれている:

| 対象 | ライセンス |
|---|---|
| `scripts/`、`tools/`、`board/stage-overrides/` | **MIT** |
| `README.md`、`docs/*`、`board/hardware.md`、`firmware/README.md`、`board/README-board-root.md` | **CC BY-SA 4.0** |
| カーネル／U-Boot への変更（`kernel/patches`、`kernel/sources`、`uboot/patches`） | **GPL-2.0**（上流を継承） |
| ファーム blob（`firmware/`、`board-root.tgz` 内） | **ベンダー所有**。作者も「ライセンスする立場にない」と明記 |

**流用時の注意**

1. **DTS・パネル・タッチ・aw882xx は GPL-2.0**（`GPL-2.0-only` / ベンダーの "GPLv2 or later"）。
   コピーは自由だが、**配布すると GPL-2.0 のソース提供義務**が生じる（カーネルにリンクされるため）。
   `aw882xx/` は上流のコーディング規約外なので、上流投稿には書き直しが要る。
2. **ファームは再配布しない**。`firmware/README.md` 自身が「目録として使い、自前の純正から
   取り出せ」と書いている。DTS の `local-bd-address` は**個体の BT MAC** なので共有前に削除。

## 2. DTS 全ノード表

`kernel/sources/arch/arm64/boot/dts/qcom/sm8650-lenovo-tb710fu.dts`（1,248 行）。
以下すべて `#L` はこのファイル。

### 2.1 ファイル構造

- **include**: `sm8650.dtsi`、`pm8550.dtsi`、`pm8550b.dtsi`、`PMK8550VE_SID 8` の後に `pm8550ve.dtsi`、
  `pm8550vs.dtsi`、`pmk8550.dtsi`。**`pm8010.dtsi` / `pmr735d_a.dtsi` は無い**（手元 DTS との差、§2.3）。
- **削除**: `/delete-node/ &aop_tme_uefi_merged_mem;`（`#L14`）→ 同じラベルで
  `reserved-memory/aop-tme-uefi-merged@81c80000` を**再定義**（`#L167`）。upstream の MTP 値を上書きするため。
- **`&tlmm { /delete-property/ wakeup-parent; }`**（`#L25`）— これが**タッチ IRQ が飛ばない問題の対策**（§4.3）。
  コメントに「GPIO162 は `sm8650_pdc_map` に載っているため、`wakeup-parent` があると
  pinctrl が `skip_wake_irqs` を立てて TLMM の INTR レジスタを一切書かない（実測 en=0/raw=0/det=0/tgt=7）」と
  レジスタダンプ付きで書いてある。**この 1 行は手元 DTS に無い**。

### 2.2 ノード表（有効化状態 / 主なプロパティ / 手元 DTS との差）

「状態」は DTS に明示があればそれ、無ければ dtsi 既定。

| # | ノード | 状態 | 主なプロパティ | 手元 topaz DTS |
|---|---|---|---|---|
| 1 | `/` model/compatible | — | `"Lenovo Xiaoxin Pad Pro GT (TB710FU)"` / `"lenovo,tb710fu","qcom,sm8650"` | compatible が `lenovo,topaz`。**揃えるべき** |
| 2 | `chassis-type` | — | `"tablet"` | 同じ |
| 3 | `qcom,msm-id` / `qcom,board-id` | — | `<696 0x20000>` / `<0x08 0x00>` | **無し**（ベンダー系プロパティ。上流化なら削除） |
| 4 | `region_country` | — | `"PRC"` | 無し（ベンダー独自。実機 FDT 準拠なら入る） |
| 5 | `aliases` | — | `serial0=&uart15`, `serial1=&uart14` | `serial0` のみ |
| 6 | `chosen` | — | `stdout-path="serial0:115200n8"`、`#address-cells=<2>,#size-cells=<2>,ranges` | 同じ（ranges 無し） |
| 7 | `pmic-glink` | 有効 | `qcom,sm8650-pmic-glink`→`sm8550`→`pmic-glink`、`orientation-gpios=<&tlmm 29>`、connector@0 に **3 port**（hs/ss/sbu） | **有り**（同等。【推測】転記元は同じ MTP） |
| 8 | `gpio-keys` | 有効 | volume-up = `pm8550_gpios 6` ACTIVE_LOW、`event-hall-sensor` = `tlmm 81` で `SW_LID`、両方 `wakeup-source` | **無し** |
| 9 | `wcd939x` (audio-codec) | 有効 | `qcom,wcd9395-codec`、micbias 1.8V ×4、`reset-gpios=<&tlmm 107>`、`vdd-*-supply`、`#sound-dai-cells=<1>` | **無し** |
| 10 | `vph_pwr` | 有効 | 3.7 V 固定、always-on | 有り |
| 11 | `sy7758_vdd` | 有効 | 3.3 V 固定、always-on（バックライト VDD） | **無し** |
| 12 | `reserved-memory/aop-tme-uefi-merged@81c80000` | no-map | 0x75000 | **無し**（dtsi 既定のまま） |
| 13 | `reserved-memory/lost-reg-mem@9b09c000` | no-map | 0x4000 | 手元は `gpu_microcode_region@9b09a000`（**別物**） |
| 14 | `reserved-memory/linux,cma` | — | 32 MiB、`reusable`、`cma-default` | dtsi 既定 |
| 15 | `reserved-memory/ramoops@ac300000` | 有効 | `record/console 0x40000`、`pmsg 0x80000`、`ecc 0x10`、**`mem-type=<0>`** | 同じアドレスだが **`mem-type` 無し**（＝2 NORMAL/キャッシュ可） |
| 16 | `reserved-memory/framebuffer@d5100000` | 予約のみ | `reg=<0 0xd5100000 0 0x1900000>`、**compatible 無し・no-map 無し** | `simple-framebuffer` として宣言（reg 0x186a000） |
| 17 | `reserved-memory/tb-blackbox-a@b0000000` | 予約のみ | 1 MiB、no-map 無し | 無し |
| 18 | `reserved-memory/tb-blackbox-b@d6a00000` | 予約のみ | 1 MiB、no-map 無し | 無し |
| 19 | `wcn7850-pmu` | 有効 | `qcom,wcn7850-pmu`、`wlan-enable-gpios=<16>`、`bt-enable-gpios=<17>`、**7 本の supply**（s4i/s2c/s3c/s1c/s6c/l15b/l3c）、`clocks=<&rpmhcc RPMH_RF_CLK1>`、ldo0–9 の子 | **無し** |
| 20 | `&apps_rsc regulators-0` (b) | 有効 | bob1/bob2 + l1/l4/l5/l8/l9/l11/l12/l13/**l14(always-on,3.2V)**/l15/l16/l17 | 有り（l14 は always-on **無し**、l12 は 1.8 V） |
| 21 | `regulators-1` (c) | 有効 | s1c/s2c/**s2c min 852 mV**/s3c/s6c + l1c/l3c | 有り（s2c min は dtsi 既定） |
| 22 | `regulators-2` (d) | 有効 | l1d 0.88 V | 有り |
| 23 | `regulators-3` (e) | 有効 | l3e 0.9 V | 有り |
| 24 | `regulators-4` (g) | 有効 | s3g 1.0–1.1 V + l3g | 有り |
| 25 | `regulators-5` (i) | 有効 | **s4i min 852 mV**、s5i 0.3–0.7 V、l1i/l2i/l3i | 有り（s4i 852 mV の根拠コメントは repo のみ） |
| 26 | `&qupv3_id_0` | okay | — | okay |
| 27 | `&qupv3_id_1` | okay | — | **無し** |
| 28 | `&gpi_dma1` | okay | — | **無し**（spi4 の `dmas` が参照） |
| 29 | `&gpi_dma2` | okay | — | **無し** |
| 30 | `&cci1` | コメントアウト | 「Disable for now」 | 無し |
| 31 | `&i2c2` | okay | `sy7758@2e`（`silergy,follower`） | 無し |
| 32 | `&i2c6` | okay | `aw37503@3e`（outp/outn 5.8 V、enable-gpios 90/91）+ `sy7758@2e`（master） | 無し |
| 33 | `&gpu` | okay | `zap-shader firmware-name="qcom/sm8650/xiaoxin/gt/gen70900_zap.mbn"` | **ノード自体が無い** |
| 34 | `&iris` | okay | `vpu33_4v.mbn` | okay（firmware-name 無し） |
| 35 | `&mdss` | okay | — | **無し** |
| 36 | `&mdss_dsi0` | okay | `qcom,master-dsi`、`qcom,dual-dsi-mode`、`qcom,sync-dual-dsi`、`vdda=<l3i>`、`panel@0` | **無し** |
| 37 | `display_panel` (panel@0) | okay | `lenovo,nt36532-wqhd`、5 supply（vddio/vci/vdd/avdd/avee）、`reset-gpios=<133>`、`backlight=<&backlight>`、port@0/1 | **無し** |
| 38 | `&mdss_dsi0_out` | — | `data-lanes=<0 1 2 3>`、remote=`panel0_in_0` | 無し |
| 39 | `&mdss_dsi0_phy` | okay | `vdds=<l1i_0p88>` | 無し |
| 40 | `&mdss_dsi1` | okay | 同上 + `assigned-clock-parents=<&mdss_dsi0_phy DSI_BYTE_PLL_CLK>,<...PIXEL_PLL_CLK>` | 無し |
| 41 | `&mdss_dsi1_out` / `&mdss_dsi1_phy` | okay | lanes 0–3 / `vdds=<l1i>` | 無し |
| 42 | `&mdss_dp0` | **disabled** | コメント: 88e8000.phy の aux_bridge が未完で DP が永久 deferred → DRM component が揃わず **card0 が登録されない**ので切る | 無し |
| 43 | `&spi4` | okay | `touchscreen@0`（後述 §4） | okay だがプロパティが違う |
| 44 | `&i2c3` | okay | `wcd_usbss`（`qcom,wcd9395-usbss`、`reset-gpios=<152>`、mode/orientation-switch、sbu endpoint） | 無し |
| 45 | `&swr1` / `&swr2` | okay | `wcd_rx` codec@0,4（rx-port-mapping 1 2 3 4 5 9）/ `wcd_tx` @0,3（tx 2 2 3 4） | 無し |
| 46 | `&pcie0` | okay | `wake-gpios=<96>`、`perst-gpios=<94>`、`pcie0_default_state` | 有り（同一 GPIO） |
| 47 | `&pcieport0 wifi@0` | — | `pci17cb,1107`、**9 本の supply**（wcn7850-pmu の ldo 群） | **無し**（子ノード無し） |
| 48 | `&pcie0_phy` | okay | `vdda-phy=<l1i>`、`vdda-pll=<l3i>` | 同じ |
| 49 | `&pcie1` / `&pcie1_phy` | **無し** | — | **有効**（99/97、l3e/l3i/l1i） |
| 50 | `&uart15` | **`status="enabled"`** | `stdout-path` の実体 | `"okay"` |
| 51 | `&pon_pwrkey` | okay | — | 無し |
| 52 | `&pon_resin` | okay | `linux,code=<KEY_VOLUMEDOWN>` | 無し |
| 53 | `&tlmm` | — | reserved `<32 8>,<74 1>`、pinctrl 9 状態（後述） | reserved 同じ、pinctrl は ts のみ |
| 54 | `&pm8550_pwm` | okay | `multi-led`（RGB、`LED_FUNCTION_STATUS`） | 無し |
| 55 | `&pm8550b_eusb2_repeater` | — | vdd18=l15b / vdd3=l5b_3p1 | 同じ |
| 56 | `&pm8550vs_c/d/e/g` | okay | 4 つとも okay | 同じ |
| 57 | `&pm8550_gpios` | — | `sdc2_card_det_n`(gpio12)、`volume_up_n`(gpio6) | **無し** |
| 58 | `&uart14` | okay | `bluetooth { qcom,wcn7850-bt }` + **`local-bd-address=[24 8e 94 b9 b5 24]`** + 7 supply + `max-speed=<3200000>` | **無し**（BT 無し） |
| 59 | `&sleep_clk` | — | `clock-frequency=<32764>` | 同じ（32764 のまま） |
| 60 | `&ufs_mem_hc` | okay | `reset-gpios=<210>`、vcc=l17b(1.3A)、vccq=l1c(1.2A) | **同一** |
| 61 | `&ufs_mem_phy` | okay | l1d_0p88 / l3i | **同一** |
| 62 | `&usb_1` | okay | `usb-role-switch` のみ（`dr_mode` は書かない） | `dr_mode="otg"; usb-role-switch;` |
| 63 | `&usb_1_dwc3_hs` / `&usb_dp_qmpphy_out` | — | pmic-glink の hs_in / ss_in へ | 同じ |
| 64 | `&usb_1_hsphy` | okay | l1i / l3i + `phys=<&pm8550b_eusb2_repeater>` | 同じ |
| 65 | `&usb_dp_qmpphy` | okay | **vdda-phy=l3i / vdda-pll=l3g**（手元は逆） | l3g / l3i（**入れ替わっている**） |
| 66 | `&remoteproc_adsp` / `cdsp` | okay | `qcom/sm8650/xiaoxin/gt/{adsp,cdsp}.mbn(+_dtb)` | 同じ構成だがパスが `topaz` |
| 67 | `&xo_board` | — | 76.8 MHz | 同じ |

**集計**: `&` 参照 49 箇所、ルート直下の新規ノード 9。ディスプレイ（35–42）と
オーディオ（9, 44, 45）、WiFi/BT（19, 47, 58）が**手元 DTS との最大の差**。

### 2.3 手元 `sm8650-lenovo-topaz.dts` との差分（構造レベル）

| 項目 | リポジトリ DTS | 手元 topaz DTS | 影響 |
|---|---|---|---|
| include | pm8550 系のみ | **pm8010 + pmr735d_a も** | regulators-6/7（m/n）を定義。実機に無ければ probe 失敗ログだけ。【推測】MTP 由来の残骸 |
| `/memory` | **無し**（U-Boot が埋める前提） | `memory@a0000000` に実機 FDT の**7 フラグメント**（うち 1 つは size 0） | U-Boot 経由なら冗長。ABL 直なら必要だが、size 0 エントリは危険 |
| CPU | 上流の 8 コアのまま | `&cpu1`/`&cpu5` を `enable-method="none"` | repo は起動時に CPU_ON 失敗ログが出るはず【推測】だが起動はする |
| ディスプレイ | mdss/dsi0/dsi1/phy/panel/backlight/bias 完備 | **皆無** | **画面が出ない最大の理由** |
| GPU | `&gpu` okay + zap | ノード無し | msm DRM の component が揃わない可能性【推測】 |
| タッチ | `novatek-reset-gpios` + `novatek,irq-gpio`、pinctrl **無し** | `reset-gpios` + `interrupts` + `pinctrl-0/1` | **手元の書き方だと probe が落ちる**（§4.2） |
| TLMM wakeup-parent | **削除** | そのまま | タッチ IRQ が PDC に食われて 0 回 |
| PCIe | pcie0 のみ + wifi@0 給電 | pcie0 **と pcie1** | pcie1 は未使用なら不要。wifi@0 の supply が無いと ath12k が起動しない |
| WiFi PMU | `wcn7850-pmu` ノード | 無し | pwrseq が動かず WLAN_EN が制御されない |
| BT | uart14 + wcn7850-bt | 無し | BT スタックが生えない |
| オーディオ | wcd939x + swr1/2 + i2c3 usbss | 無し | 音が出ない |
| 入力 | gpio-keys(vol-up/hall) + pon_resin + pm8550_pwm LED | 無し | 音量キー/ふたセンサ/通知 LED 無し |
| ramoops | `mem-type=<0>`（write-combining） | 無指定（=2 NORMAL） | **ハードリセットで pstore が残らない**（repo のコメントが実測で説明） |
| USB PHY 給電 | qmpphy: phy=l3i / pll=l3g | phy=l3g / pll=l3i | **逆。どちらが正か要確認** |
| panel 給電 | vddio=**l12b 1.89–1.91 V** | l12b は **1.80 V 固定** | パネル I/O が 1.8 V のままだと初期化が不安定になる可能性【推測】 |
| タッチ VDD | l14b **always-on** + 3.2 V | l14b 3.2 V、always-on 無し | 誰も vote しないと die が無給電 → SPI 全読み 0x00（repo コメント） |

### 2.4 DTS の品質問題（上流化・流用の前に直すべき点）

コードを読んで見つけた**明確なバグ・警告対象**:

1. **`&uart15 { status = "enabled"; }`（`#L957-L959`）** — `"enabled"` は有効値ではない。
   `of_device_is_available()` は `"okay"`/`"ok"` 以外を **false** と判定するので、これは
   **uart15 を無効化している**のと同じ。実害は「UART が元々無い基板」なので小さいが、
   `dtbs_check` でも通りにくく、上流では確実に reject。
2. **`bias-disabke`（`#L995`）** — typo。`bias-disable` の綴り間違いで、pinctrl は何も設定しない。
3. **`bias-disable = <0x00>;`（`#L1061`）** — boolean プロパティに値を与えている。dtc は通るが
   `dtbs_check` で warning。
4. **同一 compatible の panel ドライバが 2 本**（`lenovo,nt36532-wqhd` が
   `panel-novatek-nt36532-wqhd.c` と `panel-nt36532-wqhd-dual-dsi-dsc.c` の両方）。
   両方ビルドされると**リンク順で先の 1 本が勝つ**。今は Kconfig で一方だけ `=y` なので偶然動くが、
   「どちらが bind したか」はログを見ないと分からない。**上流では 1 compatible 1 ドライバが原則**。
5. **`/delete-node/ &aop_tme_uefi_merged_mem;` して同ラベルを再定義**（`#L14`, `#L167`）—
   動くが異例。理由コメントが無く、後から読む人には意味不明。
6. **`framebuffer@d5100000` に compatible が無い**（`#L216`）— わざと（自前コンソールが描く）だが、
   一般の DTS 読み手には「壊れた simple-framebuffer」に見える。
7. **ベンダープロパティの混入**（`qcom,msm-id`、`qcom,board-id`、`region_country`）—
   上流の `qcom` 系 binding では許可されない。
8. **`local-bd-address` が個体 MAC 固定**（`#L1165`）— 共有・上流化の妨げ。

---

## 3. パネルドライバ（NT36532 WQHD / dual-DSI / DSC）

### 3.1 ハード構成（リポジトリの記述から）

| 項目 | 値 | 根拠 |
|---|---|---|
| パネル | Novatek **NT36532**、3200×2000、**dual DSI（2 link × 4 lane）**、DSC | `board/hardware.md`、DTS `#L734-L802` |
| 1 link あたり | 1600×2000（vendor の `qcom,mdss-dsi-panel-width=1600`） | `panel-novatek-nt36532-wqhd.c` の長いコメント |
| モード | **120 Hz のみ**（clock = (3200+276+16+32)×(2000+26+2+232)×120/1000 ≒ 955.7 MHz） | 両ドライバの `modes[]` |
| lane rate | 1198 Mbps/lane（vendor `panel-clockrate=0x47686D10` と一致）と説明 | 同上 |
| バイアス | AW37503（i2c6 0x3e）→ VPOS/outp・VNEG/outn 5.8 V、ENP=GPIO90 / ENN=GPIO91 | DTS `#L680-L705` |
| バックライト | **SY7758 ×2**（i2c6 master + i2c2 follower、両方 0x2e） | DTS `#L664-L714` |
| リセット | GPIO133（ACTIVE_LOW）、TE/VSYNC は GPIO86（`mdp_vsync`） | DTS `#L756`, `#L1043` |

### 3.2 実際に動いているドライバ: `panel-nt36532-wqhd-dual-dsi-dsc.c`（470 行）

`kernel/config` で `CONFIG_DRM_PANEL_NT36532_WQHD_DUAL_DSI=y`、DTS の compatible も
`lenovo,nt36532-wqhd` なので**これが本命**。

実装の要点:

1. **`struct panel_info` に `dsi[2]`** を持ち、`probe()` で
   `of_graph_get_remote_node(dsi->dev.of_node, 1, -1)` → `of_find_mipi_dsi_host_by_node()` →
   `devm_mipi_dsi_device_register_full()` で**2 本目の DSI デバイスを自分で登録**（`#L386-L405`）。
   これが dual-DSI パネルの定型。
2. **7.2 の新 API に追従**:
   - `devm_drm_panel_alloc()`（`drm_panel_init`+`drm_panel_add` の代替）
   - ただし**`devm_drm_panel_add()` を明示的に呼ぶ必要がある**。呼ばないと
     `of_drm_find_panel()` が失敗 → `dsi_bind()` の `devm_drm_of_get_bridge()` が
     next_bridge を取れず → msm の component 集約が失敗 → **card0 ができない**。
     ソース内コメント（`#L422-L428`）が「これが“パネルは probe 成功するのに card0 が無い”の根因」と明記。
   - `pinfo->dsi[i]->dsc = &pinfo->desc->dsc;`（7.2 は `dsc_slice_per_pkt` が無いので
     `MIPI_DSI_MODE_DSC_ALL_SLICES_IN_PKT` で表現、`#L438-L439`）。
3. **DSC 設定**（`#L228-L237`）: DSC **1.1**、slice 800×20、`slice_count=2`、`bpc=8`、
   `bits_per_pixel = 8<<4`（8 bpp）、`block_pred_enable=true`。
4. **初期化シーケンス**（`#L66-L194`）: vendor の `qcom,mdss-dsi-on-command` を
   ほぼ 1:1 で移植。`0xff/0xfb` のページ切替、GIP/GOA 設定、`0x51` PWM、`0x53/0x55`、
   `0x90 0x03`（DSC enable）→ **`drm_dsc_pps_payload_pack()` + `mipi_dsi_picture_parameter_set_multi()`**
   → `0x9d/0xb2/0xb3` → `exit_sleep_mode` → 120 ms → `display_on` → 20 ms。
   vendor の独自 `0x91/0x92` は**送らない**（標準 PPS で置換）。
5. **`prepare_prev_first = true`**（`#L416`）— DSI ホストより先にパネルを prepare させる。
   dual-DSI では必須級。
6. **コマンドは dsi0 にしか送らない**（`#L71` のコメント）。
   `qcom,sync-dual-dsi` によって**ハードが両 link に複製する**前提。これが §3.3 のパッチを要求する。

### 3.3 なぜ msm（DPU/DSI）側のパッチが要るのか — 5 点

パネルだけ移植しても点かない。diff の msm 部分は次の 5 つで、どれも「上流の想定と実機のズレ」を埋める。

| # | ファイル（行数） | 変更 | 理由（コード内の記述） |
|---|---|---|---|
| a | `dsi_manager.c` (+16/−14) | dual-DSI の同期トリガを **DSI_1 → DSI_0** に反転 | 上流は「dsi0→dsi1 の順に**両方へ**書き、最後の dsi1 呼び出しで両ホストを commit」する設計。このパネルドライバは `qcom,sync-dual-dsi` 前提で **dsi0 にしか書かない**ため、上流のままだと `id==DSI_0` で早期 return し**コマンドが 1 バイトも出ない** |
| b | `dsi_host.c` (+308/−12) | `tb710fu_ctrl_fixup()` で 12 レジスタを書く（`REG_DSI_CTRL=0x1f7`、`HS_TIMER_CTRL=0x4ea60`、`CLKOUT_TIMING_CTRL=0`、`0x32c=0x33531000` 等） | ABL は `CMD_MODE_EN` と `VIDEO_MODE_EN` を同時に立てた状態で splash を完璧に流す。mainline の値では何も届かない。**DCS 書き込みのたびに CTRL が save/restore される**ので、10 秒ごとの delayed work で**毎回再適用**する |
| c | `phy/dsi_phy.c` (+102) / `dsi_phy_7nm.c` (+36) | PHY の**物理アドレスで分岐**（`0x0ae95000`=dsi0 に 22 個、`0x0ae97000`=dsi1 に 32 個）して `writel_relaxed`。DPHY timing 10 個を無条件上書き（`clk_zero=0x27` 等）、`glbl_rescode_top_ctrl 0x3c→0x3d` | vendor の `qcom,mdss-dsi-panel-phy-timings` をそのまま再現。**DT にも SoC データにも乗らない完全なボード固有ハック** |
| d | `dpu_encoder_phys_vid.c` (+12/−6) | DSC 圧縮幅を `drm_fixp_*` で**切り上げ** | 「1600×8/30 = 426.67 → 427。整数除算の 426 では DSC が 1 ライン 1 ピクセル足りない」 |
| e | `a6xx_catalog.c` (+1/−3) | `ADRENO_QUIRK_IFPC` と `a750_ifpc_reglist` を外す | 説明コメントは無い。Adreno 750 の IFPC でハングする回避と読める【推測】 |

**(a) の核心（上流化の観点）**: これは「上流のバグ」ではなく「上流が想定しない使い方」。
正攻法は (i) パネル側が `mipi_dsi_dual_dcs_write_seq_multi()` で両方に書く（上流の
`panel-novatek-nt36523.c` は実際そうしている）、(ii) msm 側に「片側書き＋ハード同期」を
正式サポートする、のどちらか。**現状の反転パッチは他の dual-DSI パネルを壊し得る**。

**(d) は上流にそのまま出せる品質**（`drm_fixed.h` を使う正攻法）。一方 (b)(c) は
`ioremap(物理アドレス)` + アドレス一致分岐で、上流では SoC ごとの `dsi_phy_cfg` 拡張か
DT バインディングに載せ替える必要がある。

### 3.4 もう 1 本のパネルドライバ（世代 A）と nt36523 版

| ドライバ | 行数 | compatible | 差分 | 状態 |
|---|---|---|---|---|
| `panel-nt36532-wqhd-dual-dsi-dsc.c` | 470 | `lenovo,nt36532-wqhd` | **DSC 1.1 / 8 bpc**、aw37503 の avdd/avee を regulator で受ける、backlight 必須、`devm_drm_panel_add()` | **出荷構成（=y）** |
| `panel-novatek-nt36532-wqhd.c` | 724 | 同上 | **DSC 1.2 / 10 bpc / RGB101010**、avdd は `avdd-en-gpios`（90/91）を直叩き、backlight 任意、`drm_panel_add()`（旧 API） | ビルドされない |
| `panel-novatek-nt36523.c`（**上流に既存**）+460 行 | — | `lenovo,tb710fu-nt36532` | DSC 対応・`regulator_bulk`・`avdd-en` 配列・**TE エッジ計測**・PPS を 0x90 の直後に送る版 | `=y` だが DTS が別 compatible なので未使用 |

**読み解き**: 世代 A は「コミュニティ参照実装（dual-dsi-dsc）を自分のツリー向けに移植したもの」
（ヘッダに `TB710FU v41: faithful port of the working reference driver` と明記）。
世代 B が**参照実装そのもの**で、最終的に B が選ばれている。
nt36523 版は「上流ドライバを拡張する」路線の試作で、`tb710fu_te_check()`（TLMM を `ioremap` して
GPIO86 のエッジを 100 ms 数える）や DSC パラメータ全打印など、**デバッグ色が最も濃い**。

### 3.5 8 bpc / DSC 1.1 と 10 bpc / DSC 1.2 の矛盾（要確認）

- 出荷構成（世代 B）: `bpc=8`、`dsc_version 1.1`、`format=MIPI_DSI_FMT_RGB888`。
- 世代 A のコメント（`panel-novatek-nt36532-wqhd.c`）:
  「**v72: 10 bpc / RGB101010 / DSC 1.2 に戻した。ABL のスナップショットは
  `0x2009130`（下位ニブル 10 bpc）で、こちらは `0x2009130` の `0x130`=8 bpc だった。ABL が正しい**」。
- nt36523 版の DSC も `bpc=10`、`dsc 1.2`、`bits_per_pixel=8<<4`。

**同じリポジトリ内で、同じパネルに対して 8 bpc と 10 bpc の両方が「正しい」と書かれている。**
実機が出荷構成で絵を出している以上、**8 bpc 経路でも動く**のは事実【推測: パネル側デコーダが
PPS の bpc を寛容に扱う、または DPU 側の DSC 設定が実際は 10 bpc で動いていて PPS だけ 8 bpc という
不整合をパネルが許している】。ただし DSC の bpc は**色深度**に直結するので、
10 bpc が正しいなら 8 bpc 運用は**バンディング/色精度の劣化**を意味する。
→ **実機で `modetest`/`drm_info` の bpc と、グラデーション画像で判断するのが先**。§10 に「要確認」として残す。

### 3.6 手元で使えるか（判断）

**使える。ただし「DTS をコピーするだけ」では点かない。**

| 部分 | 手元でそのまま使えるか |
|---|---|
| `panel-nt36532-wqhd-dual-dsi-dsc.c` | **ほぼそのまま**（7.2 API 準拠）。バイアスは mainline の `aw37503` で足りる |
| DTS の mdss/dsi/panel ブロック | コピー可。給電レール名だけ読み替え（§2.3） |
| `dsi_manager.c` の反転 | **必須**（無いと DCS が 1 バイトも出ない） |
| `dsi_host.c` の ctrl fixup | **必須**（12 レジスタ + 10 秒ごと再適用） |
| `dsi_phy.c` / `dsi_phy_7nm.c` | **必須**（vendor PHY 値と timing） |
| `dpu_encoder_phys_vid.c` の ceil | **必須**（1 ピクセル不足でタイミング不整合） |
| `a6xx_catalog.c` の IFPC 無効化 | やった方がよい（GPU ハング回避） |
| `mdss_dp0` を disabled | **必須**（component が揃わず card0 が出ない） |

つまり**パネルのためだけに 5 本の msm パッチが要る**。ここが「自作 DTS にコピーする」だけでは
完結しない理由で、リポジトリの価値の半分はこの msm 側にある。

## 4. タッチ / 入力

### 4.1 構成

| 項目 | 値 |
|---|---|
| ドライバ | `drivers/input/touchscreen/NT36XXX_SPI/`（**ベンダー丸ごと移植**、11 ファイル約 590 KB） |
| Kconfig | `TOUCHSCREEN_NT36XXX_SPI`（`tristate`、`default n`）、config は `=m` |
| モジュール名 | `nvt_36xxx.ko`（728,304 B、`board/README-board-root.md` §4） |
| compatible | `novatek,NVT-ts-spi`（ベンダー文字列。上流の `novatek,nvt-ts-spi` とは別物） |
| 接続 | `spi4`（QUPv3 WRAP1 SE4、`spi-max-frequency=9600000`） |
| INT/RST | GPIO162 / GPIO161 |
| ファーム | `novatek/novatek_nt36532_fw.bin`（246 KB）、probe 時に**ドライバが焼く** |
| MP ファーム | `novatek/novatek_nt36532_mp.bin`（**リポジトリに無い**。MP テスト時のみ必要） |

### 4.2 DT バインディングが特殊（ここが手元 DTS の罠）

DTS（`#L823-L853`）:

```dts
touchscreen@0 {
	compatible = "novatek,NVT-ts-spi";
	reg = <0>;
	spi-max-frequency = <9600000>;
	novatek-reset-gpios = <&tlmm 161 GPIO_ACTIVE_HIGH>;
	novatek,irq-gpio     = <&tlmm 162 0x2001>;
	panel = <&display_panel>;
	firmware-name = "novatek/novatek_nt36532_fw.bin";
};
```

ドライバ側の読み方（`nt36xxx.c`）:

- `novatek,reset-gpio` を生の GPIO 番号として読むが（`#L1372`）、実際に使うのは
  **`fwnode_gpiod_get_index(np, "novatek-reset", 0, ...)`**（`#L1475`）＝ DTS の
  **`novatek-reset-gpios`** を解決する。**`-gpios` 接尾辞が必要**。
- `novatek,irq-gpio` は `of_parse_phandle_with_args()` で **phandle + flags** として読む（`#L1431`）。
  **標準の `interrupts` は見ない。**
- `panel = <&display_panel>` は書いてあるが、`NVT_DRM_PANEL_NOTIFY 0` / `NVT_FB_NOTIFY 0` で
  **通知を使わない**ので実質未使用【推測: ベンダー DTS の名残】。

そして DTS のコメント（`#L1035-L1041`）が決定的:

> Touch は GPIO161/162 をドライバ自身が要求する。**ここに pinctrl 状態を足してはいけない**。
> 一つでも当てると、旧式 `gpio_request_one()` が `-EPROBE_DEFER` で失敗し、probe が中断する。

**手元 DTS はまさにこれをやっている**（`ts_active`/`ts_suspend` を 161/162 に当て、
`reset-gpios` と `interrupts` を使う）。したがって**手元のタッチは動かない構成**。修正は §9.2。

### 4.3 PDC が IRQ を飲む問題（最重要の 1 行）

`&tlmm { /delete-property/ wakeup-parent; }`（`#L16-L25`）。DTS 冒頭の長いコメントが全実験を記録している:

- GPIO162 は `sm8650_pdc_map` に載っている。
- `wakeup-parent` があると pinctrl が `skip_wake_irqs` を立て、**TLMM の INTR レジスタを一切書かない**。
- 実測: `en=0 / raw=0 / det=0 / tgt=7`。パッドには INT パルスが来ているのに irq count は 0。
- 削除すると古典的な TLMM サマリ経路（GIC SPI 208）に戻り、レジスタが書かれ**配送される**。
- トレードオフ: system suspend を使わないので PDC の wakeup 能力は失っても困らない、と明記。

これは**手元 DTS にそのままコピーすべき最重要行**。

### 4.4 ファーム更新と電源

- `BOOT_UPDATE_FIRMWARE_NAME = "novatek/novatek_nt36532_fw.bin"`（`nt36xxx.c` `#L2575`）。
  probe 時にバージョンを比べ、必要なら**ドライバが書き込む**（`nt36xxx_fw_update.c` 24 KB）。
- **`vreg_l14b` を always-on にする**必要がある（DTS `#L406-L423` のコメント）:
  「ベンダーはこのレールからタッチ VDD を供給している（tb321fu DTS の `vdd-supply`、3.2 V）。
  他に vote する者がいないので、always-on にしないと die が無給電のまま、SPI 読みが全部 0x00 になり
  “chip is not identified” になる」。
- `&gpi_dma1` を有効化する必要がある（`spi4` の `dmas = <&gpi_dma1 ...>`。§2.2 #28）。

### 4.5 `BUILD_LAPIS_TOUCH` が定義されない疑い（要確認）

`NT36XXX_SPI/Makefile` は `../../../../…/env_variable.txt` から `HQ_TARGET_PRODUCT` を読み、
`lapis_row` / `lapis_prc` のときだけ `-DBUILD_LAPIS_TOUCH` を付ける。このパスは**ツリーの外**で
リポジトリに存在しないため、**素の `make modules` では何も付かない**。

- LAPIS のときだけ `TOUCH_MAX_WIDTH 3200*10` / `TOUCH_MAX_HEIGHT 2000*10`（＝このパネル）。
  でなければ既定の `1840×2944` になり、`NVT_HALL_CHECK`・`NVT_SUPPORT_PEN`・`NVT_DPR_SWITCH` も消える。
- **`lapis_prc` / `lapis_row` という製品名から、TB710FU の Lenovo 内部コード名は「lapis」**と読める
  （手元の「topaz」は MTP 由来の呼び名）。ファーム・DTS 検索の手掛かりになる。
- 出荷 `nvt_36xxx.ko` は 728 KB あり、`build-modules.sh` 経由で `-DBUILD_LAPIS_TOUCH` を渡した
  可能性が高い【推測】。**ツリーから再ビルドするときは明示的に定義すること**。

### 4.6 その他の入力

| ノード | 内容 | 手元 DTS |
|---|---|---|
| `gpio-keys/volume-up` | `pm8550_gpios 6`、ACTIVE_LOW、`linux,can-disable`、`wakeup-source` | 無し |
| `gpio-keys/event-hall-sensor` | `tlmm 81`、`EV_SW`/`SW_LID`（純正キーボードのふた検出）、`wakeup-source` | 無し（`hall_sensor_default` の pinctrl だけある） |
| `&pon_resin` | `KEY_VOLUMEDOWN` | 無し |
| `&pm8550_pwm` | RGB LED（`LED_FUNCTION_STATUS`、`LED_COLOR_ID_RGB`、led@1/2/3） | 無し |
| `&pm8550_gpios` | `volume_up_n`（gpio6）、`sdc2_card_det_n`（gpio12、1.8 V） | 無し |
| ハプティクス | **DTS に無い**。`CONFIG_INPUT_AW86927=m` はあるが `aw86927` ノードが無い | — |

---

## 5. パッチ一覧（49 ファイル）

`TB710FU-full-tree.diff` の `diff --git` を全数列挙し、`+/-` 行数を実測したもの。
「上流化」列の判定は本レポートの評価。

### 5.1 分類サマリ

| 分類 | 本数 | 代表（+行数） |
|---|---|---|
| A. 表示（msm/DPU/DSI/PHY/GPU） | 6 | `dsi_host.c` +308、`dsi_phy.c` +102、`dsi_manager.c` +16/−14、`dpu_encoder_phys_vid.c` +12 |
| B. パネル/バックライト | 4 | `panel-novatek-nt36523.c` +460、`sy7758.c` +77、`sy7758.yaml` +8 |
| C. タッチ | 2 | Kconfig/Makefile のみ（本体は新規ディレクトリ） |
| D. WiFi/BT/MHI | 17 | `ath12k/core.c` +141、`mhi/pm.c` +137、`ath12k/mac.c` +133、`pwrseq-qcom-wcn.c` +12 |
| E. オーディオ | 8 | `audioreach.c` +418、`sc8280xp.c` +17、`q6apm.c` +13 |
| F. 起動計装（no-UART） | 6 | `init/main.c` **+1,165**、`setup.c` +78、`mmu.c`、`pi/map_kernel.c`、`panic.c`、`simplefb.c` |
| G/H. ボード・その他 | 6 | dtb Makefile 1 行、`phy-snps-eusb2.c` +16、`mac80211/rx.c` +1（空白のみ） |

### 5.2 ファイル別（+ 行数の多い順）

| ファイル | hunks | +/− | 何をしたか | 上流化 |
|---|---|---|---|---|
| `init/main.c` | 14 | +1,165/−1 | **パネルコンソール（`tbfb`）・黒匣 2 段・生存ゲージ・initcall 進捗バー・boot ladder・`tb,autoreboot`・`tb,icc-keepalive`** | ✗（絶対不可） |
| `panel-novatek-nt36523.c` | 10 | +460/−9 | DSC 対応、`regulator_bulk`、`avdd-en` 配列、TB710FU desc（10 bpc/DSC1.2）、TE 計測、PPS 位置変更 | △（設計は参考、そのままは無理） |
| `sound/soc/qcom/qdsp6/audioreach.c` | 7 | +418/−6 | TDM 4ch / 32bit / モジュール token 拡張 | △ |
| `drivers/gpu/drm/msm/dsi/dsi_host.c` | 10 | +308/−12 | **ctrl fixup 12 reg + 10 秒 heartbeat + ABL レジスタダンプ + 診断** | △（fixup のみ、要 DT 化） |
| `drivers/net/wireless/ath/ath12k/core.c` | 6 | +141/−0 | **MSI 死の代替: CE/DP を 20 ms 間隔でポーリング**、専用 WQ、統計 | ✗（ハック） |
| `drivers/bus/mhi/host/pm.c` | 3 | +137/−8 | **MSI バイパス（kthread で event ring を叩く）**、stale DISABLE 破棄 | ✗ |
| `ath12k/mac.c` | 4 | +133/−1 | FW の STA power-save を強制 OFF、RX BA を拒否（`tb710fu_rx_ampdu`） | △（PS は妥当） |
| `dsi_phy.c` | 3 | +102/−2 | **PHY vendor レジスタ表を物理アドレスで直書き** | ✗（要 SoC データ化） |
| `arch/arm64/kernel/setup.c` | 6 | +78/−1 | `tb_mark` 各所 + `/memory` をパネルに描く + **`cpu_uninstall_idmap()` を削除** | ✗ |
| `sy7758.c` | 7 | +77/−15 | **follower 対応（2 チップで 1 バックライト）**、PS_MODE 0、enable-gpio 任意化 | ○（良質） |
| `ath12k/htc.c` | 2 | +43/−3 | WMI 待ちで CE 環をポーリング（mutex で直列化） | ✗ |
| `dsi_phy_7nm.c` | 2 | +36/−1 | **vendor DPHY timing 10 個を無条件上書き**、rescode 0x3d | △（SoC データ化） |
| `mhi/host/boot.c` | 1 | +25/−2 | PBL→SBL のリンク断で READY 待ちを 4 回リトライ | △（妥当だが雑） |
| `soc-pcm.c` | 5 | +23/−6 | **`dev_err("TBPROBE:...")` を足しただけ**（デバッグ print） | ✗（ノイズ） |
| `arch/arm64/kernel/pi/map_kernel.c` | 2 | +21/−1 | early idmap に **framebuffer の 32 MiB を追加** | ✗ |
| `ath12k/wmi.c` | 3 | +19/−7 | WMI 送信を「リトライ + CE ポーリング + 短 sleep」に | ✗ |
| `sc8280xp.c` | 2 | +17/−1 | `SECONDARY_TDM_RX_0` を DSP_B/IB_NF、4ch/S32 に固定 | △（DT で表現すべき） |
| `phy-snps-eusb2.c` | 3 | +16/−1 | clock 名 `ref_clk*` を許容、compatible `qcom,usb-snps-eusb2-phy` 追加 | ✗（ベンダー DT 用） |
| `dsi_manager.c` | 5 | +16/−14 | **同期トリガを DSI_1→DSI_0 に反転** | △（要議論） |
| `ath12k/wifi7/dp_tx.c` | 1 | +13/−0 | HW crypto の `encrypt_type` を ext desc に設定 | ○（バグ修正） |
| `dp_rx.c` | 2 | +12/−2 | CCMP IV 剥離の通知、HW dedup を主張しない | ○（バグ修正） |
| `dpu_encoder_phys_vid.c` | 2 | +12/−6 | **DSC 圧縮幅の切り上げ** | ◎（そのまま出せる） |
| `pwrseq-qcom-wcn.c` | 1 | +12/−0 | WLAN_EN を**いったん 0 にして 100 ms 待つ**（XBL が EDL 放置するため） | ○ |
| `mmu.c` | 1 | +8/−0 | `tb_mark` 4 個 | ✗ |
| `panic.c` | 1 | +8/−0 | `tb_mark` 1 個 | ✗ |
| `sy7758.yaml` | 1 | +8/−0 | **`silergy,follower` プロパティ追加** | ◎ |
| `simplefb.c` | 2 | +7/−0 | `tb_mark` 2 個 | ✗ |
| `q6apm.c` | 2 | +13/−1 | MFC/DATA_LOGGING を 4ch/S32 に upmix | △ |
| `ath12k/wifi7/hal.c` / `hal.h` | 1/1 | +7/−1 / +2/−1 | HAL の ring 設定 | △ |
| `ath12k/qmi.c` | 1 | +5/−1 | FW ログ（WMI_DIAG）を止める（HTC credit 枯渇対策） | ○ |
| `ath12k/htc.h` | 1 | +4/−0 | 宣言追加 | — |
| `ath12k/hal.c` / `hal.h` | 1/2 | +3/−2 / +4/−2 | HAL | — |
| `ath12k/core.h` | 1 | +3/−0 | `tb710fu_ce_poll_on` 等 | — |
| `ath12k/ce.c` / `dp_htt.c` / `qmi.c` | — | +2/−1 等 | 細部 | — |
| `a6xx_catalog.c` | 1 | +1/−3 | **IFPC quirk を外す** | △ |
| `net/mac80211/rx.c` | 1 | **+1/−0** | **空行を 1 行足しただけ** | ✗（ノイズ） |
| `arch/.../qcom/Makefile` | 1 | +1/−1 | `dtb-$(CONFIG_ARCH_QCOM) += sm8650-lenovo-tb710fu.dtb` | ○ |
| `panel/Kconfig` | 2 | +21/−2 | **2 つの新 Kconfig**（`..._NT36532_WQHD` と `..._NT36532_WQHD_DUAL_DSI`）+ 既存説明の再インデント | △ |
| `panel/Makefile` | 2 | +2/−0 | 2 つの obj 追加 | △ |
| `touchscreen/Kconfig` / `Makefile` | 1/1 | +3/−0 / +1/−0 | `source .../NT36XXX_SPI/Kconfig`、`obj-... += NT36XXX_SPI/` | ○ |
| `codecs/Kconfig` / `Makefile` | 1/2 | +9/−0 / +20/−0 | `SND_SOC_AW882XX` + `CFLAGS_*-DDEBUG` **8 行** | △（DEBUG は外す） |
| `arch/arm64/boot/dts/qcom/Makefile` | 1 | +1/−1 | 上と同義（重複計上） | — |
| `q6apm-lpass-dais.c` | 1 | +1/−0 | `dev_info` 1 行 | ✗ |
| `audioreach.h` | 1 | +1/−0 | `#define MODULE_ID_TDM_SINK 0x0700100E` | △ |
| `topology.c` | 1 | +7/−0 | TDM_SINK を audio_if loader に回す | △ |

### 5.3 上流化の現実的な候補（優先順）

1. **`sy7758`: `silergy,follower` 対応**（binding + driver、合わせて 85 行）
   — 既存の mainline ドライバへの純粋な機能追加。2 チップ構成のパネルは他にもある。
2. **DPU の DSC 幅 ceil 修正**（12 行）— 明らかな丸めバグ。`Fixes:` タグ付きで出せる。
3. **`pwrseq-qcom-wcn`: WLAN_EN のリセットエッジ**（12 行）— 「XBL が EDL で放置する」は
   WCN7850 一般に起こり得る。ただし 100 ms 固定は要相談。
4. **ath12k の `dp_tx.c` encrypt_type / `dp_rx.c` IV 通知**は個別のバグ修正として筋が良い。
5. **`mhi/boot.c` の READY リトライ** — 汎用化すれば受け入れ余地あり。

### 5.4 上流化できない／すべきでないもの

- **F 分類（6 ファイル、+1,287 行）は全部 bring-up 計装**。`init/main.c` の +1,165 行は
  「UART が無い基板で目視デバッグするための自前コンソール + 黒匣 + ゲージ」で、
  `cpu_uninstall_idmap()` の削除（投機的フェッチの危険を承知で idmap を残す）まで含む。
  **これを入れたカーネルを配布すると、他の ARM64 機で安全性の前提が崩れる**。
- **`dsi_host.c` / `dsi_phy.c` の vendor レジスタ直書き**は、`ioremap(物理アドレス)` +
  アドレス一致で分岐という構造。上流では (a) SoC ごとの `dsi_phy_cfg` 拡張、
  (b) DT の `qcom,phy-timings` 等の正式バインディング、のどちらかにする必要がある。
- **`ath12k` の MSI ポーリング**は「MSI が来ない」という**プラットフォーム側の異常**を
  ドライバで吸収している。原因（PCIe MSI ケーパビリティ／GIC ITS／`msi-parent`）を
  DT 側で直すのが本筋。実際 `README.md` も「WiFi は遅く、落ちる」と認めている。
- **`mac80211/rx.c` の空行 1 行**は明らかなノイズ。diff の hygiene として落とすべき。

---

## 6. `kernel/config` の要点（325,921 B）

`# Linux/arm64 7.2.0 Kernel Configuration`、`CONFIG_CC_VERSION_TEXT` は gcc 15.2.0。
主要項目だけ抜く（`=y` は内蔵、`=m` は模块）。

### 6.1 表示・GPU

| 項目 | 値 | 意味 |
|---|---|---|
| `CONFIG_DRM=y` / `DRM_MIPI_DSI=y` / `DRM_MSM=y` | y | msm は内蔵 |
| `DRM_MSM_DSI=y` / `DSI_7NM_PHY=y` | y | sm8650 の DSI は 7nm PHY |
| `DRM_MSM_DPU=y` / `DP=y` / `HDMI=y` | y | DPU 有効（DP は DTS で disabled） |
| **`DRM_PANEL_NOVATEK_NT36532_WQHD`** | **not set** | 世代 A はビルドされない |
| **`DRM_PANEL_NT36532_WQHD_DUAL_DSI`** | **y** | **世代 B が本命** |
| `DRM_PANEL_NOVATEK_NT36523` | **y** | 上流ドライバ + TB710FU desc（未使用 compatible） |
| `REGULATOR_AW37503` | y | **mainline ドライバ**（ベンダー `aw3750x.c` ではない） |
| `BACKLIGHT_SY7758` | y | 2 チップ対応パッチ込み |
| `DRM_MSM_KMS_FBDEV=y` / `FB_SIMPLE=y` / `FRAMEBUFFER_CONSOLE=y` | y | fbcon 経由で early console |
| `DRM_FBDEV_EMULATION=y` | y | — |

### 6.2 起動・デバッグ

```
CONFIG_CMDLINE="console=tbfb console=tty0 console=ttyGS0 loglevel=8 nokaslr \
 clk_ignore_unused pd_ignore_unused panic=10 softlockup_panic=1 hung_task_panic=1 \
 apparmor=1 security=apparmor"
CONFIG_CMDLINE_FORCE=y
CONFIG_EXTRA_FIRMWARE=""
CONFIG_PANIC_TIMEOUT=0
```

- **`CMDLINE_FORCE=y`** = ブートローダの cmdline を**無視**する。流用時は最初に外すこと
  （`console=tbfb` は自前コンソールのデバイス名で、素のカーネルには存在しない）。
- **`CONFIG_EXTRA_FIRMWARE=""`** — `firmware/README.md` の「Image.gz に GPU ファーム内蔵」は
  **この config と矛盾**。実際は `/lib/firmware` から読む（`firmware/` に gen70900_* が入っている）。
- `nokaslr`, `clk_ignore_unused`, `pd_ignore_unused` は「ABL が付けた電源/クロックを落とさない」
  ためのもの。DPU/DSI 点灯と直結（`tb_icc_keepalive` の話も同根）。
- `panic=10 softlockup_panic=1 hung_task_panic=1` は**無人リブート前提**の運用。

### 6.3 周辺

| 項目 | 値 / 意味 |
|---|---|
| `ATH12K=m`（`ATH12K_DEBUG=y`） | WiFi は**モジュール**（落ちるので on-demand 読み込み） |
| `QRTR=m` + `QRTR_MHI=m` | WCN7850 は **MHI 経由の QRTR** |
| `BT=m`, `BT_QCA=m`, `BT_HCIUART_QCA=y` | BT は `hci_uart` + QCA |
| `POWER_SEQUENCING_QCOM_WCN=m` | WCN7850 の電源时序（パッチ対象） |
| `USB_DWC3=y`, `USB_DWC3_DUAL_ROLE=y` | DRD |
| `TYPEC=y`, `TYPEC_UCSI=y`, `TYPEC_MUX_WCD939X_USBSS=y` | pmic-glink/UCSI + SBU mux |
| `SCSI_UFS_QCOM=y`, `PHY_QCOM_QMP_UFS=y`, `PHY_QCOM_EUSB2_REPEATER=y` | UFS / eUSB2 |
| `SND=m`, `SND_SOC_QCOM=m`, `SND_SOC_SC8280XP=m`, `QDSP6_*=m` | 音声は全部モジュール |
| `TOUCHSCREEN_NT36XXX_SPI=m` / `INPUT_AW86927=m` | ベンダータッチ / ハプティクス（**DTS にノード無し**） |
| `PSTORE=y`, `PSTORE_RAM/CONSOLE/PMSG=y` | ramoops 前提 |

**設計思想**: 表示（DRM/DSI/GPU/パネル/バックライト/regulator）は**全部 `=y` で内蔵**、
WiFi/BT/音声/タッチは**モジュール**。「画面が出ないと何も分からない」基板なので、
表示だけは initramfs 前から動く必要がある、という判断。

## 7. U-Boot 関連

### 7.1 系譜

`README.md` より: **DanDrewCJ / u-boot-13r** 系に `uart14fix` 変種（BT UART を有効のまま残す）と
`linboot` ブート契約を足したもの。`uboot/config` の実測:

```
CONFIG_DEFAULT_DEVICE_TREE="qcom/sm8650-lenovo-tb710fu"
CONFIG_OF_UPSTREAM=y / CONFIG_OF_UPSTREAM_VENDOR="qcom"
CONFIG_OF_LIST="qcom/sm8650-lenovo-tb710fu"
CONFIG_BOOTSTD=y / BOOTSTD_FULL=y / BOOTSTD_BOOTCOMMAND=y / BOOTSTD_MENU=y
CONFIG_FASTBOOT=y / FASTBOOT_FLASH_MMC=y / FASTBOOT_MMC_USER_NAME="mmc0"
CONFIG_VIDEO=y / VIDEO_SIMPLE=y / VIDEO_FONT_8X16=y / VIDEO_LOGO=y / VIDEO_ANSI=y
CONFIG_SYS_CONFIG_NAME="qcom" / CONFIG_SYS_VENDOR="qualcomm"
```

注目: **U-Boot 自身も `sm8650-lenovo-tb710fu.dts` を必要とする**（`OF_UPSTREAM` なので
u-boot の `dts/upstream/src/arm64/qcom/` 配下）。しかし**その U-Boot 用 DTS はリポジトリに入っていない**
（`uboot/u-boot-13r-src-20261006-fbreg.tar.gz` 78 MB の中だけ）。→ §10。

### 7.2 `linboot` ブート契約（`tools/patch-uboot-linboot.py` の docstring が仕様書）

`sda` を再分区し、`linboot`（1 GiB）/`linsys`（128 GiB）/`userdata`（85.71 GiB）にした上で、
`memboot` の読み先を `recovery_a/b` から `linboot` に切り替える。レイアウト:

| オフセット | 内容 |
|---|---|
| `0x0000000` | `Image.gz`（**16 MiB にゼロ埋め**） |
| `0x1000000` | `TBIRD` ヘッダ + initramfs（2 MiB 窓） |
| `0x1800000` | DTB（`0x22000` にゼロ埋め、U-Boot の読み窓は 160 KiB） |

パッチは `common/board_r.c` の 5 箇所（パーティション名 2、DTB 読みオフセット `+0x1800` ブロック、コメント 2）。
**「ABL を書き換えない」**という 7 月の教訓と両立させるため、`boot_b` スロットに U-Boot を置き、
その U-Boot が `linboot` から読む、という多段構成にしている。

### 7.3 DTB のバイトスワップバグ（このリポジトリ最大の「実バグ発見」）

`tools/patch-uboot-fbreg.py` と `tools/fix-dtb-fb-reserve.py` が同じ根因を 2 方向から直している。
U-Boot の `common/board_r.c` は起動のたびに `/reserved-memory/framebuffer@d5100000` を足すが:

```c
u32 reg[4] = { 0, 0xd5100000, 0, 0x1900000 };
fdt_setprop(fdt, fn, "reg", reg, sizeof(reg));   /* LE のバイト列をそのままコピー */
fdt_setprop_empty(fdt, fn, "no-map");            /* 線形マップから外す */
```

DTB のセルは**ビッグエンディアン**なので `0xd5100000` は `0x000010d5`、`0x01900000` は `0x00009001` に化ける。
カーネルは **`0x10d5` に 36,865 B** を予約し、本当の 25 MiB は**1 バイトも予約しない**。
ログの `framebuffer at 0x1045, 0x9001 bytes` がその証拠。

帰結が**静かな大ファイル破損**: 25 MiB + 黒匣 2 MiB がページアロケータに渡り、`tb_mark`/`tbfb`/ゲージが
そこへ描く。`/proc/self/pagemap` で物理アドレスを逆引きし「自分のページにピクセル値が現れる」まで
実測した、と `README.md` にある（4 GiB 書き込みの md5 が cache と disk で不一致 → 修正後 0 bad block）。

**修正は 2 段構え**: ①`fix-dtb-fb-reserve.py` = 既存 DTB の外科手術（reg を正しい値に、`no-map` 削除、
黒匣 A/B 追加）。「ツリーの DTS は再建版で実機 DTB と違うので、再コンパイルすると色々落ちる」と明記。
②`patch-uboot-fbreg.py` = 原因側（`cpu_to_fdt32()` を挟み、`no-map` をやめ、黒匣も追加）。
DTB 側で宣言しておけば U-Boot は「ノードが無い時だけ」足すので二重に安全。

> **手元への含意**: 手元 DTS の `framebuffer@d5100000` は `simple-framebuffer` で
> `reg = <0 0xd5100000 0 0x186a000>`（25.6 MB、可視領域ちょうど）。U-Boot のバグを踏む経路
> （`OF_BOARD`/`memboot`）を使うなら、この reg と `no-map` の有無を**実機 `/proc/iomem` で確認**すること。
> サイズは `0x1900000`（25 MiB）に揃えるのが安全。

### 7.4 その他の U-Boot パッチ群（66 本の内訳）

| 系統 | 本数 | 内容 |
|---|---|---|
| `memboot` 系 | 15 | 読み先・オフセット・canary・`boot_args` 検査。`memboot14` の docstring は「gunzip 後の値を読んでいて測定が無効だった」という**測定バグの自己申告**まで含む |
| `diag` 系 | 22 | パネル上に診断を出す（3x フォント、hex、FNV ハッシュ） |
| `fbprogress`/`simplefb`/`nofb` | 3 | splash 上の進捗、`simple-framebuffer` を**足さない**（足すと 3 秒で死ぬ） |
| `fastgunzip` | 2 | MMU/キャッシュ off のまま 15 MiB を伸長する停止を、最小のキャッシュ窓で短縮 |
| `quiet_boot` | 1 | 「写真に撮れるように」という診断 overhead（毎回 50 行 × 3x 描画）を削る |
| `uart14` | 1 | `qcom,geni-uart` 一括 disable から **uart14 を除外**（BT 用） |
| `wdt`/`reset`/`probe`/`listpart` 等 | 22 | 実機探針 |

**読み方**: 66 本は「成果」ではなく「ログ」。ただし `memboot14` と `fastgunzip` の docstring は
**U-Boot が EL1 / MMU off / キャッシュ off で動いている**（`SCTLR_EL1=0x30d00988`）という
実測事実を書いていて、他機種でも価値がある。

## 8. ファーム / rootfs の中身

### 8.1 ファーム 29 ファイル（`firmware/MD5SUMS` + `README.md`）

| 用途 | パス（`lib/firmware/` 配下） | サイズ | MD5 |
|---|---|---|---|
| GPU | `qcom/sm8650/xiaoxin/gt/gen70900_{zap.mbn,sqe.fw,aqe.fw}` | 12,088 / 85,364 / 33,176 | `ee7681af` / `5db88197` / `c09717d8` |
| GPU | `.../gmu_gen70900.bin` | 78,588 | `be6925bd` |
| ADSP | `.../adsp.mbn` + `adsp_dtb.mbn` | 34,793,816 / 65,336 | `a0686c2b` / `4b2480da` |
| CDSP | `.../cdsp.mbn` + `cdsp_dtb.mbn` | 5,951,912 / 36,664 | `3354368b` / `b55da59b` |
| VPU | `.../vpu33_4v.mbn` | 2,339,528 | `7cc7775c` |
| 電池 | `.../battmgr.jsn` | ~0.5 K | `0d755b18` |
| WiFi | `ath12k/WCN7850/hw2.0/amss.bin`（**stock 6.0 M が現用**） | 6,090,816 | `ee2f1a64` |
| WiFi | `.../board-2.bin`（BDF） | 2,253,964 | `4b0cb241` |
| WiFi | `.../m3.bin` | 299,660 | `88c1590d` |
| WiFi 代替 | `amss.bin.community` / `board-2.bin.community` / `m3.bin.community` | 7.4 M / 113 K / 300 K | `81f39ee4` / `d0e2bd6f` / `93bb73f7` |
| BT | `qca/hmtbtfw20.tlv` + `qca/hmtnv20.bin` | 274,128 / 9,592 | `bcaca7b2` / `c0470137` |
| タッチ | `novatek/novatek_nt36532_fw.bin` | 245,760 | `bca72e40` |
| 音声 | `aw882xx_acf.bin` = `awinic/aw88461_tb710fu.bin`（**同一バイト**） | 3,504 | `7ba6173f` |
| 音声 | `qcom/sm8650/Lenovo-TB710FU-tplg.bin`（**カーネルが探すパス**） | 17,260 | `97f9ae34` |
| 音声 | `Lenovo-TB710FU-tplg.bin`（重複）/ `tplg/...`（**旧版**） | 17,260 | `97f9ae34` / `ef028921` |

**注目点**: ①`amss.bin` が stock と community の 2 種で、出荷は **stock**。
②`aw882xx_acf.bin` と `awinic/aw88461_tb710fu.bin` は**完全同一**。
③tplg が 3 パスに重複し `tplg/` だけ旧版（カーネルは `qcom/sm8650/` を見る）。
④**`aw88461` という型番**がファーム名に出る。
⑤GPU ファームが無いと**パネルが黒いまま**（README）で、DTS の `&gpu { zap-shader { ... } }` と対。

### 8.2 `board/board-root.tgz`（41.8 MB）と `stage-overrides/`

`README-board-root.md` の目録: **ファーム 29** + **モジュール 30** + **設定/サービス 51** = 110 ファイル。

- **モジュール 30**（`lib/modules/7.2.0-gcf72cbb39da8-dirty/`）: `nvt_36xxx.ko`(728 K)、
  `ath12k.ko`(4.1 M) + `ath12k_wifi7.ko`(1.4 M)、`mac80211.ko`(5.9 M)、`mhi.ko`(477 K)、
  `pwrseq-qcom-wcn.ko`、`qcom_battmgr.ko`、`apr.ko`、`snd-soc-aw882xx.ko`(1.0 M)、
  `snd-soc-sc8280xp.ko`、`qdsp6/*.ko` 15 本
- **設定/サービス**: `modprobe.d/ath12k-override.conf`（**BDF のエントリ名を強制**）、
  `cfg80211-regdom.conf`（`ieee80211_regdom=CN`）、systemd 12 本（`tb-wifi`, `tb-touch-rebind`,
  `tb-panel-cycle`, `tb-audio-init`, `tb-console-quiet`, `tb-freeze-watch` …）、`tb-*` 25 本、ALSA UCM
- **`stage-overrides/`（公開用に無害化した 6 ファイル）**: `hostname`、`tb-firstboot.service`、
  `tb-firstboot.sh`（machine-id / ssh host key の再生成、空の WiFi 資格情報の作成）、
  `tb-wifi-credentials.conf`（**テンプレートのみ**）、`wpa_supplicant-tb.conf`、
  `tb-wifi-up.sh`（`wpa_supplicant` + **`busybox udhcpc -B`**。学内 DHCP が unicast で返すため）

**「公開イメージから個体情報を抜く」設計が実装されている**（machine-id / ssh host key / WiFi 資格情報）。
流用時にそのまま真似るべき作法。

### 8.3 rootfs

- `tb710fu-rootfs-20261006.tar.zst` = **2,043,329,593 B（1.90 GiB）**、sha256 `a1325d30…`、
  md5 `43ba9352…`、**75,175 ファイル**。
- 中身は「Ubuntu 26.04.1 LTS + Plasma 6」を squashfs 下层 + ext4 upper の overlay で運用していたもの。
  2026-10-05 以降は `linsys` を**真の ext4 ルートとして直掛け**する方式に移行
  （`tools/patch-init-linsys.py` が initramfs の init を 7 箇所編集）。
- 検証: `scripts/verify-rootfs.sh` が「ダウンロード（sha256 + zstd -t + tar -l）」と
  「展開後（マニフェスト全 75,175 ファイルの md5）」の 2 モードを持つ。
- 注意: `snap`/`flatpak` は **`CLONE_NEWUSER` が EPERM** で不可（`README.md`）。

---

## 9. 手元 DTS への具体的な取り込み手順

前提: 手元は `sm8650-lenovo-topaz.dts`（998 行）。以下は**コピーする順序**と**そのまま貼れるブロック**。

### 9.1 足すべき差分トップ 10（優先順）

| # | やること | 根拠 | 効果 |
|---|---|---|---|
| 1 | **`&tlmm { /delete-property/ wakeup-parent; }`** | DTS `#L16-L25`、レジスタダンプ付き | タッチ IRQ が 0 回 → 配送される |
| 2 | **タッチノードを repo 形式に書き換え**（`novatek-reset-gpios` / `novatek,irq-gpio` / `firmware-name`、**pinctrl 削除**） | DTS `#L823-L853`、`#L1035-L1041` | probe の `-EPROBE_DEFER` 死を回避 |
| 3 | **`&gpi_dma1`（+`&gpi_dma2`）と `&qupv3_id_1` を okay** | DTS `#L642-L652`、`spi4` の `dmas` | spi4 の DMA が取れず probe 失敗するのを回避 |
| 4 | **`vreg_l14b` を always-on（3.2 V）** | DTS `#L406-L423` | タッチ die が無給電 → SPI 全 0x00 を回避 |
| 5 | **ramoops に `mem-type = <0x00>`** | DTS `#L184-L200`（理由コメント付き） | ハードリセットで pstore が残る |
| 6 | **`&gpu` okay + zap ファーム**、**`&mdss`/`&mdss_dsi0`/`&mdss_dsi1`/phys/panel/backlight/bias** | DTS `#L716-L808` | 画面が出る（ただし §3.3 の msm パッチが前提） |
| 7 | **`&mdss_dp0` を disabled** | DTS `#L810-L821`（理由: component 不足で card0 が出ない） | 黒画面の罠を回避 |
| 8 | **`wcn7850-pmu` + `&pcieport0 wifi@0` の 9 supply + `&uart14` BT** | DTS `#L233-L293`, `#L933-L948`, `#L1156-L1177` | WiFi/BT の電源时序と給電 |
| 9 | **panel 給電レールの読み替え**（l12b を 1.89–1.91 V に） | DTS `#L386-L394` vs 手元 1.80 V | パネル I/O 電圧を仕様に合わせる |
| 10 | **`gpio-keys`（vol-up/hall）+ `&pon_resin` + `&pm8550_pwm`** | DTS `#L94-L118`, `#L961-L969`, `#L1087-L1114` | キー/ふた/LED が使える |

（次点: オーディオ一式 `wcd939x`/`swr1`/`swr2`/`i2c3 wcd_usbss`、`aw37503` バイアス、`sy7758` 2 チップ。）

### 9.2 そのまま貼れるブロック

**(1) TLMM の PDC 回避**（ファイル冒頭、`/dts-v1/` の後）

```dts
/* TB710FU: GPIO162 (touch INT) sits in sm8650_pdc_map; with wakeup-parent
 * set, pinctrl marks it skip_wake_irqs and never programs tlmm INTR
 * (en=0/raw=0/det=0/tgt=7).  Classic tlmm path (GIC SPI 208) works. */
&tlmm { /delete-property/ wakeup-parent; };
```

**(2) タッチ（手元の `touchscreen@0` を**置換**）**

```dts
&spi4 {
	status = "okay";
	touchscreen@0 {
		compatible = "novatek,NVT-ts-spi";
		reg = <0>;
		spi-max-frequency = <9600000>;
		/* ドライバは fwnode_gpiod_get_index(np, "novatek-reset", 0)
		 * で解決する。標準の reset-gpios では取れない。 */
		novatek-reset-gpios = <&tlmm 161 GPIO_ACTIVE_HIGH>;
		/* phandle + flags を of_parse_phandle_with_args で読む。
		 * 標準の interrupts は見ない。 */
		novatek,irq-gpio = <&tlmm 162 0x2001>;
		panel = <&display_panel>;
		firmware-name = "novatek/novatek_nt36532_fw.bin";
	};
};
```

**同時に消すもの**: `ts_active` / `ts_suspend` の pinctrl 定義と、ノード内の
`pinctrl-0/1`・`pinctrl-names`・`reset-gpios`・`interrupts`・`interrupt-parent`
（DTS コメント `#L1035-L1041` が「pinctrl を当てると probe が中断する」と明記）。

**(3) DMA/QUP**

```dts
&qupv3_id_0 { status = "okay"; };
&qupv3_id_1 { status = "okay"; };
&gpi_dma1   { status = "okay"; };   /* spi4 の dmas が参照 */
&gpi_dma2   { status = "okay"; };   /* i2c6 (bias/backlight) 用 */
```

**(4) タッチ VDD と ramoops**

```dts
&apps_rsc {
	regulators-0 {
		vreg_l14b_3p2: ldo14 {
			regulator-name = "vreg_l14b_3p2";
			regulator-min-microvolt = <3200000>;
			regulator-max-microvolt = <3200000>;
			regulator-always-on;   /* ← 追加。これが無いと touch が死ぬ */
			regulator-initial-mode = <RPMH_REGULATOR_MODE_HPM>;
		};
	};
};
&{/reserved-memory} {
	ramoops@ac300000 {
		compatible = "ramoops";
		reg = <0x00 0xac300000 0x00 0x100000>;
		record-size  = <0x40000>;
		console-size = <0x40000>;
		pmsg-size    = <0x80000>;
		ecc-size     = <0x10>;
		mem-type     = <0x00>;   /* 0=WCOMBINE。2(NORMAL) だと硬复位で消える */
	};
};
```

**(5) 表示スタック（最小形）**

```dts
&mdss { status = "okay"; };
&mdss_dsi0 {
	status = "okay";
	qcom,master-dsi;
	qcom,dual-dsi-mode;
	qcom,sync-dual-dsi;
	vdda-supply = <&vreg_l3i_1p2>;
	display_panel: panel@0 {
		compatible = "lenovo,nt36532-wqhd";
		reg = <0>;
		pinctrl-names = "default", "sleep";
		pinctrl-0 = <&disp0_reset_n_active>, <&mdp_vsync_active>;
		pinctrl-1 = <&disp0_reset_n_suspend>, <&mdp_vsync_suspend>;
		vddio-supply = <&vreg_l12b_1p9>;   /* 手元 l12b を 1.9V に */
		vci-supply   = <&vreg_l13b_3p0>;
		vdd-supply   = <&vreg_l11b_1p2>;
		avdd-supply  = <&aw37504_avdd>;
		avee-supply  = <&aw37504_avee>;
		reset-gpios = <&tlmm 133 GPIO_ACTIVE_LOW>;
		backlight   = <&backlight>;
		ports {
			#address-cells = <1>;
			#size-cells = <0>;
			port@0 { reg = <0>; panel0_in_0: endpoint { remote-endpoint = <&mdss_dsi0_out>; }; };
			port@1 { reg = <1>; panel0_in_1: endpoint { remote-endpoint = <&mdss_dsi1_out>; }; };
		};
	};
};
&mdss_dsi0_out { remote-endpoint = <&panel0_in_0>; data-lanes = <0 1 2 3>; };
&mdss_dsi0_phy { vdds-supply = <&vreg_l1i_0p88>; status = "okay"; };
&mdss_dsi1 {
	vdda-supply = <&vreg_l3i_1p2>;
	qcom,dual-dsi-mode;
	qcom,sync-dual-dsi;
	assigned-clock-parents = <&mdss_dsi0_phy DSI_BYTE_PLL_CLK>,
				 <&mdss_dsi0_phy DSI_PIXEL_PLL_CLK>;
	status = "okay";
};
&mdss_dsi1_out { remote-endpoint = <&panel0_in_1>; data-lanes = <0 1 2 3>; };
&mdss_dsi1_phy { vdds-supply = <&vreg_l1i_0p88>; status = "okay"; };
&mdss_dp0 { status = "disabled"; };   /* これを忘れると card0 が出ない */
&gpu {
	status = "okay";
	zap-shader { firmware-name = "qcom/sm8650/xiaoxin/gt/gen70900_zap.mbn"; };
};
```

**(6) バイアスとバックライト**

```dts
&i2c6 {
	status = "okay";
	aw37504: regulator@3e {
		compatible = "awinic,aw37503";   /* mainline ドライバで動く */
		reg = <0x3e>;
		pinctrl-0 = <&panel_pwr_active>;
		pinctrl-1 = <&panel_pwr_sleep>;
		pinctrl-names = "default", "sleep";
		aw37504_avdd: outp {
			regulator-name = "panel-avdd";
			regulator-min-microvolt = <5800000>;
			regulator-max-microvolt = <5800000>;
			enable-gpios = <&tlmm 90 GPIO_ACTIVE_HIGH>;
		};
		aw37504_avee: outn {
			regulator-name = "panel-avee";
			regulator-min-microvolt = <5800000>;
			regulator-max-microvolt = <5800000>;
			enable-gpios = <&tlmm 91 GPIO_ACTIVE_HIGH>;
		};
	};
	backlight: sy7758@2e {
		compatible = "silergy,sy7758";
		reg = <0x2e>;
		vdd-supply = <&sy7758_vdd>;
	};
};
&i2c2 {
	status = "okay";
	backlight_slave: sy7758@2e {
		compatible = "silergy,sy7758";
		reg = <0x2e>;
		vdd-supply = <&sy7758_vdd>;
		silergy,follower;   /* 2 チップ目。自分では backlight を作らない */
	};
};
```

**(7) WiFi/BT の電源**

```dts
/ {
	wcn7850-pmu {
		compatible = "qcom,wcn7850-pmu";
		pinctrl-names = "default";
		pinctrl-0 = <&wlan_en>, <&bt_default>;
		wlan-enable-gpios = <&tlmm 16 GPIO_ACTIVE_HIGH>;
		bt-enable-gpios   = <&tlmm 17 GPIO_ACTIVE_HIGH>;
		vdd-supply = <&vreg_s4i_0p85>;      /* min 852 mV に上げる */
		vddio-supply = <&vreg_l15b_1p8>;
		vddio1p2-supply = <&vreg_l3c_1p2>;
		vddaon-supply = <&vreg_s2c_0p8>;    /* min 852 mV */
		vdddig-supply = <&vreg_s3c_0p9>;
		vddrfa1p2-supply = <&vreg_s1c_1p2>;
		vddrfa1p8-supply = <&vreg_s6c_1p8>;
		clocks = <&rpmhcc RPMH_RF_CLK1>;
		/* regulators { ldo0..ldo9 } は repo #L252-L292 を丸ごとコピー */
	};
};
&pcie0 {
	wake-gpios  = <&tlmm 96 GPIO_ACTIVE_HIGH>;
	perst-gpios = <&tlmm 94 GPIO_ACTIVE_LOW>;
	pinctrl-0 = <&pcie0_default_state>;
	pinctrl-names = "default";
	status = "okay";
};
&pcieport0 {
	wifi@0 {
		compatible = "pci17cb,1107";
		reg = <0x10000 0x0 0x0 0x0 0x0>;
		vddrfacmn-supply = <&vreg_pmu_rfa_cmn>;
		vddaon-supply    = <&vreg_pmu_aon_0p59>;
		vddwlcx-supply   = <&vreg_pmu_wlcx_0p8>;
		vddwlmx-supply   = <&vreg_pmu_wlmx_0p85>;
		vddrfa0p8-supply = <&vreg_pmu_rfa_0p8>;
		vddrfa1p2-supply = <&vreg_pmu_rfa_1p2>;
		vddrfa1p8-supply = <&vreg_pmu_rfa_1p8>;
		vddpcie0p9-supply = <&vreg_pmu_pcie_0p9>;
		vddpcie1p8-supply = <&vreg_pmu_pcie_1p8>;
	};
};
&uart14 {
	status = "okay";
	bluetooth {
		compatible = "qcom,wcn7850-bt";
		/* local-bd-address は自分の個体の値に置き換える（repo の値は流用しない） */
		vddrfacmn-supply = <&vreg_pmu_rfa_cmn>;
		vddaon-supply    = <&vreg_pmu_aon_0p59>;
		vddwlcx-supply   = <&vreg_pmu_wlcx_0p8>;
		vddwlmx-supply   = <&vreg_pmu_wlmx_0p85>;
		vddrfa0p8-supply = <&vreg_pmu_rfa_0p8>;
		vddrfa1p2-supply = <&vreg_pmu_rfa_1p2>;
		vddrfa1p8-supply = <&vreg_pmu_rfa_1p8>;
		max-speed = <3200000>;
	};
};
```

**(8) 電圧の読み替え（手元の値を書き換える）**

| レール | 手元 | repo | 用途 |
|---|---|---|---|
| `vreg_l12b` | 1.80 V 固定 | **1.89–1.91 V** | パネル vddio |
| `vreg_l13b_3p0` | 3.0 V | 3.0 V | パネル vci（同じ） |
| `vreg_l11b_1p2` | 1.2–1.504 V | 1.2 V 固定 | パネル vdd（同じで可） |
| `vreg_l14b` | 3.2 V | 3.2 V **+ always-on** | タッチ VDD |
| `vreg_s2c` / `vreg_s4i` | dtsi 既定 | **min 852 mV** | WCN7850 起動要件 |

### 9.3 手順（そのまま実行できる順）

1. **退避**: `cp sm8650-lenovo-topaz.dts{,.bak-$(date +%F)}`。
2. **DTS に 9.2 (1)(3)(4) だけ先に入れる**（表示なしでタッチとキーを直す）。実機で
   `dmesg | grep -i nvt` に `chip is not identified` が出なければ前半成功。
3. **パネルドライバをコピー**（`panel-nt36532-wqhd-dual-dsi-dsc.c` のみ）: 配置 → `Makefile` に
   `obj-$(CONFIG_DRM_PANEL_NT36532_WQHD_DUAL_DSI) += panel-nt36532-wqhd-dual-dsi-dsc.o` →
   `Kconfig` 9 行 → `.config` で `=y`。
4. **msm の 5 パッチを当てる**（§3.3 の a〜e）。飛ばすと「パネルは probe するが黒い」か
   「card0 が出ない」になる。順序は a → b → c ×2 → d → e。
5. **DTS に表示ブロック（9.2 (5)(6)）を入れてビルド**。確認順:
   ①`/sys/class/drm/card0` の有無（無ければ component 不足 → `mdss_dp0` を疑う）
   ②`dmesg | grep -i "TBFIXUP\|panel"` ③黒いままなら `diag_work` の heartbeat で `frames=` が増えるか
   （増えれば DSI は流れていてパネル初期化側の問題）。
6. **タッチ再確認**: 画面が出た後に `echo spi0.0 > /sys/bus/spi/drivers/NVT-ts/bind`
   （repo の `tb-touch-rebind.service` と同じ。DSI リセットと SPI probe が競合するため）。

### 9.4 やらない方がいいこと

- **`cpu_uninstall_idmap()` の削除や `init/main.c` のコンソール移植**（§5.4）。デバッグには効くが
  配布カーネルとしては危険。必要なら**計装専用ブランチ**に分離する。
- **`CONFIG_CMDLINE_FORCE=y` のまま流用**（手元の cmdline が無視される）。
- **repo の `local-bd-address` をそのまま使う**（他人の個体の MAC）。
- **`uboot/patches/` の 66 本を一括適用**。`memboot` 系は同じ箇所を何度も書き換える前提で、
  **最新版 1 本だけ**を当てる設計（`patch-uboot-linboot.py` は冪等だが `diag` 系は番号順前提）。
- **`/memory` を実機 FDT の断片のまま残す**（手元の `memory@a0000000` は size 0 エントリを含む）。
  U-Boot 経由なら**ノードごと削除**して任せるのが安全。

## 10. 未取得・要確認

| # | 項目 | 状態 / 理由 |
|---|---|---|
| 1 | `board/board-root.tgz`（41.8 MB）の中身 | **未取得**（指示により DL 禁止）。`README-board-root.md` の目録で推定 |
| 2 | `firmware/tb710fu-firmware-20261005.tar.gz`（36.9 MB） | **未取得**。`MD5SUMS` 29 行 + README で内容確定 |
| 3 | `kernel/Image.gz` / `kernel/dtb/*.bin` | **未取得**（バイナリ）。サイズ・SHA256 のみ |
| 4 | `uboot/u-boot-13r-src-*.tar.gz`（78 MB） | **未取得**。**U-Boot 側の `sm8650-lenovo-tb710fu.dts` はここにしか無い** → U-Boot の DTS 内容は不明 |
| 5 | `release/linboot-*.img`（32 MiB） | **未取得**。initramfs の init 実体もここ（`patch-init-linsys.py` は差分のみ） |
| 6 | **パネルの bpc が 8 か 10 か** | リポジトリ内で矛盾（§3.5）。実機で `modetest`/`drm_info` と階調画像で判定すべき |
| 7 | **`aw882xx` の DTS ノードが repo DTS に無い** | Kconfig help は `awinic,aw882xx_smartpa` ノード前提、`board/hardware.md` も「4×AW882xx」。**公開 DTS は再建版で実機 DTB と違う**と `fix-dtb-fb-reserve.py` が明言 → 実機 DTB（146 KB）にはある可能性が高い【推測】 |
| 8 | **`CONFIG_EXTRA_FIRMWARE=""` と「GPU ファーム内蔵」記述の矛盾** | `firmware/README.md` vs `kernel/config`。どちらが最新か不明 |
| 9 | **`vdd l3g/l3i` の入れ替わり**（qmpphy） | 手元 DTS と repo で逆。実機の回路図が無いと決められない |
| 10 | **`BUILD_LAPIS_TOUCH` の有無** | ソースツリーからは定義されない（§4.5）。出荷 .ko がどうビルドされたか不明 |
| 11 | **PMIC 構成（pm8010 / pmr735d の有無）** | 手元は MTP 由来で include、repo は無し。実機 FDT を見るのが早い |
| 12 | `region_country` / `qcom,board-id` の出所 | ベンダー DTB 由来。実機 `/proc/device-tree` と突き合わせ要 |
| 13 | U-Boot の `CONFIG_BOOTSTD` と `memboot` の関係 | `BOOTSTD_BOOTCOMMAND=y` なのに `memboot` を patched `board_r.c` から呼ぶ構成。どちらが実際の経路か未確認 |
| 14 | `docs/` 10 篇 | **本レポートの対象外**（別エージェント担当） |

---

## 11. 出典一覧

すべて `main` ブランチ、2026-11-01 取得。`R` = `https://github.com/MeteoricmeteorLL/tb710fu-linux/blob/main/`

**概要・ライセンス**
- `README.md` `R`README.md ／ `LICENSE` `R`LICENSE
- ツリー API: https://api.github.com/repos/MeteoricmeteorLL/tb710fu-linux/git/trees/main?recursive=1

**DTS** — `R`kernel/sources/arch/arm64/boot/dts/qcom/sm8650-lenovo-tb710fu.dts
- TLMM PDC 回避 `#L14-L25` / reserved-memory `#L166-L231` / wcn7850-pmu `#L233-L293`
- regulators `#L296-L635` / i2c2・i2c6 `#L664-L714` / GPU `#L716-L728`
- mdss・dsi・panel `#L730-L808` / DP disabled `#L810-L821` / spi4 touch `#L823-L854`
- audio `#L857-L921` / pcie0+wifi `#L923-L955` / tlmm pinctrl `#L971-L1085`
- uart14 BT `#L1156-L1177` / ufs・usb `#L1183-L1248`

**パネル**
- `R`kernel/sources/drivers/gpu/drm/panel/panel-nt36532-wqhd-dual-dsi-dsc.c
- `R`kernel/sources/drivers/gpu/drm/panel/panel-novatek-nt36532-wqhd.c
- `panel-novatek-nt36523.c` の変更は `R`kernel/patches/TB710FU-full-tree.diff

**タッチ**
- `R`kernel/sources/drivers/input/touchscreen/NT36XXX_SPI/nt36xxx.c
- `R`kernel/sources/drivers/input/touchscreen/NT36XXX_SPI/nt36xxx.h
- `R`kernel/sources/drivers/input/touchscreen/NT36XXX_SPI/Makefile

**パッチ・config**
- `R`kernel/patches/TB710FU-base-commit.txt
- `R`kernel/patches/TB710FU-full-tree.diff（178,824 B、49 ファイル）
- `R`kernel/config（325,921 B）

**U-Boot・DTB 修正**
- `R`uboot/config
- `R`tools/fix-dtb-fb-reserve.py ／ `R`tools/patch-uboot-fbreg.py
- `R`tools/patch-uboot-linboot.py ／ `R`tools/patch_uboot_fastgunzip.py
- `R`tools/patch_uboot_uart14.py ／ `R`tools/patch_uboot_quiet_boot.py
- `R`uboot/patches/patch_uboot_memboot14.py

**ファーム・rootfs・ボード**
- `R`firmware/README.md ／ `R`firmware/MD5SUMS
- `R`board/README-board-root.md ／ `R`board/hardware.md
- `R`board/stage-overrides/usr/local/bin/tb-firstboot.sh
- `R`board/stage-overrides/usr/local/bin/tb-wifi-up.sh
- `R`release/SHA256SUMS ／ `R`release/CHECKSUMS.txt ／ `R`scripts/verify-rootfs.sh

**上流側の参照（手元 `/home/ryouta/products/tb710fu-linux/linux`、Linux 7.2.0）**
- `drivers/regulator/aw37503-regulator.c`（`awinic,aw37503`、VPOS=outp / VNEG=outn）
- `include/drm/drm_mipi_dsi.h` の `mipi_dsi_dual_dcs_write_seq_multi()`（7.2 で上流化済み）
- `drivers/gpu/drm/panel/panel-novatek-nt36523.c`（上流に既存、DSC 非対応）
- `arch/arm64/boot/dts/qcom/sm8650.dtsi`（dsi0 `0xae94000` / dsi0_phy `0xae95000` / dsi1 `0xae96000` / dsi1_phy `0xae97000`）
