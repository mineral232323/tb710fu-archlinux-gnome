# FCC 提出書類の読み解き（O57TB710FU / Lenovo TB710FU）

作成: 2026-11-01 / 対象: FCC ID **O57TB710FU**（Lenovo TB710FU = 小新 Pad Pro GT 11.1 / codename topaz / SM8650Q）
一次資料の置き場: `../fcc/`（PDF 原本 + テキスト解析 `fcc/fcc-text-facts.md`）
※ 本ファイルは「FCC 書類から何が分かるか」の要約。細かい数値とページ番号は `fcc/fcc-text-facts.md` を参照。

---

## 0. 3 行で言うと

1. **ハードの「外側」は全部分かる。中身（シリコン）は分からない。** アンテナ 2 本の位置・寸法・形式、基板寸法、WPT（ペン充電）コイルの位置、付属品（ペン AP600U / キーボード KB710U）、充電仕様まで公開されている。一方、**SoC / PMIC / UFS / WiFi チップの型番は一切載っていない**（シールド缶 + 低解像度写真のため）。
2. **新情報は「ペン充電用 WPT」**。上端に 111–145 kHz / ASK / ループコイルの送電部があり、付属ペン AP600U を充電する。つまり本体側に**ペン充電ドライバ（コイル駆動 + 検知）**という未解決サブシステムがある。
3. **本機は Wi-Fi 専用**（セルラ申請ゼロ、`TB710FU`、WLAN only）。Wi-Fi 7 (EHT320) 2×2、BT は BR/EDR + LE 2M。**NFC の申請も無い**。

---

## 1. これは何の書類か

FCC の「機器認証（Certification）」提出物一式。今回ユーザーが見つけたのは **Internal Photos（Document ID 8529613、16 ページ、3.1 MB、SHA-256 `ced94f0e…6797f9`）**。
同じ FCC ID には**合計 6 件の申請**（Equipment Class 別）と **45 本の公開書類**がある（申請 2025-07-31、Grant 2025-09-08、機密解除 2026-03-08 で写真・マニュアルが公開された）。

| # | Equipment Class | 周波数 | 出力 |
|---|---|---|---|
| 1 | DSS（BT） | 2402–2480 MHz | 0.076 W |
| 2 | Part 15 < 1705 kHz（**WPT**） | **0.111–0.145 MHz** | 空欄 |
| 3 | DTS（2.4G WLAN） | 2412–2462 MHz 他 | 0.059–0.139 W |
| 4 | Class B 周辺装置（SDoC） | – | – |
| 5 | NII（5 GHz WLAN） | 5180–5825 MHz | 0.108–0.162 W |
| 6 | 6XD（6 GHz LPI Client） | 5955–7115 MHz | 0.011–0.065 W（EIRP 表記） |

- 認証機關: SGS-CSTC（蘇州）/ TCB は SGS North America。報告書番号 `SUCR2506000525xx`。
- 試験期間 2025-06-25〜07-07、試験時の SW は **ZUI 17.0**。つまり**市販初期ファーム相当のハード**が写っている。

---

## 2. 識別子（他データベースを引くときの鍵）

| 項目 | 値 |
|---|---|
| FCC ID | **O57TB710FU** |
| IC（カナダ ISED） | **10407A-TB710FU** |
| Machine Type | **ZAG6** |
| 韓国 KC | **R-C-LVK-TB710FU** |
| 申請者 | Lenovo (Shanghai) Electronics Technology Co., Ltd |
| 製造者 | Lenovo PC HK Limited（Hong Kong） |
| CMIIT ID（中国） | **記載なし**（＝この書類は中国向け型番の認証ではない） |

→ 「ZAG6」「R-C-LVK-TB710FU」は Lenovo の**保守マニュアル（Hardware Maintenance Manual）を引くための鍵**。HMM には基板の FRU 部品番号・コネクタ位置図・パネル型番が載るので、**次の一手として一番コスパが良い**（下記 §6）。

---

## 3. 内部写真（16 ページ）から分かること

構成は **EUT1〜EUT4 の 4 個体 × 5 枚**（背面カバー / アンテナ配置図 / サブ基板 / 主板表裏 / バッテリ）。

