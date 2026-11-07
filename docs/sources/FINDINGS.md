# TB710FU 読み取り調査の結果

実施日: 2026-09-24 / すべて**読み取りのみ**（パーティションへの書き込みは一切なし）

端末は bootloader に一度入って `fastboot reboot` で復帰済み。
`sys.boot_completed=1`、`uname -r` 変化なし、`su` も `u:r:ksu:s0` のまま維持を確認。

作業ファイル:

| ファイル | 内容 |
|---|---|
| `reports/device-info.txt` | prop とパーティション構成 |
| `reports/avb-analysis.txt` | 吸い出したイメージの AVB 解析 |
| `reports/fastboot-all.txt` | `fastboot getvar all` の全出力 |
| `images/*.img` | 吸い出した純正イメージ（vbmeta_a / vbmeta_system_a / boot_a / init_boot_a / abl_a / vendor_boot_a） |

---

## 1. AVB の root of trust は AOSP テストキー（穴は開いている）

`boot_a` / `vbmeta_a` / `vbmeta_system_a` はいずれも `SHA256_RSA4096` で、
公開鍵 SHA1 が **`2597c218aae470a130f61162feaae70afd97f011`**。

これは AOSP の **`testkey_rsa4096`** と完全一致（`tools/avbtool.py` で照合、自己テスト済み）。

→ LTBox の中核前提（Lenovo の ABL が AOSP テストキーを root of trust にしている）が
**この端末で成立している**。秘密鍵は AOSP に公開されているので、改造イメージを
「純正と見分けがつかない形」で署名できる。コミュニティ文書の「AVB2.0 は回避できない」
は、**この端末に関しては誤り**（彼らの 9008 署名済みパッケージ運用の制約に過ぎない）。

## 2. 防回滚の index はビルド日付のタイムスタンプ

| 対象 | rollback index | 換算 | location |
|---|---|---|---|
| `vbmeta_a` 自身 | 0 | — | 0 |
| `vbmeta_a` の boot 記述子 | （記述子側） | — | **3** |
| `vbmeta_a` の recovery 記述子 | — | — | 1 |
| `vbmeta_a` の vbmeta_system 記述子 | — | — | 2 |
| `vbmeta_system_a` 自身 | **1780617600** | **2026-06-05** | 0 |
| `boot_a` 自身のフッター | **1736035200** | **2025-01-05** | 0 |

- `vbmeta_system` の値 2026-06-05 はビルド日 `260621` の直近で、**ビルド日付ベース**であることを裏付ける。
- あなたの記憶の **`1893456000` = 2030-01-01** を入れるのは「未来日付で床を越える」技として整合する。
- ただし `boot_a` 自身のフッターは location 0、`vbmeta_a` の boot 記述子は location 3 で**食い違っている**。
  ここは再パック時にどちらを採るか要検証（下記「Droidspaces への影響」）。

## 3. `stored_rollback_index` が fastboot に存在しない

`fastboot getvar all` の全出力に rollback 関連の変数が**一つも無い**。
`stored_rollback_index:0` 〜 `:5` を個別に問い合わせても全て
`FAILED (remote: 'GetVar Variable Not found')`。

これは TB520FU（LTBox のテストに実機ダンプが入っている）とは異なる挙動。

→ **LTBox の fastboot 経由の rollback パッチは、この端末では発動しない可能性が高い。**
LTBox のコードは `device_index = None` を「非ストック値が未コミット」と解釈し、
`needs_patch(On, _, None) = false` として**パッチを一切行わない**。

一方 LTBox の wiki は「Legion Tab Y700 4th Gen 以外は rollback protection を強制する」と
書いており、TB710FU も対象に読める。**この矛盾は LTBox 実機接続でしか解消できない。**

> あなたの記憶の回避成功は、別機種（Y700 系など）での出来事だった可能性がある。
> ただし TB710FU では「そもそも床が露出していない＝回避する必要がない」可能性もある。

**追記（ユーザー確認済み）**: rollback 保護自体は **有効**。LTBox の Flash 画面でも
「中国端末」として認識され、GLOBAL ROM / 中国 ROM の選択が出る。
インデックス値は fastboot からは読めなかった。

**訂正（LTBox 実装を読んだ結果）**: 本節の冒頭に書いた
「LTBox の fastboot 経由のパッチは発動しない可能性が高い」は**誤り**だった。

LTBox の flash ワーカーは `read_edl_start_device` で
**EDL セッション越しに `vbmeta_system` と `boot` を A/B 両スロット分ダンプし、
AVB を解析して床を求める**（各 location の両スロット最大値）。
`fastboot getvar stored_rollback_index` は使っていない。

→ **fastboot に変数が無いことは rollback 処理の妨げにならない。**
むしろ LTBox は端末のイメージそのものから床を読むので、この端末でも
ダウングレード時のパッチが機能する。しかも `effective_rollback_mode` は
「A blind On would bump even matching indices」として `On` を `Auto` に落とし、
**無駄に index を上げない**設計。モデルや床を確認できない場合は
flash blind せず中断する（安全側に倒れる）。

→ ユーザーの「LT でパッチしながら焼ける」という認識は**実装に裏付けられている**。
ただし過去の CN→ROW 変換は版数が上がる方向だったため、**ダウングレード時の
パッチはまだ実地で試されていない**。ColorOS 移植（CN A15 ベース）は
相対的にダウングレードになるので、そこで初めてこの経路が働く。

## 4. ブートローダの product は `topaz_prc_wifi`（PRC = 中国）

