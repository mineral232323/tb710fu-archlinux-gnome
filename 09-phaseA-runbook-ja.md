# 09. Phase A 実行手順（mainline を slot B で起動して画面を確認する）

作成: 2026-11-01 / 前提: 実機は今 **fastboot モード**（`18d1:d00d`）。slot A の Android は無傷。
関連: [08-plan-arch-ja.md](08-plan-arch-ja.md) / [07a](07a-tb710fu-linux-docs-ja.md) / [07b](07b-tb710fu-linux-code-ja.md)

---

## 0. いまの状態（重要）

- 端末は **fastboot 待ち**のまま。これは私が `adb reboot bootloader` を実行したため。
- **私のシェルからは `/dev/bus/usb` が見えない**（サンドボックスの制約）ので、`fastboot flash` は実行できなかった。
  → **flash コマンドは手元のターミナルで実行してほしい**（用意は全部済んでいる）。
- まだ**何も書き込んでいない**。`boot_b` の純正は吸い出してある。

## 1. 用意済みのもの

| ファイル | 内容 |
|---|---|
| `work/mainline/boot_b-mainline-test.img` | mainline 7.2.0 `Image.gz` + **12 GB 対応 DTB**（`header v4`、15,556,608 B、sha256 `24975a7a…ace61`） |
| `work/mainline/patched.dtb` | 実機 FDT の `/memory`（12 GB マップ、33 リージョン）を移植した DTB。`tb-blackbox-*` / `ramoops` / FB `0xd5100000` は残存 |
| `work/device/fdt.bin` / `device.dts` | **実機から吸い出した本物の FDT**（98 万 B、全 4,936 ノード）。今後の DTS 作業の正解データ |
| `work/device/backup/boot_b-stock-20261101-1352.img` | `boot_b` の純正バックアップ（96 MiB、sha256 `e3539057…bd90d`） |

## 2. 実行（手元ターミナルで、上から順に）

```bash
cd ~/tb710fu

# 0) 念のため現状確認
fastboot getvar current-slot        # → current-slot: a のはず
fastboot getvar unlocked            # → unlocked: yes

# 1) slot B に mainline を書く（slot B は未使用なので Android に影響なし）
fastboot flash boot_b work/mainline/boot_b-mainline-test.img

# 2) slot B を起動対象にする
fastboot --set-active=b

# 3) 起動
fastboot reboot
```

**画面を見ていてほしいもの**（`console=tty0` + `console=tbfb` + `loglevel=8`）:

- パネルにカーネルログが出る → **Phase A 成功**
- ログに `Memory: ...` が出れば **12 GB 認識の確認**（11 GB 台なら正解、8 GB 台なら `/memory` が効いていない）
- 何も出ない／数十秒で再起動を繰り返す → `panic=10`。数回で ABL が slot A に戻す（戻らなければ §3）

## 3. 戻し方（3 通り）

```bash
# (a) まだ fastboot に居る場合
fastboot --set-active=a && fastboot reboot

# (b) Android が起動してしまえばそれで復帰（slot A は無傷）

# (c) 画面が真っ暗で操作できない場合
#     電源 15 秒長押し → 音量下 + 電源で fastboot → (a)
```

`boot_b` 自体を純正に戻したいとき:

```bash
fastboot flash boot_b work/device/backup/boot_b-stock-20261101-1352.img
```

## 4. 結果の回収（重要）

画面に出たログは reboot で消えるので、**pstore から取り出す**:

```bash
adb shell su -c 'ls -l /sys/fs/pstore/'
adb shell su -c 'cat /sys/fs/pstore/dmesg-ramoops-0' > work/device/mainline-dmesg.txt
```

`ramoops` の領域（`0xac300000`, 1 MiB）は mainline DTB と Android で同じアドレスなので、
**mainline が落ちたログを Android 側から読める**（`PSTORE_CONSOLE=y` を確認済み）。
取れたら `work/device/mainline-dmesg.txt` を共有してほしい（次の判断はこれで決める）。

## 5. 判定と次の分岐

| 結果 | 判断 |
|---|---|
| 画面にログ、`Memory:` が 11 GB 台 | **ABL 直ブートで mainline が動く**。kShimC は不要。次は initramfs（Arch の入口）へ |
| ログは出るが途中で panic | 原因は pstore を見て判断。DTB/レギュレータ/クロックの可能性。kShimC で回避できる |
| 画面に何も出ない | ABL が DTB を渡していない/`tbfb` が動いていない。**kShimC ビルド（進行中）**に切り替え |
| 無限リブート | §3 で戻す。ここで止める |

## 6. 別件のブロッカー: NBD は「PC に root が要る」

ユーザー希望の NBD 配信は、**この PC では今すぐにはできない**:

- `nbd-server` 未インストール（apt に root が必要）
- USB-NCM の `usb0` に IP を振るのも root が必要
- この環境の `sudo` は壊れている（`/etc/sudo.conf` の所有者が uid 65534、setuid 不可）

**選択肢**:
1. **USB-C SSD / USB メモリ**に Arch rootfs を置く（推奨。PC の root 不要、常設、GPT 変更なし）
2. この PC の `sudo` を直す or root を取る（その後なら Python 製の user-space NBD サーバでも可）
3. 別マシン（root が使えるもの）から配信

> 補足: 私のシェルは `/dev/bus/usb` が見えないため、**USB メディアの作成や書き込みも手元ターミナル側の作業**になる。
> 私ができるのは「イメージ・rootfs・スクリプトの生成」まで。

## 7. 進行中の作業

- **kShimC のビルド**（`work/kshim-build/`、サブエージェントが Docker で実行中）。
  ABL 直ブートが失敗した場合の代替 shim。成果物は `boot_b-mainline-kshim.img`（96 MiB 未満に収める）。
- Arch rootfs（ALARM aarch64）の作成手順は、rootfs の置き場が決まってから詰める。
