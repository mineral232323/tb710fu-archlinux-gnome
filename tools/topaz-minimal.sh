#!/usr/bin/env bash
# =============================================================================
# TB710FU (topaz) — mainline カーネル「最小構成」config 生成 + ビルド
#
#  背景（TB710FU-統合ドキュメント.md §14-3 の「次の一手②」）:
#   現行 Image は arm64 defconfig 由来の「全プラットフォーム入り」で 42.4MB。
#   ・他 SoC の pinctrl / PHY / SCSI HBA / USB ホストが大量に入っている
#   ・ABL のコードに "Kernel size is over the limit" がある（実績ある純正は 35MB 前後）
#   ・早期ハングの原因になりうるドライバを減らしたい
#
#  方針:
#   「落とすものは徹底的に落とす。ただし観測チャネルだけはビルドインで死守する」
#
#   観測チャネル（initramfs の init が使うもの）:
#     UFS(SCSI_UFS_QCOM + PHY_QCOM_QMP_UFS) → /dev/sd* (ESP)
#     USB gadget (USB_DWC3_QCOM + configfs + ACM) → /dev/ttyGS0, ホスト側 /dev/ttyACM*
#     VFAT + EFI/MSDOS partition → ESP の /bootlog.txt 書き込み
#     PSTORE_RAM/CONSOLE/PMSG → ramoops
#   ここが =m のままだと initramfs には何もロードされず「UDC 無し」になる。
#   （2026-09-29 に実際そうなっていた: TYPEC/UCSI/QCOM_PMIC_GLINK/QCOM_LLCC が =m）
#
#  使い方:
#    bash topaz-minimal.sh                # config を作って差分レポートまで
#    bash topaz-minimal.sh --build        # config → ビルド → boot.img まで
#    bash topaz-minimal.sh --no-init-patch  # initramfs を触らない（比較用）
#
#  出力:
#    ~/products/tb710fu-linux/linux/build-min/           (config + ビルドツリー)
#    ~/products/tb710fu-linux/uefi/out/topaz-min.img     (Image+DTB, ramdisk 0)
#    ~/products/tb710fu-linux/uefi/out/topaz-min-Image   (非圧縮 Image)
#    ~/products/tb710fu-linux/uefi/out/topaz-min.dtb
# =============================================================================
set -euo pipefail

PROJ="$HOME/products/tb710fu-linux"
KDIR="$PROJ/linux"
REF="$KDIR/build/.config"          # 動いている「全部入り」config（読み取りのみ）
OUT="$KDIR/build-min"              # 最小構成のビルドツリー（REF は壊さない）
UEFIOUT="$PROJ/uefi/out"
DTS_NAME="sm8650-lenovo-topaz"

DO_BUILD=0
DO_INIT_PATCH=1
DO_FB=1        # フレームバッファコンソール（画面にブートメッセージ）
for a in "$@"; do
  case "$a" in
    --build) DO_BUILD=1 ;;
    --no-init-patch) DO_INIT_PATCH=0 ;;
    --no-fb) DO_FB=0 ;;
    -h|--help) sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 1 ;;
  esac
done

BASE_CMDLINE="console=ttyMSM0,115200n8 earlycon keep_bootcon"
if [ "$DO_FB" = 1 ]; then
  # 画面（simple-framebuffer）+ initcall_debug で「どのドライバで死んだか」を出す
  CMDLINE="$BASE_CMDLINE console=tty0 loglevel=7 initcall_debug"
else
  CMDLINE="$BASE_CMDLINE"
fi

say() { printf '\n=== %s ===\n' "$*"; }

[ -f "$REF" ] || { echo "ERROR: 参照 config が無い: $REF" >&2; exit 1; }
[ -x "$KDIR/scripts/config" ] || { echo "ERROR: scripts/config が無い" >&2; exit 1; }

mkdir -p "$OUT"
cp "$REF" "$OUT/.config"
CFG="$OUT/.config"
SC() { "$KDIR/scripts/config" --file "$CFG" "$@"; }

