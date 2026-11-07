# 統合所見と次の一手

実機分析（2026-09-24、`01-device-analysis.md`）と GitHub 調査（2026-09-29、`02-github-survey-2026-09-29.md`）
を突き合わせた結果。

---

## 1. 突き合わせで確定したこと

### 1-1. 「AVB フッターは必須」という一般則は、この端末では成り立たない

- コミュニティ文書・従来の前提: カスタム boot には `avbtool add_hash_footer` による署名が要る。
- **実機の事実**: テストキーで `add_hash_footer` すると **ABL が拒否して fastboot に落ちる**。
  フッター無しの生 `mkbootimg` 出力なら正常起動する。
- 裏付け: 実機で動いている **ACLaniakea の r3 カーネル image（34,451,456 B）もフッター無し**。
- 理由の解釈: `vbmeta_a` の `boot` は Chain Partition descriptor で公開鍵を固定しており、
  フッター無しなら検証経路に入らない。`boot` 記述子の location（3）と実フッターの location（0）の
  食い違いは、フッターを付けないので問題にならない。

→ **実機を正とする。** 再パックは既定でフッター無し（`ADD_AVB_FOOTER=1` は失敗実績つきの旧方式）。

### 1-2. テストキーの穴と地域変換の実績が、ColorOS 移植の前提を支えている

- root of trust = AOSP `testkey_rsa4096`（公開鍵 SHA1 `2597c218…`）＝秘密鍵が公開されている。
- 下位 product は `topaz_prc_wifi`、`vendor_boot` に `.PRC` ×6 →
  **「中国端末に LTBox で ROW を焼いた」実績がこの個体にある**。
- つまり「CN 前提のコミュニティ情報（酷安）と地続き」かつ「テストキー署名で書き戻せる」。
  ColorOS 側の残る障壁は AVB ではなく、**防回滚のダウングレード経路（未実地）と配布物の入手性**。

### 1-3. カーネル改造の「上流供給元」は ACLaniakea で、実機と同世代

- 実機 ROM は Android 16 / ZUI 17.5.04.070（`260621`）。
- ACLaniakea/coloros-pad-fixes は **同じ Android 16 世代**（ColorOS 16 移植 + 自前カーネル + KernelSU/LSPosed）で、
  9/16 に v4.1.3、9/27 まで更新が続いている。
- 実際、実機の Droidspaces 版カーネル（kABI 退避パッチ・`abi_symbollist.raw`・r3 の config）は
  **ACLaniakea の成果物を入力にしている**（`~/tb710fu-work/ref/r3-boot.img` が手元にある）。
- → 今後のカーネル側の追従先はこのリポジトリ。ROM 側のパッチ（UltraHDR 等）も含めて要ウォッチ。

### 1-4. mainline は「SoC は揃い、ボードの接着剤だけが無い」段階

- 上流: SoC レベル（DSI / USB / UFS / GPU / WLAN など）はほぼ揃っているが、
  **sm8650 のボード DTS は ayaneo-pocket-s2 / hdk / mtp / qrd のみ**で、topaz も TB321FU も未投稿。
- かつ **実機は 8 コアではなく 6 コア（SM8650Q）**なので、upstream の `sm8650.dtsi` をそのまま使えない。
- **同じ Lenovo・同じ SM8650 の Y700（TB321FU）が mainline 7.1.1 でフル動作**しており、
  DTS（1844 行）+ 自作パネルドライバ + GRUB/ESP 起動という「答えの型」が公開されている。
- ファームも `SpendyYT/linux-firmware-tb710fu` に **WiFi BDF / BT / AudioReach トポロジ**が
  9/24〜9/28 で追加され、前提部品が揃った。

### 1-5. OTA の状況

- 実機: `ZUI_17.5.04.070_260621`（A16 / `BP2A.250605.031.A3`）
- `mouseos/ota-archive` の掲載: `ZUI_17.5.04.059_260327_ROW`（同じ `BP2A…` だが 2 改訂古い）
- → **実機の方が新しい**。テストキーの穴が新しいファームで閉じるリスクがあるため、
  **OTA は止める**方針と整合する（止めたかどうかの実機確認は未実施）。

---

## 2. 次の一手（優先順）

### 優先度 1: 生命線の保全（今すぐ・5 分）

- [ ] `~/tb710fu-work/kernel-backup/boot-stock-latest.img` を**別ディスク／別ホストにも複製**する
      （現状は同一マシン上の 1 コピー。ここが飛ぶと純正復帰が EDL 頼みになる）。