| 分かったこと | 内容 |
|---|---|
| 基板構成 | **主板は上端沿いの細長い基板（約 190 mm）**、**USB-C サブ基板**、**ペン充電（WPT）サブ基板**の 3 枚構成。主板の主要 IC は**シールド缶**で覆われている |
| Wi-Fi アンテナ | **2 本（chain0 / chain1）**、各 **47 × 19.5 mm²**。配置図に "2.4G/5G/6G/wifi 7 chain0 / chain1" と明記。1 本は上端、もう 1 本は左側面側 |
| WPT コイル | 上端中央（ペン吸着位置）に **WPT** のラベルとコイル／モジュール。4 個体すべてで明示 |
| 寸法 | 図中に 193 mm / 233.38 mm / 344.4 mm などの寸法線（基板・アンテナ端からの距離） |
| バッテリ | Lenovo ロゴ入り Li-ion パック、`Li-ion 00`、2025/05 製造ロット |
| 判読できなかったもの | **チップ刻印**。埋め込み画像は最大 1250×777 px、主板は 944 px 幅で 190 mm を写しているため実効 5 px/mm。**SoC/PMIC/UFS の型番特定は物理的に無理**（推測で埋めるのは避けた） |
| 無いもの | GPS / NFC の図示・記載はゼロ（ただし GPS 受信はそもそも FCC 認証対象外なので「無い」とは断定できない。**NFC は申請が無いので非搭載の可能性が高い**） |

---

## 4. 新情報① ペン充電（WPT）— 本プロジェクトに一番効く発見

`user-manual.pdf` の本体図に **"Pen charging area"**、WPT 試験報告書の「供試品の構成品」に **Pen / Lenovo / AP600U** が記載されている。つまり **WPT = 磁気吸着したペンへの給電**であって、本体のワイヤレス充電ではない。

| 項目 | 値 | 出典 |
|---|---|---|
| 周波数 | **111–145 kHz**（Grant 表記 0.111–0.145 MHz） | idx / wpt-report |
| 変調 | **ASK** | wpt-report p.6 |
| アンテナ | **ループ（コイル）** | antenna-justification p.1 |
| 最大放射 | **25.51 dBμV/m @ 10 m** | user-manual p.4 |
| 磁界（MPE） | 表面 0 cm 推定 **0.936 A/m**（Side 1）/ 限界 1.63 A/m → PASS | wpt-mpe p.9 |
| 給電相手 | **Lenovo AP600U**（ペン、オプション品） | wpt-report p.6 / external-photos p.9 |

→ mainline 目線では、**「ペン充電コイル + その駆動 IC」は Android 側の BSP ドライバで動いている subsystem**であり、mainline にはまず存在しない。本プロジェクトの未対応リスト（画面 → タッチ → WiFi/BT → 音 → 休眠 → カメラ/ペン）の**最後の「ペン」の正体はこれ**。少なくとも DTS 側にコイル制御（enable GPIO / regulator / 電流検知 ADC / Hall センサ）を起こす必要がある。

---

## 5. 新情報② 無線の「形」