# ---------------------------------------------------------------------------
# 1) initramfs: 「コンソールが無いと init が exit → パニック → watchdog リセット」
#    で 5 秒で観測窓が閉じるのを防ぐ。
#    （カーネル側の CONFIG_PANIC_TIMEOUT は 0 なので、自発的には再起動しない。
#      観測された「3〜5秒で fastboot」は watchdog によるリセットと考えるのが自然。）
# ---------------------------------------------------------------------------
if [ "$DO_INIT_PATCH" = 1 ]; then
  say "initramfs の init を観測向けに修正"
  INIT="$PROJ/initramfs/init"
  [ -f "$INIT" ] || { echo "ERROR: $INIT が無い" >&2; exit 1; }
  if [ ! -f "$INIT.orig" ]; then
    cp "$INIT" "$INIT.orig"
    echo "backup: $INIT.orig"
  fi
  python3 - "$INIT" <<'PY'
import sys, re
p = sys.argv[1]
s = open(p, encoding='utf-8').read()

TAIL_OLD = """cat <<'EOM' > /dev/console 2>/dev/null
==================================================
 TB710FU mainline: initramfs reached. shell on UART.
 bootlog: ESP:/bootlog.txt (if UFS probed)
==================================================
EOM

exec /bin/sh
"""

TAIL_NEW = """cat <<'EOM' > /dev/console 2>/dev/null
==================================================
 TB710FU mainline: initramfs reached. shell on UART.
 bootlog: ESP:/bootlog.txt (if UFS probed)
==================================================
EOM

# --- 観測性のための修正 (2026-09-30, tools/topaz-minimal.sh) ---------------
# 元の init は最後に無条件で `exec /bin/sh` していた。
# この端末には UART が繋がっておらず console=ttyMSM0 も実体が無いため、
# sh は stdin を開けずに即 exit → カーネルは
#   "Kernel panic - not syncing: Attempted to kill init!"
# で停止し、CONFIG_PANIC_TIMEOUT=0 なので再起動せず watchdog に拾われて
# 数秒でリセットされる。これが「3〜5秒で fastboot に戻る」の正体であり、
# カーネルが起動できていてもできていなくても見た目が同じになってしまう。
#
#  1) USB ガジェットのシリアル (/dev/ttyGS0) にシェルを生やす
#     → ホスト側から本当に対話できる（最強の観測手段）
#  2) 使えるコンソールが無ければ exit せず永久に居座る
#     → カーネルが生きている限り USB デバイスも出たままになる
if [ -c /dev/ttyGS0 ]; then
  note "spawning shell on /dev/ttyGS0 (USB gadget serial)"
  setsid /bin/sh -c 'exec /bin/sh </dev/ttyGS0 >/dev/ttyGS0 2>&1' &
fi

if ( : </dev/console ) 2>/dev/null; then
  note "usable console found -> exec /bin/sh"
  exec /bin/sh
fi

note "no usable console; idling forever to keep the kernel alive"
while true; do sleep 3600; done
"""

if TAIL_NEW in s:
    print("init: 既に修正済み")
elif TAIL_OLD in s:
    open(p, 'w', encoding='utf-8').write(s.replace(TAIL_OLD, TAIL_NEW))
    print("init: 末尾の修正を適用した")
else:
    print("init: 期待した末尾が見つからない。手で確認が必要", file=sys.stderr)
    sys.exit(1)
PY

  say "initramfs に logfs 生書き出しチャネルを追加"
  python3 - "$INIT" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()

ANCHOR_DEF = "write_log_to_esp() {"
ANCHOR_CALL = """# pmsg にも要点を残す（console ゾーンより上書きされにくい）"""

LOGFS_DEF = '''# --- logfs への生書き出し (2026-09-30, tools/topaz-minimal.sh) --------------
# この端末には 8MB の `logfs` パーティションがあり、実測で中身は空
# （FAT12 のブートセクタ文字列だけ／非ゼロ 497 バイト）。ABL も使っていない。
# ここに dmesg を「生で」書くと:
#   ・FAT を用意しなくてよい（= recovery_a を ESP にしなくてよい）
#   ・リセットで消えない（ramoops は DRAM なので消える）
#   ・Android 側から `dd if=/dev/block/by-name/logfs` で回収できる
# という利点がある。UFS さえ probe すれば届く、現状で最も確実な観測路。
# パーティションは PARTNAME=logfs で探す（Android の by-name は initramfs に無い）。
write_log_to_logfs() {
  dev=""
  for u in /sys/class/block/sd*/uevent; do
    [ -f "$u" ] || continue
    if grep -q "^PARTNAME=logfs" "$u" 2>/dev/null; then
      dev="/dev/$(basename "$(dirname "$u")")"
      break
    fi
  done
  if [ -z "$dev" ]; then
    note "logfs: 見つからない（PARTNAME=logfs 無し / UFS 未 probe）"
    return 1
  fi
  {
    echo "TOPAZ-LOGFS v1"
    echo "written-by: topaz initramfs"
    echo "written-at: $(date 2>/dev/null)"
    echo "kernel    : $(uname -a 2>/dev/null)"
    echo "cmdline   : $(cat /proc/cmdline 2>/dev/null)"
    echo "=============================================================="
    cat "$LOG" 2>/dev/null
    echo "=============================================================="
    echo "--- dmesg ---"
    dmesg 2>/dev/null
  } > "$dev" 2>>"$LOG"
  sync
  note "logfs: wrote bootlog to $dev"
}

'''

