# 20. 充電表示のバグ（PD 充電器で「充電していない」）と修正

## 症状（2026-11-02 深夜）

- PD 充電器を挿しているのに、GNOME のトップバーに**充電マークが出ない**
- 設定 → 電源が「**48 minutes remaining**」（＝放電表示）になり、満充電までの時間も異常
- ただし**残量は増えていく**（39% → 43%）、USB パワーメーターでは ~11W 流入
- ケーブルを替えても同じ

## 原因

1. **`qcom_battmgr` ドライバの電流符号が逆**
   - 充電中に `battery.current_now = -5,361,000`（負）を報告
   - Linux の `power_supply` 規約は「充電中は正」なので、これは規約違反
   - UPower は「負の電流＝放電」と解釈し、`energy-rate = 21.4 W`、`state = discharging`、
     `time to empty 41.8 分` と表示 → GNOME に充電マークが出ない
2. **充電上限 80% が残っていた**（SteamOS / Lenovo のケア設定の名残）
   - `battery.charge_control_end_threshold = 80`
   - 80% に達すると充電が止まり「充電していない」表示になる
3. 補足: 「カチッ」という音は GNOME のイベント音
   (`/usr/share/sounds/freedesktop/stereo/{power-plug,power-unplug,device-added,device-removed}.oga`、
   `org.gnome.desktop.sound event-sounds=true`)。実際の給電/デバイスイベントで鳴る。

## 修正（実施済み・再起動後も有効を確認）

### (a) モジュール差し替え（今回適用した方法）

`qcom_battmgr.ko` を「無条件に符号反転」で再ビルドして差し替え、
`/usr/lib/modules/7.2.6-tb710fu/.../qcom_battmgr.ko` に配置 → `depmod -a 7.2.6-tb710fu`。
古い `qcom_battmgr.ko.xz` は削除（バックアップは `/root/qcom_battmgr.ko.bak`）。
パッチ: `tools/steamos/patches/qcom-battmgr-current-inverted.patch`

```
current_inverted = true
```
（元実装は `device_property_read_bool(dev->parent, "qcom,battery-current-inverted")`。
DT 版と併用しても**二重反転しない**ように無条件 true にしてある）

### (b) DTB 版（正攻法・未書き込み）

`pmic-glink` ノードに `qcom,battery-current-inverted;` を追加した boot イメージ:
- `work/arch/boot/boot_b-arch-chargefix.img`（sha256 `029812a7…`、`Image-archdbg` + 修正 DTB + panic=15）
- 書き込みは `fastboot flash boot_b` か、Arch 上から `dd if=... of=/dev/sde41 bs=1M conv=fsync`
- ※ 23:56 に dd 直後 GNOME がフリーズしたため、今回は書き込みを見送り（原因未確定）

### (c) 充電上限の永続化

`/usr/local/sbin/tb-charge-limit` + `tb-charge-limit.service`（`TB_CHARGE_LIMIT=80` でケア設定に戻せる）

## 検証結果

| 項目 | 修正前 | 修正後 |
|---|---|---|
| `battery.current_now`（充電中） | -3,574,000 | **+2,636,000 → 再起動後 +4,792,000** |
| UPower `state` | discharging | **charging** |
| UPower `time to full` | 41.8 分残り（放電扱い） | **4.4 時間** |
| アイコン | battery-good-symbolic | **battery-good-charging-symbolic** |
| GNOME 表示 | 充電マークなし | **充電中（ユーザー確認）** |
| 失敗ユニット | — | 0 |

## 残っている課題

- **サスペンド**: `PM: suspend entry (s2idle)` 直後に PSHOLD リセット（19 §8）
- **23:56 の GNOME フリーズ**: dd（boot_b 書き込み）直後に発生。UFS 書き込みか、別の偶発ハングか未確定。
  再現したら `journalctl -b -1` の末尾と dmesg を確認する
