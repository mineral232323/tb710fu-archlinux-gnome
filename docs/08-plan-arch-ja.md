# 08. Arch Linux を TB710FU で動かす計画（2 つの先行実装をどう使うか）

作成: 2026-11-01 / 前提: 実機は `unlocked:yes` / `verifiedbootstate=orange` / slot A 稼働中 / ZUI 17.5.04.070 (ROW)
関連: `05-fcc-filing-ja.md`（FCC）、`06-…hyperos-steamos-ja.md`（lich-wang）、`07a` / `07b`（MeteoricmeteorLL）

---

## 0. 結論

**Arch は現実的。ただし「いきなり Arch を入れる」のではなく、3 段に分ける。**

1. **まず mainline カーネルが画面を出せることを確認する**（Arch はまだ入れない）。ここが通らなければ何も始まらないが、ここが通れば残りはユーザーランドの作業。
2. **Arch の rootfs を「消えない場所」に置いて起動する**（USB-C SSD か NBD。`/data` は触らない）。
3. 満足したら **userdata を縮めて専用パーティションに常設**し、必要なら kShimC メニューで Android と共存。

「参考にする構成」は **2 つを混ぜる**のが正解で、片方だけ真似すると詰まる:

| 借りるもの | 借り元 | 理由 |
|---|---|---|
| mainline カーネル / DTS / パネル・タッチドライバ / ファーム 29 個 | **MeteoricmeteorLL** | TB710FU 実機で画面・タッチ・GPU が動いた唯一の実装 |
| 「ABL の直後に shim を挟む」考え方、`boot` 1 個にカーネルを詰める梱包、デュアルブート | **lich-wang** | ABL 直ブートは 5 秒パニックの実績があるため、shim が必須。パーティション変更なしで試せる |
| U-Boot + `linboot` + `linsys` の起動契約 | **MeteoricmeteorLL** | 常設運用の本命。ただし GPT 変更（userdata 縮小）が必要 |

> ⚠️ 手元の端末は **12 GB / 256 GB**（`hwboardid:SM8650_12+256_62`）。両リポジトリは **8 GB 個体**で作られている。
> 同梱 DTB の `/memory` は 8 GB マップ（実測: `0x8_c0000000` に 5 GiB のブロックまで）なので、
> **12 GB 個体では載せ替え必須**。→ §5。

---

## 1. 手元の地形（実測値・ここが判断の土台）

| 項目 | 値 | 出典 |
|---|---|---|
| slot | A 稼働（`slot-successful:a:yes` / `b:no`）、`current-slot: a` | `sources/reports/fastboot-all.txt` |
| `boot_a` / `boot_b` | 各 **96 MiB**（`0x6000000`） | 同上 |
| `super` | 20 GiB / `userdata` | **214.4 GiB**（`0x35ADA53000`） | 同上 |
| 変更してはいけない | `persist` / `modemst1,2` / `fsg` / `fsc` / `devinfo` / `frp` / `keystore` / `secdata` / `uefivarstore` / `cdt` / `ddr` | `06` の警告どおり |
| 純正復帰 | `boot-stock-latest.img` を `boot_a` に書き戻し（約 10 秒） | `README.md` |

- `boot_b` は**未使用**（`slot-successful:b:no`）。**実験用の安全な置き場**として使える。
- 可逆性の核: `fastboot set_active a` 一発で Android に戻れる。**実験中も slot A には一切書かない**。

---

## 2. ルート比較（3 案）

| | A. kShimC を slot B に（推奨・第一段） | B. U-Boot + linboot/linsys（本命・第二段） | C. kShimC デュアルメニュー（最終形） |
|---|---|---|---|
| GPT 変更 | **不要** | 必要（linboot 1 GiB + linsys 32–64 GiB、userdata 縮小） | 不要（rootfs は B の linsys を再利用可） |
| Android への影響 | なし（slot A 不可侵） | 縮小のみ（`/data` のサイズが減る） | なし |
| rootfs の置き場 | USB-C SSD / NBD（PC から）/ initramfs | linsys（ext4） | 同左 |
| 工数 | 2–4 時間 | 半日〜1 日 | +半日 |
| 失敗時の復旧 | `set_active a` | `set_active a`（GPT は戻せないが Android は動く） | 同左 |
| 根拠の強さ | 中間（kShimC のビルドが必要） | **強い**（手順書 10 篇 + 実機実績） | 強い（lich-wang が実証） |

**推奨: A → B → C の順**。A で「mainline が画面を出す」ことを最小コストで確認し、
B で常設化、C は好みで。

---

## 3. Phase 0: 下ごしらえ（30 分・リスクゼロ）