LOGS_CALL = '''echo "--- logfs write ---" >> "$LOG"
write_log_to_logfs

'''

if "TOPAZ-LOGFS v1" in s:
    print("init: logfs チャネルは既に追加済み")
elif ANCHOR_DEF in s and ANCHOR_CALL in s:
    s = s.replace(ANCHOR_DEF, LOGFS_DEF + ANCHOR_DEF, 1)
    s = s.replace(ANCHOR_CALL, LOGS_CALL + ANCHOR_CALL, 1)
    open(p, 'w', encoding='utf-8').write(s)
    print("init: logfs チャネルを追加した")
else:
    print("init: 挿入位置が見つからない", file=sys.stderr)
    sys.exit(1)
PY
fi

# ---------------------------------------------------------------------------
# 2) 落とすものリスト
# ---------------------------------------------------------------------------
say "他プラットフォーム / 巨大サブシステムを無効化"

# 他 SoC（これを落とすと pinctrl/PHY/SCSI/USB ホストが芋づるで消える）
OTHER_ARCH="
ARCH_ACTIONS ARCH_AIROHA ARCH_SUNXI ARCH_ALPINE ARCH_APPLE ARCH_ARTPEC ARCH_ASPEED
ARCH_AXIADO ARCH_BCM ARCH_BCM2835 ARCH_BCM_IPROC ARCH_BCMBCA ARCH_BRCMSTB ARCH_BERLIN
ARCH_BLAIZE ARCH_BST ARCH_CIX ARCH_EXYNOS ARCH_K3 ARCH_LG1K ARCH_HISI ARCH_KEEMBAY
ARCH_MEDIATEK ARCH_MESON ARCH_MICROCHIP ARCH_SPARX5 ARCH_MVEBU ARCH_NXP ARCH_LAYERSCAPE
ARCH_MXC ARCH_S32 ARCH_MA35 ARCH_NPCM ARCH_REALTEK ARCH_RENESAS ARCH_ROCKCHIP
ARCH_SEATTLE ARCH_INTEL_SOCFPGA ARCH_SOPHGO ARCH_STM32 ARCH_SYNQUACER ARCH_TEGRA
ARCH_TESLA_FSD ARCH_SPRD ARCH_THUNDER ARCH_THUNDER2 ARCH_UNIPHIER ARCH_VEXPRESS
ARCH_VISCONTI ARCH_XGENE ARCH_ZYNQMP
"

# 巨大サブシステム（topaz の bring-up には要らない）
BIG_TREES="
DRM FB BACKLIGHT_CLASS_DEVICE
SOUND
MEDIA_SUPPORT
WLAN CFG80211 MAC80211 BT RFKILL NFC
CAN BRIDGE VXLAN BONDING
KVM
PCI
ETHERNET
MMC
HID
THERMAL
IIO HWMON PWM POWER_SUPPLY
REMOTEPROC
I2C SPI
EXT4_FS BTRFS_FS F2FS_FS XFS_FS NTFS3_FS EXFAT_FS FUSE_FS OVERLAY_FS SQUASHFS
NFS_FS CIFS
INFINIBAND ISDN HAMRADIO WAN ATM IEEE802154
CRASH_DUMP
"

# topaz の bring-up に不要な QCOM サブシステム
QCOM_EXTRA="
QCOM_TSENS QCOM_IPA QCOM_APR QCOM_FASTRPC QCOM_SYSMON
QCOM_Q6V5_COMMON QCOM_Q6V5_ADSP QCOM_Q6V5_CDSP QCOM_Q6V5_MPSS QCOM_Q6V5_PAS QCOM_Q6V5_WCSS
QCOM_WCNSS_CTRL QCOM_WCNSS_PIL QCOM_WCNSS_PDR
QCOM_GPI_DMA QCOM_SPI QCOM_TSENS QCOM_EBI2 QCOM_RMTFS_MEM QCOM_PIL_INFO
QCOM_CPR QCOM_LLCC_EDAC
"

