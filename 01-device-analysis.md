# 実機分析サマリ（2026-09-24 実施）

作業場所: デスクトップ PC（192.168.11.200 / `ryouta`）
- `~/DSH/tb710fu-droidspaces/` … 手順書・スクリプト・実機読み取り
- `~/tb710fu-work/` … カーネルソース（android14-6.1 @ `5c2cea985a84`）・ビルド成果物・バックアップ

分析は基本**読み取りのみ**。端末は bootloader に一度入って `fastboot reboot` で復帰済み
（`sys.boot_completed=1`、`uname -r` 変化なし、`su` も `u:r:ksu:s0` のまま）。

---

## 1. 端末の基礎データ（実機読み取り）

| 項目 | 値 |
|---|---|
| 型番 / product | `TB710FU` |
| ROM | `TB710FU_ROW_OPEN_USER_Q00019.0_A16_ZUI_17.5.04.070_ST_260621` |
| fingerprint | `Lenovo/TB710FU/TB710FU:16/BP2A.250605.031.A3/ZUI_17.5.04.070_260621_ROW:user/release-keys` |
| Android | **16**（API 36） |
| スロット | `_a`（A/B） |
| SoC | SM8650Q / pineapple（Adreno 750 系、**6 コア**） |
| カーネル | GKI 6.1.128、build `13606743`、commit `5c2cea985a84` |
| vendor モジュール | 289 個（Lenovo 純正） |
| root | KernelSU-Next（LKM、`init_boot` 側） |
| ブートローダ product | `topaz_prc_wifi` |
| 状態 | `unlocked` / `verifiedbootstate=orange` / `veritymode=eio` / `vbmeta.digest=079e2b57…` / `vbmeta.size=17216` |
| serialno | `HA28JCTZ` |

slot 状態: `current-slot:a` / `slot-successful:a:yes` / `slot-unbootable:b:yes`

---

## 2. AVB: root of trust は **AOSP テストキー**（穴が開いている）

`boot_a` / `vbmeta_a` / `vbmeta_system_a` はいずれも `SHA256_RSA4096` で、
公開鍵 SHA1 が **`2597c218aae470a130f61162feaae70afd97f011`**。

これは AOSP の **`testkey_rsa4096`** と完全一致（`tools/avbtool.py` で照合、自己テスト済み）。

→ **LTBox の中核前提（Lenovo の ABL が AOSP テストキーを root of trust にしている）が、この端末で成立している。**
秘密鍵は AOSP で公開されているため、改造イメージを「純正と見分けがつかない形」で署名できる。
コミュニティ文書の「AVB2.0 は回避できない」は、**この端末に関しては誤り**
（彼らの 9008 署名済みパッケージ運用の制約に過ぎない）。

## 3. 防回滚（rollback index）はビルド日付のタイムスタンプ

| 対象 | rollback index | 換算 | location |
|---|---|---|---|
| `vbmeta_a` 自身 | 0 | — | 0 |
| `vbmeta_a` の boot 記述子 | — | — | **3** |
| `vbmeta_a` の recovery 記述子 | — | — | 1 |
| `vbmeta_a` の vbmeta_system 記述子 | — | — | 2 |
| `vbmeta_system_a` 自身 | **1780617600** | **2026-06-05** | 0 |
| `boot_a` 自身のフッター | **1736035200** | **2025-01-05** | 0 |

- `vbmeta_system` の値 2026-06-05 はビルド日 `260621` の直近で、**ビルド日付ベース**であることを裏付ける。
- `1893456000`（2030-01-01）を入れるのは「未来日付で床を越える」技として整合するが、
  **床が 2030 に上がり以後すべてのイメージにパッチが必要になるので使わない**。stock の値を保存するのが正解。
- `stored_rollback_index` は `fastboot getvar all` に**一つも存在しない**（`:0`〜`:5` を個別に問い合わせても
  `GetVar Variable Not found`）。TB520FU とは異なる挙動。

**LTBox 実装確認（当初の誤推測を訂正済み）**: LTBox の flash ワーカーは
`read_edl_start_device` で **EDL セッション越しに `vbmeta_system` と `boot` を A/B 両スロット分ダンプし、
AVB を解析して床を求める**。`fastboot getvar stored_rollback_index` は使っていない。
→ fastboot に変数が無いことは rollback 処理の妨げにならない。
`effective_rollback_mode` は blind な `On` を `Auto` に落とし、無駄に index を上げない設計。