| 項目 | 値 |
|---|---|
| WLAN | 802.11a/b/g/n/ac/ax/**be**、2.4G 20/40、5G 20/40/80/160、**6G 20/40/80/160/320 MHz**、**2×2 MIMO**（2 本のアンテナ） |
| Bluetooth | BR/EDR + LE 1M / LE 2M（WLAN アンテナ兼用 2 本） |
| 最大 conducted | 2.4G 21.4 dBm / U-NII-3 22.1 dBm / 6G U-NII-5 21.0 dBm（MIMO、tune-up は +0.5〜1.0 dB 上） |
| アンテナ | **Huizhou Speed Wireless / 型番 P805 / Cavity（キャビティ）型**、利得 **−4.5 dBi（2.4G）/ −5.5（5G）/ −6.0（6G）** = 負値 |
| SAR | FCC 1 g **1.37 W/kg**（body、同時送信）、EU/UK 10 g **1.43 W/kg** |
| 充電 | USB PD **15–50 W**、定格入力 5–11 V / 4.5 A、最大 VDM 11 V 6.2 A（68 W）、電池 **DC 3.91 V** |

- アンテナが **Cavity 型で利得が負（−4.5〜−6.0 dBi）** なのは「金属筐体を共振器として使う」設計の実測値。手元で ath12k の regdb / BDF を触るときの前提（EIRP 制限に対して余裕が小さい）として効いてくる。
- `<参考>` 6 GHz の Grant 出力だけ **EIRP 表記**（0.011–0.065 W）で、データシート利得 −6 dBi を当てると conducted 換算が約 3 dB 低く出る。**EIRP の根拠は 6E レポート本文を読まないと確定しない**（未取得）。ここは数値を鵜呑みにしないこと。

---

## 6. この書類で分からないこと / 次に引くべき資料

| 欲しい情報 | FCC にあるか | 代替の入手先 |
|---|---|---|
| SoC / PMIC / UFS / WiFi チップ型番 | **無い**（シールド + 低解像度） | **Lenovo HMM（machine type ZAG6）**、`topaz_prc_wifi` 側の vendor_boot / dtbo 解析、`/proc/device-tree` 実機読み |
| パネル型番（DSI パネル） | 無い | HMM の FRU リスト、実機 `dmesg` / `panel` ノード |
| 回路図・BOM | **非公開**（"Metadata only" で提出） | 無理。基板リバース or HMM の部品表 |
| PD（Power Density）値 | 未取得（PD レポート 2 本が未 DL） | `RF-Exposure-Info/FCC-PD-Report-8529625` ほか |
| 6 GHz の EIRP 根拠 | 要確認 | `Test-Report/FCC-6E-WIFI-Test-Report-part1〜6` |
| NFC / GPS の有無 | 申請なし（NFC は非搭載の可能性大、GPS は判断不可） | 実機 `/proc/device-tree`・`dmesg`、HMM |

- **未取得 PDF（この 1 回で落としていないもの）**: PD レポート、6E レポート 6 本、SAR 本体、Test Report 本体、Confidentiality Letter。`../fcc/` に追記取得できる（`https://fccid.io/O57TB710FU/<Type>/<slug>.pdf` の形で直接落ちる）。

---

## 7. 手元プロジェクトへの含意（行動に落とす）

1. **Wi-Fi 周りはもう調べ尽くされている**。FCC から得られる追加情報は「アンテナ配置と利得」「2×2 で確定」程度。ath12k の BDF 作業に新しい材料は無い。
2. **ペン充電（WPT）が未着手の穴**であることが確定した。まず実機で「ペン吸着時に何のデバイスが生えるか」を見る（`dmesg` / `ls /sys/class/power_supply` / `i2c` スキャン）。CN 版 ZUI にドライバがあるので、`vendor_dlkm` / `vendor_boot` から当該モジュール名を拾うのが早い。
3. **HMM（ZAG6）と KC 認証（R-C-LVK-TB710FU）を引く**。特に HMM は基板・パネル・コネクタの FRU 情報源で、mainline DTS の「実際の部品」を裏取りできる。
4. **同じ TB710FU は海外名 "Lenovo Yoga Tab"**（FCC 外観写真の背面に Yoga ロゴ、Lenovo サポートの機種ページも yoga series 扱い）。**"Yoga Tab TB710FU" で検索すると英語圏の情報が掘れる**（既存の "Xiaoxin Pad Pro GT" 検索では出てこない）。
5. FCC 由来の数値（SAR・電力）は**規制申請用の測定値**であって実機の挙動ではない。DTS / 電力設計の判断材料にはなるが、性能評価には使わない。

---

## 8. 出典

- FCC ID ページ: <https://fccid.io/O57TB710FU>
- Internal Photos（今回の資料）: <https://fccid.io/O57TB710FU/Internal-Photos/Internal-photo-8529613>
- 同じ書類の PDF 直リンク: `https://fccid.io/O57TB710FU/Internal-Photos/Internal-photo-8529613.pdf`（3,122,972 B）
- Lenovo サポート（Yoga Tab / TB710FU）: <https://pcsupport.lenovo.com/hr/ja/products/tablets/yoga-series/lenovo-yoga-tab-tb710fu>
- 小売（11.10" / WLAN only の記載）: <https://www.galaxus.at/en/s1/product/lenovo-tb710fu-wlan-only-1110-256-gb-luna-grey-tablets-61875056>
- ローカル控え: `../fcc/internal-photos.pdf` / `external-photos.pdf` / `user-manual.pdf` / `label.pdf` / `antenna-datasheet.pdf` / `wpt-report.pdf` / `wpt-mpe.pdf` / `conducted-power.pdf` / `antenna-justification.pdf`、解析メモ `fcc/fcc-text-facts.md`