# 系列ごとに「残すもの」を決めて落とす（=y / =m のみ対象）
family_prune() {
  local prefix="$1"; shift
  local keeps=" $* "
  local s
  for s in $({ grep -oE "^CONFIG_${prefix}[A-Za-z0-9_]*=[ym]" "$CFG" || true; } | sed 's/^CONFIG_//; s/=.*//'); do
    case "$keeps" in *" $s "*) continue ;; esac
    echo "$s"
  done
}

DISABLE=""
DISABLE+=" $OTHER_ARCH $BIG_TREES $QCOM_EXTRA"
# pinctrl: Qualcomm SM8650 と PMIC GPIO だけ残す
DISABLE+=" $(family_prune 'PINCTRL_' PINCTRL PINCTRL_MSM PINCTRL_SM8650 PINCTRL_QCOM_SPMI_PMIC)"
# SCSI: UFS だけ残す
DISABLE+=" $(family_prune 'SCSI_' SCSI SCSI_COMMON SCSI_DMA SCSI_MOD SCSI_LOWLEVEL \
            SCSI_UFSHCD SCSI_UFSHCD_PLATFORM SCSI_UFS_QCOM SCSI_UFS_BSG \
            SCSI_UFS_VARIABLE_SG_ENTRY_SIZE SCSI_UFS_CRYPTO)"
# USB: dwc3 + gadget(configfs ACM) だけ残す
DISABLE+=" $(family_prune 'USB_' USB USB_SUPPORT USB_COMMON USB_ARCH_HAS_HCD USB_PHY USB_OTG \
            USB_DWC3 USB_DWC3_QCOM USB_DWC3_DUAL_ROLE USB_DWC3_GADGET USB_DWC3_GENERIC_PLAT \
            USB_GADGET USB_GADGET_VBUS_DRAW USB_GADGET_STORAGE_NUM_BUFFERS \
            USB_CONFIGFS USB_CONFIGFS_ACM USB_F_ACM USB_LIBCOMPOSITE USB_ROLE_SWITCH \
            USB_DEFAULT_AUTHORIZATION_MODE USB_DEFAULT_PERSIST USB_AUTOSUSPEND_DELAY)"
# PHY: QMP 系 + USB2 eUSB2 系だけ残す（usb_1_hsphy と pm8550b repeater）
DISABLE+=" $(family_prune 'PHY_' GENERIC_PHY GENERIC_PHY_MIPI_DPHY \
            PHY_QCOM_QMP PHY_QCOM_QMP_UFS PHY_QCOM_QMP_USB PHY_QCOM_QMP_COMBO \
            PHY_SNPS_EUSB2 PHY_QCOM_EUSB2_REPEATER)"
# ネットワークベンダ / 暗号アクセラレータ
DISABLE+=" $(family_prune 'NET_VENDOR_')"
DISABLE+=" $(family_prune 'CRYPTO_DEV_')"

APPLIED=0; SKIPPED=0
for s in $DISABLE; do
  if grep -qE "^CONFIG_${s}=[ym]" "$CFG"; then
    SC --disable "$s" >/dev/null 2>&1 && APPLIED=$((APPLIED+1)) || SKIPPED=$((SKIPPED+1))
  fi
done
echo "無効化: ${APPLIED} シンボル（スキップ ${SKIPPED}）"

# ---------------------------------------------------------------------------
# 3) 観測チャネルは「ビルドイン」で死守する（=m だと initramfs から使えない）
# ---------------------------------------------------------------------------
say "観測チャネルを =y に固定"
for s in QCOM_LLCC; do
  SC --enable "$s" >/dev/null 2>&1 || true
done
if [ "$DO_FB" = 1 ]; then
  say "フレームバッファコンソールを有効化（--fb）"
  for s in DRM DRM_SIMPLEDRM FB FRAMEBUFFER_CONSOLE FB_CORE DRM_KMS_HELPER; do
    SC --enable "$s" >/dev/null 2>&1 || true
  done
fi
# 注意: QCOM_PMIC_GLINK / UCSI_PMIC_GLINK は CONFIG_DRM に依存している
#       （DP altmode を扱うため）。DRM を落とした最小構成では有効化できないので、
#       この端末の USB Type-C ロールスイッチ経路は「使えない」ものとして扱う。
#       USB ガジェットは configfs 側から直接 UDC を叩く形でのみ期待する。