（追記・ユーザー確認済み）**rollback 保護自体は有効**。LTBox の Flash 画面では「中国端末」として認識され、
GLOBAL ROM / 中国 ROM の選択が出る。インデックス値は fastboot からは読めなかった。

## 4. 地域: 下位は PRC、ソフトは ROW（意図的な地域変換の結果）

```
(bootloader) product:topaz_prc_wifi
(bootloader) build.display.id:TB710FU_ROW_OPEN_USER_Q00019.0_A16_ZUI_17.5.04.070
(bootloader) modelname:TB710FU
(bootloader) hwboardid:SM8650_12+256_62
(bootloader) unlocked:yes / flash_lock:no / secure:yes
```

`vendor_boot_a` の地域マーカー走査でも **`.PRC` ×6 / `.ROW` 0 / `IROW` 0**。

→ **中国版を個人輸入し、ユーザー自身が LTBox でグローバル ROM を焼いた状態**。
異常ではなく既知の状態であり、むしろ
**「この端末で LTBox の地域変換＋ロールバックパッチが実績として通っている」**
ことが ColorOS 計画にとって最大の好材料（下位が PRC なので酷安コミュニティの CN 前提知識と地続き）。

なお LTBox の新判定方式 `detect_product_region`（FDT の `product_region` ノードを辿る）は
**この端末では検出できず**、旧来のパターン走査のみが反応する。

## 5. イメージ構成

- `boot_a` 実イメージ **35,450,880 バイト**（パーティション 96MB）、AVB フッター付き・テストキー署名
- `init_boot_a` / `vendor_boot_a` は **`Algorithm: NONE`**（自己署名なし）
  → vbmeta 側のハッシュ記述子で検証される "hash-only" イメージ
- `vbmeta_a` がチェーンするのは boot / recovery / vbmeta_system / dtbo / init_boot / vendor_boot / odm /
  system_dlkm / vendor / vendor_dlkm
- `vbmeta_system_a` がチェーンするのは pvmfw / product / system / system_ext
- AVB flags は全て 0（verification / verity を無効化していない）

## 6. 実機で確定した最重要事実: **AVB フッターは「付けない」が正解**

| 試行 | image | 結果 |
|---|---|---|
| 1 | 純正値どおり `add_hash_footer` + AOSP テストキー署名（96MB にパディング） | **ABL が拒否 → 端末が fastboot に落ちた** |
| 2 | フッター無し（mkbootimg の生出力 35,041,280 bytes） | **正常起動（自ビルドのカーネルで起動を確認）** |

理由: `vbmeta_a` の `boot` は **Chain Partition descriptor** で公開鍵（テストキー）を固定している。
フッター無しなら ABL は検証をスキップするが、フッターを付けると検証経路に入り、この端末では受理されなかった。
起動実績のある ACLaniakea の r3 イメージ（34,451,456 bytes）もフッター無し。

→ 再パックスクリプトは**既定でフッター無し**（`ADD_AVB_FOOTER=1` で旧方式を試せる。この端末では失敗実績あり）。

`unpack_bootimg --format mkbootimg` の出力は
`--header_version 4 --kernel … --ramdisk … --cmdline ''` のみで、
**`--rollback_index` も `--gki_signing_*` も `--partition_name` も含まれない**
（= 純正 boot を展開して kernel だけ差し替える方式は AVB メタデータを落とした image を生成する）。

## 7. カーネル自ビルド（Droidspaces 用）の結果