1. **現状のバックアップ確認**（既にあるはず）: `boot_a` / `vbmeta*` / GPT / `persist` 系。
   加えて `fastboot getvar all` と `sgdisk --print`（Android root から `sgdisk -p /dev/block/sda`）を**もう一度**取る。
2. **実機 FDT を吸い出す**（12 GB 対応と DTS 差分の正解）:
   - Android root で `/proc/device-tree/` を tar（`memory@*`、`reserved-memory`、`chosen`、`soc@0/*` の `status`）
   - 可能なら `/sys/firmware/fdt` を `dd`（無ければ `/proc/device-tree` で代替）
3. **空きの確認**: `/data` の使用量（`df -h /data`）。**40 GiB 以上空いていれば B の常設化は現実的**。
4. **USB-C の角色**: OTG ホストで SSD が読めるか（Android 側で `lsusb` / ストレージ認識）を先に確認。
   ここがダメだと A は NBD 一択になる。

**チェックポイント**: 12 GB のメモリマップが手に入ったか / `/data` の空き / USB ホスト可否。

---

## 4. Phase A: kShimC で mainline を起動（GPT 変更なし）

### A-1. 何を作るか
`boot_b` に「kShimC（メニュー本体）+ mainline `Image` + DTB + 最小 initramfs」を 1 個の Android boot image として詰める。
96 MiB 制限に対し、内訳の目安は kShimC 数百 KB + Image.gz 10–15 MB + DTB 150 KB + initramfs 数 MB = **余裕**。

### A-2. 手順の骨子
1. `MeteoricmeteorLL` から `kernel/Image.gz` と `kernel/dtb/dtb-20261006-fb-reserve.bin` を取得（15 MB / 146 KB）。
2. **DTB の `/memory` を 12 GB に差し替え**（§5）。ついでに `reserved-memory` のスプラッシュ FB
   （`0xD5100000` + 25 MiB）が入っていることを `dtc` で確認 → **これが無いと大ファイル書き込みが静かに壊れる**。
3. initramfs は**まず busybox だけ**（手元の `topaz-test-boot2.img` の中身がそのまま使える）。Arch は次段。
4. `lich-wang` の `tools/kshim_pack_boot.py` 相当で梱包（メニュー項目は Linux 1 個でよい）。
5. `fastboot flash boot_b <img>` → `fastboot set_active b` → 冷起動。

### A-3. 判定（ここが本日のゴール）
- 画面にカーネルログ / initramfs シェルが出るか（`console=tbfb` と `console=tty0` の両方）
- `free -h` が **約 12 GB**
- `/proc/device-tree` に WiFi（`wifi@0`）/ タッチ / パネルが見える
- ダメなら `fastboot set_active a` → 10 秒で Android 復帰

**やらないこと（この段階）**: `sgdisk` でのパーティション作成、`super` への書き込み、`vbmeta` の書き換え、`/data` の操作。

---

## 5. 12 GB 個体の落とし穴（重要）

同梱 DTB の `/memory` は 8 GB 用:

```
memory@a0000000 { reg = <... 0x8 0x80000000 0x2fb00000 0x8 0xb0000000 0x9f00000
                        0x8 0xc0000000 0x1 0x40000000 ...>; }
```

- 12 GB 個体では、上位 4 GiB が「無い」ものとして扱われ、**最悪 8 GB しか使えない**。
- 直し方: **実機 FDT の `/memory` をそのまま移植**するのが唯一の正解（推測で足さない）。
- U-Boot 経由（Phase B）なら U-Boot が DRAM 検出から `/memory` を作り直す可能性があるが、
  **kShimC 経由（Phase A）は DTB に書いた通りになる**ので、ここは必ず直す。

---

## 6. Phase B: Arch rootfs を用意する

### B-1. 置き場の選択肢（上から順に試す）
1. **USB-C SSD / USB メモリ**（推奨）: GPT 変更なし・常設・Android と独立。Arch rootfs を ext4 で普通に作る。
2. **NBD over USB-NCM**（PC が要る）: lich-wang の fallback と同じ。`root=/dev/nbd0`、PC 側で `nbd-server`。
3. `linsys` パーティション: Phase C で常設するとき。

### B-2. Arch の作り方（ALARM）
- **Arch Linux ARM aarch64 generic tarball** を展開（公式 Arch は arm64 非対応。ALARM を使う）。
- カーネルは **ALARM のものを使わない**。`Image.gz` + DTB はリポジトリ側（ハードウェア対応が入っているため）。
- 必須パッケージ: `mesa`（freedreno、Adreno 750）、`plasma-meta` or `sway`、`sddm`/`greetd`、`networkmanager`、
  `pipewire`、`bluez`、`alsa-ucm-conf`、`linux-firmware`（ath12k は `board-2.bin` を SpendyYT 版に差し替え）。