say "必須シンボルを =y に固定"
ESSENTIAL="
ARCH_QCOM COMMON_CLK_QCOM QCOM_CLK_RPMH QCOM_RPMH QCOM_RPMHPD
PINCTRL PINCTRL_MSM PINCTRL_SM8650 PINCTRL_QCOM_SPMI_PMIC
INTERCONNECT_QCOM INTERCONNECT_QCOM_SM8650 INTERCONNECT_QCOM_RPMH
REGULATOR REGULATOR_QCOM_RPMH SPMI SPMI_MSM_PMIC_ARB MFD_SPMI_PMIC
MAILBOX QCOM_IPCC QCOM_SCM QCOM_SMEM QCOM_SMEM_STATE QCOM_GDSC
ARM_SMMU IOMMU_SUPPORT
SCSI SCSI_UFSHCD SCSI_UFSHCD_PLATFORM SCSI_UFS_QCOM BLK_DEV_SD
PHY_QCOM_QMP PHY_QCOM_QMP_UFS
USB USB_SUPPORT USB_DWC3 USB_DWC3_QCOM PHY_QCOM_QMP_USB
PHY_SNPS_EUSB2 PHY_QCOM_EUSB2_REPEATER
USB_GADGET USB_CONFIGFS USB_CONFIGFS_ACM USB_F_ACM USB_LIBCOMPOSITE USB_ROLE_SWITCH
PSTORE PSTORE_RAM PSTORE_CONSOLE PSTORE_PMSG
BLK_DEV_INITRD RD_GZIP DEVTMPFS DEVTMPFS_MOUNT PROC_FS SYSFS TMPFS
FAT_FS VFAT_FS MSDOS_PARTITION EFI_PARTITION NLS_CODEPAGE_437 NLS_ISO8859_1
QCOM_GENI_SE SERIAL_QCOM_GENI SERIAL_QCOM_GENI_CONSOLE
"
if [ "$DO_FB" = 1 ]; then
  ESSENTIAL="$ESSENTIAL DRM DRM_SIMPLEDRM FB FRAMEBUFFER_CONSOLE"
fi
for s in $ESSENTIAL; do
  SC --enable "$s" >/dev/null 2>&1 || true
done

say "olddefconfig"
make -C "$KDIR" O="$OUT" ARCH=arm64 LLVM=1 olddefconfig >/dev/null

# ---------------------------------------------------------------------------
# 4) 検証: 必須シンボルが生き残ったか。落ちていたら中止（無駄なビルドをしない）
# ---------------------------------------------------------------------------
say "検証"
MISSING=""
for s in $ESSENTIAL; do
  v="$({ grep -E "^CONFIG_${s}=" "$CFG" || true; } | head -1 | cut -d= -f2)"
  if [ "$v" != "y" ]; then MISSING+=" $s(${v:-unset})"; fi
done
echo "initramfs 埋め込み: $(grep -E '^CONFIG_INITRAMFS_SOURCE=' "$CFG")"
echo "PANIC_TIMEOUT     : $(grep -E '^CONFIG_PANIC_TIMEOUT=' "$CFG")"
grep -E '^CONFIG_(PMIC_GLINK|QCOM_PMIC_GLINK|TYPEC|TYPEC_UCSI|UCSI_PMIC_GLINK|QCOM_LLCC|PINCTRL_SM8650|PINCTRL_MSM)=' "$CFG" | sed 's/^/  /'
if [ -n "$MISSING" ]; then
  echo
  echo "!! 必須シンボルが =y になっていない:$MISSING" >&2
  echo "!! （依存が unmet の可能性。config を見直すこと）" >&2
  exit 2
fi
echo "OK: 必須シンボルはすべて =y"

say "サイズ比較（シンボル数）"
printf '  ref : %s 行\n' "$(grep -c '^CONFIG_' "$REF" || true)"
printf '  min : %s 行\n' "$(grep -c '^CONFIG_' "$CFG" || true)"

if [ "$DO_BUILD" != 1 ]; then
  say "config だけ作成した。ビルドするには --build を付けて再実行"
  exit 0
fi

# ---------------------------------------------------------------------------
# 5) ビルド
# ---------------------------------------------------------------------------
say "ビルド (Image)"
make -C "$KDIR" O="$OUT" ARCH=arm64 LLVM=1 -j"$(nproc)" Image