純正 ZUI のまま、root 済み端末に [Droidspaces](https://github.com/ravindu644/Droidspaces-OSS)（v6.6.0）を入れるための作業。

### 純正カーネルで足りないものは 8 項目だけ

| 項目 | 純正 | 必要 |
|---|---|---|
| `CONFIG_SYSVIPC` | 未設定 | y |
| `CONFIG_POSIX_MQUEUE` | 未設定 | y |
| `CONFIG_IPC_NS` | 記述なし | y |
| `CONFIG_PID_NS` | 未設定 | y |
| `CONFIG_USER_NS` | 未設定 | y |
| `CONFIG_DEVTMPFS` | 未設定 | y |
| `CONFIG_TMPFS_POSIX_ACL` | 未設定 | y |
| `CONFIG_TMPFS_XATTR` | 未設定 | y |

namespace / cgroup / netfilter / OverlayFS などは純正のまま既に揃っている。

### 落とし穴（実機で踏んだ／回避した）

- **kABI パッチは必須**。`SYSVIPC` / `POSIX_MQUEUE` / `IPC_NS` を有効にすると `struct task_struct` の
  レイアウトが動き、エクスポート全シンボルの CRC が変わって **289 個の vendor モジュールが全滅 → 起動第一画面で再起動**。
  → SysV IPC のフィールドを GKI の `ANDROID_KABI_RESERVE` スロット（5/6/7）へ退避（`aclaniakea-sysvipc-slots` パッチ）。
- **`TRIM_UNUSED_KSYMS` と `DEBUG_INFO_BTF` は絶対に触らない**（同様に CRC がずれて全滅）。
- **release 文字列（vermagic）を 1 文字も違えてはいけない**。`LOCALVERSION` を明示し、`prepare` 後に照合して違えばビルド前に停止。
- 素の ACK には `abi_symbollist.raw` が無く `whitelist file not found` で停止する（公式 CI の `abi_symbollist` は
  `[abi_symbol_list]` 形式の KMI リストで別物）。⇒ ACLaniakea の生リストを使用。
- `CONFIG_CGROUP_DEVICE` は**触らないのが正解**（Droidspaces の非 GKI 向け資料には必須と書かれているが、
  実機で動いている版でも `is not set`、GKI 推奨リストにも含まれない）。
- `init/Kconfig` を `sed` で書き換えて `CONFIG_DEVTMPFS` を有効化する手順がネットに出回っているが、
  **android14-6.1 の GKI では不要**（`drivers/base/Kconfig` に `depends on` 無しで定義されている）。

### 達成状況

| 項目 | 結果 |
|---|---|
| カスタムカーネルのビルド | **完了** |
| ABI ゲート（公式 Module.symvers との CRC 照合） | **PASS** — 8068 シンボル、欠落 0、CRC 不一致 0 |
| release 文字列 | `6.1.128-android14-11-g5c2cea985a84-ab13606743`（純正と完全一致） |
| `boot` のみ差し替え（`init_boot` は無傷） | **完了** — KernelSU-Next 維持 |
| 実機での稼働 | **確認済み** — `uname` のビルド日時が `Thu Sep 24 23:45:43 JST 2026`（純正は `Thu Jun 5 16:43:05 UTC 2025`） |
| vendor モジュール（289 個） | **正常ロード** — dmesg に vermagic 不一致 0 件、WiFi 動作 |
| Droidspaces 要件チェック | **全 27 項目 PASS**（MUST 10 / RECOMMENDED 9 / OPTIONAL 8） |
| バックアップ | 取得済み（boot / init_boot / dtbo / abl / vbmeta / vendor_boot） |
| ロールバック | **2 回実施して動作確認済み**（約 10 秒で純正復帰） |
| Arch rootfs | ダウンロード済み・sha256 が公式マニフェストと完全一致（実際に取得したのは Debian 13 Trixie minimal / 101,415,864 bytes） |

> 注意: release 文字列は意図的に純正と同一なので、**`uname` のリリース文字列では成否判定できない**。
> `uname -a` の**ビルド日時**で判定する。

残作業は Droidspaces アプリで **Install** を押してコンテナを展開するだけ。

## 8. バックアップ / 復旧

```
~/tb710fu-work/kernel-backup/
├── boot_a-stock-20260924-2346.img            (100,663,296 B)  ← boot-stock-latest.img の実体
├── boot-stock-latest.img                     -> 上記へのシンボリックリンク【消さないこと】
├── boot-new.img                              (100,663,296 B) テストキー署名 + フッター（実機で拒否された版）
├── boot-nofooter.img                          (35,041,280 B) ← 実際に起動した版
├── init_boot_a-stock-20260924-2346.img         (8,388,608 B)
├── dtbo_a-stock-20260924-2346.img             (25,165,824 B)
├── abl_a-stock-20260924-2346.img               (1,048,576 B)
├── vbmeta_a-stock-20260924-2346.img               (65,536 B)
└── vendor_boot_a-stock-20260924-2346.img     (100,663,296 B)
```

復旧（実際に 2 回使って動作確認済み）:

```bash
fastboot flash boot boot-stock-latest.img
fastboot reboot        # 約 10 秒で純正に戻る
```

## 9. 残っているリスク・未解決

1. **防回滚のダウングレード経路が未実地**。ColorOS 移植（CN A15 ベース）が最初の実戦になる。
2. **OTA を止める**（新ファームでテストキーの穴が閉じる可能性）。
3. root 化・unlock により **TEE / Play Integrity は既に影響済み**（支払い済みのコスト）。
4. ColorOS 側の障壁: QQ グループからの ROM 入手、移植補正層の重さ（FixModule 144MB ほか）、
   ZUI 純正カメラと OTA の喪失。