```
(bootloader) product:topaz_prc_wifi
(bootloader) build.display.id:TB710FU_ROW_OPEN_USER_Q00019.0_A16_ZUI_17.5.04.070
(bootloader) modelname:TB710FU
(bootloader) hwboardid:SM8650_12+256_62
(bootloader) unlocked:yes
(bootloader) flash_lock:no
(bootloader) secure:yes
(bootloader) serialno:HA28JCTZ
(bootloader) current-slot:a
(bootloader) slot-successful:a:yes / slot-unbootable:b:yes
```

`vendor_boot_a` の地域マーカー走査でも **`.PRC` ×6 / `.ROW` 0 / `IROW` 0**。

→ **ソフトは ROW ブランド、下位の製品 ID と vendor_boot のマーカーは PRC。**

**確定（ユーザー情報）**: 中国版を個人輸入し、**ユーザー自身が LTBox でグローバル ROM を焼いた**。
したがって「製品 ID = PRC / ソフト = ROW」は**意図的な地域変換の結果**であり、
異常ではなく既知の状態。むしろ
**「この端末で LTBox の地域変換＋ロールバックパッチが実績として通っている」**
ことが、ColorOS 計画にとって最大の好材料。（前回「ROW だから情報が無い」と
判断したのは撤回する。下位は PRC であり、酷安コミュニティの CN 前提知識と地続き。）

なお LTBox の新しい判定方式 `detect_product_region`（FDT の `product_region` ノードを辿る）を
移植して実行したところ、**この端末では「検出できず」**だった。旧来のパターン走査のみが反応する。

## 5. イメージ構成

- `boot_a` 実イメージ 35,450,880 バイト（パーティション 96MB）、AVB フッター付き・テストキー署名
- `init_boot_a` / `vendor_boot_a` は **`Algorithm: NONE`**（自己署名なし）
  → vbmeta 側のハッシュ記述子で検証される "hash-only" イメージ（LTBox の wiki と一致）
- `vbmeta_a` がチェーンするのは boot / recovery / vbmeta_system / dtbo / init_boot /
  vendor_boot / odm / system_dlkm / vendor / vendor_dlkm
- `vbmeta_system_a` がチェーンするのは pvmfw / product / system / system_ext
- AVB flags は全て 0（verification / verity を無効化していない）
- 運用状態は `unlocked` + `veritymode=eio` + `verifiedbootstate=orange`、
  `vbmeta.digest = 079e2b57…`、`vbmeta.size = 17216`

---

## Droidspaces 計画への影響（重要）

`unpack_bootimg --format mkbootimg` の出力を実物で確認した結果:

```
--header_version 4 --kernel /tmp/unp/kernel --ramdisk /tmp/unp/ramdisk --cmdline ''
```

**`--rollback_index` も `--gki_signing_*` も `--partition_name` も含まれない。**
つまり「純正 boot を展開して kernel だけ差し替える」方式は
**AVB メタデータを落とした image を生成する**。

### 実機で確定した結論: フッターは「付けない」が正解

**この節の当初の推奨（テストキーで `add_hash_footer` して再署名する）は誤りで、
実機で反証された。**

| 試行 | image | 結果 |
|---|---|---|
| 1 | 純正値どおり `add_hash_footer` + テストキー署名（96MB にパディング） | **ABL が拒否 → 端末が fastboot に落ちた** |
| 2 | フッター無し（mkbootimg の生出力 35,041,280 bytes） | **正常起動（自ビルドのカーネルで起動を確認）** |

理由: `vbmeta_a` の `boot` は **Chain Partition descriptor** で公開鍵（テストキー）を
固定している。フッター無しなら ABL は検証をスキップするが、フッターを付けると
検証経路に入り、この端末では受理されなかった。起動実績のある ACLaniakea の
r3 イメージ（34,451,456 bytes）もフッター無しである。

boot 記述子は location **3**、`boot` 自身のフッターは location **0** だが、
**そもそもフッターを付けないのでこの不一致は問題にならない。**

`03-repack-and-flash.sh` は既定でフッター無し。`ADD_AVB_FOOTER=1` で旧方式を試せる
（この端末では失敗実績あり）。

### 復旧手段（実際に 2 回使って動作確認済み）

`fastboot flash boot boot-stock-latest.img` → `fastboot reboot` で約 10 秒で純正に戻る。

## ColorOS 計画への影響

- **PRC ハードであることはむしろ好材料。** 前回「ROW だから移植シーンの情報が無い」と
  判断したが、下位が PRC なら酷安コミュニティの CN 前提知識と地続きになる。
- ただし `stored_rollback_index` が無いため、**防回滚の回避可否がまだ確定していない**。
  ここが ColorOS の唯一の実質的な関門。
- 残る障壁は変わらず: QQ グループからの ROM 入手、移植補正層の重さ（FixModule 144MB ほか）、
  ZUI 純正カメラと OTA の喪失。

## 次のアクション

1. **LTBox のダッシュボードで残りを確認**
   - 検出される地域（PRC / ROW）※ユーザーは既に ROW 変換済み
   - rollback パッチが TB710FU でどう扱われるか（保護は有効・インデックス非公開）
   - 鍵クラス（テストキー穴の開閉）
2. Droidspaces 側は、再パック時に **stock の rollback index / location をそのまま引き継ぎ、
   AOSP テストキーで AVB フッターを付け直す**改良を入れる
   - **`1893456000` は使わない。** 床が 2030 に上がり、以後すべてのイメージに
     パッチが必要になる。stock の値を保存するのが正解。
   - 現在の値: `boot` = 1736035200 (2025-01-05) / location 3、
     `vbmeta_system` = 1780617600 (2026-06-05) / location 2
   - これらは LTBox が地域変換時に整合を取った後の値なので、**そのまま保存すれば必ず通る**
3. どちらのルートでも、**OTA を止める**（新しいファームでテストキー穴が閉じる可能性）