say "ビルド (DTB)"
# 注: この DTS は arch/arm64/boot/dts/qcom/Makefile に未登録のため、
# `make O=<out> arch/arm64/boot/dts/qcom/....dtb` は out-of-tree で
# パスが二重化して失敗する。kbuild の .cmd と同じ手順（cpp 前処理 + dtc）を直接実行する。
mkdir -p "$OUT/arch/arm64/boot/dts/qcom"
DTB="$OUT/arch/arm64/boot/dts/qcom/${DTS_NAME}.dtb"
CPP=""
if clang --version >/dev/null 2>&1; then CPP="clang"; else CPP="gcc"; fi
"$CPP" -E -nostdinc -I"$KDIR/scripts/dtc/include-prefixes" -undef -D__DTS__ \
  -x assembler-with-cpp -o "$OUT/${DTS_NAME}.dts.tmp" \
  "$KDIR/arch/arm64/boot/dts/qcom/${DTS_NAME}.dts"
dtc -o "$DTB" -b 0 \
  -i "$KDIR/arch/arm64/boot/dts/qcom/" -i "$KDIR/scripts/dtc/include-prefixes" \
  -Wno-unique_unit_address -Wno-unit_address_vs_reg -Wno-avoid_unnecessary_addr_size \
  -Wno-alias_paths -Wno-interrupt_map -Wno-simple_bus_reg \
  "$OUT/${DTS_NAME}.dts.tmp"

IMG="$OUT/arch/arm64/boot/Image"
[ -f "$IMG" ] || { echo "ERROR: Image が無い" >&2; exit 1; }
[ -f "$DTB" ] || { echo "ERROR: DTB が無い" >&2; exit 1; }

mkdir -p "$UEFIOUT"
cp "$IMG" "$UEFIOUT/topaz-min-Image"
cp "$DTB" "$UEFIOUT/topaz-min.dtb"
cat "$IMG" "$DTB" > "$UEFIOUT/topaz-min-Image-dtb"

say "boot.img を組み立て"
mkbootimg --header_version 4 \
  --kernel "$UEFIOUT/topaz-min-Image-dtb" \
  --cmdline "$CMDLINE" \
  -o "$UEFIOUT/topaz-min.img"

{
  echo "--- 参考: 参照側（全部入り）---"
  ls -l "$UEFIOUT/topaz-routeB-noramdisk.img"
  echo "--- 最小構成 ---"
  ls -l "$IMG" "$DTB" "$UEFIOUT/topaz-min.img"
  echo
  echo "kernel cmdline: $CMDLINE"
  echo "embedded initramfs: $(grep -E '^CONFIG_INITRAMFS_SOURCE=' "$CFG" | cut -d= -f2-)"
  strings "$IMG" | grep -m1 'Linux version' || true
} | sed 's/^/  /'

say "完了"
cat <<EOM
  config : $CFG
  kernel : $UEFIOUT/topaz-min-Image  ($(du -h "$IMG" | cut -f1))
  boot   : $UEFIOUT/topaz-min.img    ($(du -h "$UEFIOUT/topaz-min.img" | cut -f1))

実機テスト（§13-1 の手順を守ること。現在の boot_a / dtbo_a は
kernel-backup/ 以下にバックアップ済み、復旧は boot-stock-latest.img を書き戻すだけ）:
  adb reboot bootloader
  fastboot set_active a        # unbootable:no / retry を必ず確認
  fastboot flash boot_a $UEFIOUT/topaz-min.img
  fastboot erase dtbo
  fastboot set_active a        # ★もう一度
  fastboot reboot
  # 1秒刻みで USB を監視（collect/device-state-monitor.sh）。

観測チャネル（優先度順）:
  1. logfs 生書き出し（本命）: initramfs が dmesg を logfs パーティションに書く。
     デバイスが fastboot に戻っても消えない。Android 復帰後、
       adb shell su -c 'dd if=/dev/block/by-name/logfs bs=1M | grep -a -m1 -A200 "TOPAZ-LOGFS"'
  2. USB gadget (1d6b:0104): initramfs 到達の証明（この構成では Type-C ロール
     スイッチが無いため出ない可能性が高い。出たらホストに /dev/ttyACM* が現れ、
     シェルが生える）。
  3. 修正版 init はコンソール無しでも exit しない → カーネルが生きていれば
     USB デバイスが出たままになる。
EOM