- ファーム 29 個（ADSP / CDSP / GPU zap / WCN7850 / タッチ等）は `firmware/tb710fu-firmware-*.tar.gz` を展開して配置。
- `/etc/fstab` を **UUID で**書く（パーティション名は環境で変わる）。

### B-3. 期待できる状態（先行実装の実績ベース）
| 機能 | 見込み |
|---|---|
| パネル 3200×2000 / タッチ / GPU(120 FPS) / UFS / USB / Plasma 6 | **動く** |
| Wi-Fi (ath12k, WCN7850) | 繋がるが遅く、**ドライバがボードを落とした実績あり**（オンデマンドロード推奨） |
| スピーカ | **音が激しく歪む**（同梱の ACF/MSB 問題を引き継ぐ。Arch でも同じ対処が必要） |
| Bluetooth | 伝送は動く（音声はヘッドホンのみ実績） |
| サスペンド / センサ / カメラ / ペン充電(WPT) | **未着手**（ペンの正体は `05` の WPT） |
| `snap` / `flatpak` / rootless podman | **不可**（`CLONE_NEWUSER=EPERM`。Arch では `bwrap` 系が死ぬ） |

---

## 7. Phase C: 常設化とデュアルブート

1. Arch（USB か NBD）から `resize2fs` を **unmount 状態**で行い、userdata を縮小 → `sgdisk` で
   `linboot`(1 GiB) と `linsys`(32–64 GiB) を作成 → Arch を `linsys` へ rsync。
   - **注意**: 07a の `sgdisk --delete=14` は手元では userdata 本体。**必ず「縮小 → 新規作成」の順**で、`delete` から入らない。
   - 縮小はオフラインで行う必要があるため、**先に Arch を USB で起動しておく**のが一番安全。
2. `linboot` に `linboot-*.img` を焼き、`boot_b` を U-Boot に差し替え（MeteoricmeteorLL の契約）。
3. Android に戻すときは `fastboot set_active a`。U-Boot 側は `misc` の扱いに癖があるので `--set-active` 併用。
4. 最終形（任意）: kShimC メニューに Android と Arch の 2 項目を載せる（lich-wang の構成）。

---

## 8. 今日やるなら（優先順・時間）

| # | 作業 | 時間 | リスク |
|---|---|---|---|
| 1 | Phase 0（バックアップ・FDT 吸い出し・空き確認・USB ホスト確認） | 30 分 | なし |
| 2 | DTB の `/memory` を 12 GB 化 + `dtc` で reserved-memory 検証 | 30 分 | なし（PC 側） |
| 3 | kShimC で `boot_b` 用イメージ作成（busybox initramfs） | 1–2 時間 | なし（PC 側） |
| 4 | `flash boot_b` → `set_active b` → 画面確認 | 10 分 | 低（`set_active a` で復帰） |
| 5 | 通り次第 Arch rootfs を USB SSD に作成 | 2–4 時間 | 低 |

**中止条件**: 手順 4 で画面が出ない／パニックする場合、`/sys/fs/pstore`（`ramoops` は近い将来有効化）と
`fastboot reboot recovery` でログを取り、shim の引数・DTB・メモリマップを疑う。**パーティションには進まない。**

---

## 9. 判断のポイント（どこで「やめる/進む」を決めるか）

- **Phase A が通る** → 先は時間の問題。Arch へ進む価値が高い。
- **Phase A が通らない** → U-Boot ルート（Phase B の先）に切り替える。U-Boot は ABL の直後に来る shim として
  実績があり、ABL 直ブートの癖を吸収してくれる。
- **常設化（Phase C）は最後**。ここだけは userdata を触るので、`/data` の中身（Droidspaces の rootfs 含む）を
  tar で外部に退避してから。

---

## 10. 出典

- `MeteoricmeteorLL/tb710fu-linux`: <https://github.com/MeteoricmeteorLL/tb710fu-linux>（`docs/INSTALL*`, `DEPLOY.md`, `ROOTFS.md`, `kernel/`）
- `lich-wang/tb710fu-hyperos-steamos`: <https://github.com/lich-wang/tb710fu-hyperos-steamos>（`docs/boot-chain.md`, `docs/linx-kernel.md`, `tools/kshim_pack_boot.py`）
- 同 SoC の Arch 先行例: `Elaman0117/ArchLinuxARM-Y700-TB321FU`（GRUB + Arch Linux ARM、initrd なし）
- 手元実測: `sources/reports/fastboot-all.txt`（slot / サイズ / `hwboardid`）、`sources/reports/device-info.txt`
- 詳細レポート: `05` / `06` / `07a` / `07b`