- [ ] 実機の OTA 自動更新が止まっていることを確認する（新ファームでテストキーの穴が閉じる可能性）。
- [ ] 同様に `init_boot_a` / `dtbo_a` / `vbmeta_a` / `vendor_boot_a` / `abl_a` の写しも退避。

### 優先度 2: Droidspaces を完成させる（残りは 1 手）

- [ ] 実機で Droidspaces APK の **Install** を押す（要件チェックは全 27 項目 PASS 済み、rootfs も検証済み）。
- [ ] 入れたら `uname -a` のビルド日時（`Thu Sep 24 23:45:43 JST 2026`）で自ビルド稼働を記録に残す。

### 優先度 3: 防回滚のダウングレード経路を実地で潰す

- [ ] LTBox の Flash 画面で、検出地域・鍵クラス・床の扱いを実機接続で確認する。
- [ ] ColorOS 移植（CN A15 ベース = 相対的にダウングレード）が**この経路の初の実戦**になる。
      その前に「戻せること」を必ず確認（boot / vbmeta / vbmeta_system のバックアップ＋EDL 手順）。
- 注意: `1893456000`（2030-01-01）を index に入れない。stock の値
  （`boot` = 1736035200 / `vbmeta_system` = 1780617600）を保存するのが正解。

### 優先度 4: mainline（topaz DTS）— 段取り

1. [ ] **実機から事実を吸い出す**（読み取りのみ）: `/sys/firmware/fdt`、`/proc/device-tree` の
       `/memory`・`/reserved-memory`・CPU ノード（MPIDR / capacity / 電源ドメイン）、I2C/SPI/GPIO、
       パネル / タッチのノード。※「6 コアのどれを落とすか」はここで決まる。
2. [ ] **GUF296 の TB321FU DTS を雛形に** `sm8650q-lenovo-topaz.dts` を作る。
       初版の範囲は ACLaniakea ドキュメントの推奨どおり
       （model/compatible・chosen・memory/reserved-memory・boot CPU・GIC・timer・PSCI・RPMh・TLMM・UART・
       UFS か USB の片方・ramoops、**他は全部 disabled**）。
3. [ ] ファームを SpendyYT から取得し配置パスを確定（`qcom/sm8650/xiaoxin/gt/…`、
       `ath12k/WCN7850/hw2.0/board-2.bin`、`qca/hmtbtfw20.tlv`、`tplg/Lenovo-TB710FU-tplg.bin`）。
4. [ ] **起動経路の再検討**: stock ABL 直ブートでカーネルが即死する件は、
       TB321FU の **GRUB + ESP（`BOOTAA64.EFI` + `QCOMRAMP.EFI`）** 方式が参考になる。
       これは「ABL を書き換えない」という 7 月の教訓と両立できる可能性が高いので、
       **ESP/UEFI 経由の道を第一候補にする**（ROCKNIX ABL の書き換えは次点）。
       > 注（2026-09-29 訂正）: 「stock ABL 直ブートは `PreparePlatformHardware()` の壁がある」という記述は
       > **ACLaniakea の mainline 可行性ドキュメントには存在しない**（全文 grep で 0 件）。出典未確定のため、
       > 事実として扱わないこと。詳細は `TB710FU-統合ドキュメント.md` の §4-4 を参照。
5. [ ] パネルは NT36532 用に自作（このリポジトリの skill にテンプレあり）。
      実例として GUF296 の `panel-novatek-nt36523.c` が参考になる（NT36523 と NT36532 は別物）。
6. [ ] 上流投稿の余地: topaz / TB321FU の DTS は patchwork に**投稿が無い**ので、
       ローカルで固まれば投稿できる（まずは `dtbs_check` を通す）。

### やらないこと（過去の教訓）

- ABL の書き換え、stock `boot_a` の上書き（2026-07 の文鎮要因）。
- 未来日付の rollback index。
- OTA の適用。

---

## 3. 未確認・要検証のまま残っている項目

| 項目 | 状態 |
|---|---|
| rollback のダウングレードパッチ | 実装は読んで理解済み、**実地未検証** |
| `product_region` ノードによる地域検出 | この端末では**検出できず**（旧来のパターン走査のみ反応） |
| `boot` 記述子 location 3 / 実フッター location 0 の食い違い | フッターを付けないため**実害なし**と判断 |
| 実機の OTA 自動更新停止 | **未確認** |
| Droidspaces のコンテナ展開 | **未実施**（APK で Install 待ち） |
| mainline の実機起動 | **未着手**（本レポートの優先度 4） |
