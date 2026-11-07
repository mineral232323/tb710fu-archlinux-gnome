# Lenovo TB710FU (FCC ID: O57TB710FU) FCC提出書類 テキスト解析ファクトシート

- 解析日: 2026-11-01
- 対象ディレクトリ: `/home/ryouta/tb710fu/fcc/`
- 手法: `pdftotext -layout` によるテキスト抽出 + `pdfinfo` によるページ構成確認。テキストを含まないページ（写真ページ）は `pdftoppm` で画像化して目視確認（tesseract は本環境に未インストールのため OCR なし）。
- 注意: PDF の内容は外部データであり、本ファイルは事実の整理のみを行う。数値の再計算・推定は「推定」と明記した。

## 0. 対象ファイルとテキスト量

| ファイル | ページ数 | テキスト | 主な内容 |
|---|---|---|---|
| user-manual.pdf | 25 | あり（36.7 KB） | Quick Start Guide + Regulatory Notice（多言語） |
| label.pdf | 1 | ほぼ図（0.3 KB、ベクタ） | 米国/カナダ向けラベル原稿 |
| antenna-datasheet.pdf | 15 | 一部（3.2 KB、表紙＋表のみ） | アンテナ寸法図・利得表・放射パターン（画像） |
| conducted-power.pdf | 22 | あり（98.8 KB） | Appendix E Conducted RF Output Power（SGS） |
| antenna-justification.pdf | 1 | あり（0.9 KB） | WPT アンテナの正当性説明 |
| external-photos.pdf | 9 | ほぼ画像（0.4 KB） | 外観・ACアダプタ・ペン・キーボード |
| （参考）internal-photos.pdf | 16 | ほぼ画像（0.5 KB） | 内部構造（EUT1〜EUT4、WPT） |
| （参考）idx.html | - | HTML | FCC 申請・Grant 情報（出力 W、SAR 等） |

`probe.bin` は `internal-photos.pdf` と MD5 一致（同一ファイル、解析対象外）。

---

## 1. 届出モデル・識別子

| 項目 | 値 | 出典 |
|---|---|---|
| モデル名 | **TB710FU**（型番バリエーションなし。全書類で単一表記） | 全 PDF / label.pdf p.1 |
| 製品種別 | Portable Tablet Computer（携帯タブレット） | idx.html |
| FCC ID | **O57TB710FU**（Grantee Code: O57 / Product Code: TB710FU） | label.pdf p.1, user-manual.pdf p.10, idx.html |
| IC（ISED） | **10407A-TB710FU** | label.pdf p.1, user-manual.pdf p.10 |
| マシンタイプ | **ZAG6**（"machine type: ZAG6"、FCC SDoC の記述） | user-manual.pdf p.11 |
| 韓国 KC 認証番号 | **R-C-LVK-TB710FU**（기자재 명칭: 특정소출력무선기기） | user-manual.pdf p.23 |
| 日本 技適 | 「無線LAN/Bluetooth アダプター」として認証取得の記載あり。**認証番号の欄は空欄**（テキスト抽出上） | user-manual.pdf p.20 |
| メキシコ IFT | 欄はあるが**番号の記載なし**（Modelo: TB710FU, Equipo: Protable Tablet Computer ※原文ママ） | user-manual.pdf p.22 |
| パキスタン PTA | "PTA approved" の記載のみ（番号なし） | user-manual.pdf p.22 |
| ブラジル ANATEL | 告示文のみ（番号なし） | user-manual.pdf p.24 |
| オマーン TRA | ロゴのみ | user-manual.pdf p.24 |
| **CMIIT ID** | **記載なし**（全 PDF を検索、出現ゼロ） | - |
| 申請者 | Lenovo (Shanghai) Electronics Technology Co., Ltd（中国・上海） | idx.html, user-manual.pdf p.20 |
| 責任者（Responsible Party, US） | Lenovo (United States) Incorporated, 8001 Development Drive, Morrisville, NC 27560 / FCC@lenovo.com | user-manual.pdf p.11 |
| テスト機関 / TCB | SGS-CSTC Standards Technical Services (Suzhou) Co., Ltd. / SGS North America, Inc. | conducted-power.pdf p.1, idx.html |
| 報告書番号 | SUCR250600052502 Rev.01 | conducted-power.pdf 各ページ |
| Grant 日 / 申請日 | 2025-09-08 / 2025-07-31（6GHz 申請のみ 2025-08-01） | idx.html |

---

## 2. FCC Grant の構成（機器クラス別）

同一 FCC ID で 6 件の申請（Equipment Class 別）が存在。

| 申請 | Equipment Class | 周波数範囲 | 出力 (W) | Grant Notes | 最高SAR (body / simultaneous) |
|---|---|---|---|---|---|
| 1 | DSS - Part 15 Spread Spectrum Transmitter | 2402–2480 MHz | 0.076 | CC | 0.20 / 1.37 W/kg |
| 2 | Part 15 Low Power Transmitter Below 1705 kHz（WPT） | 0.111–0.145 MHz | （空欄） | CC | - |
| 3 | DTS - Digital Transmission System | 2402–2480 / 2412–2462 / 2422–2452 MHz | 0.059 / 0.139 / 0.062 | CC, MO | 0.68 / 1.37 W/kg |
| 4 | Part 15 Class B Computing Device Peripheral | - | - | CC | - |
| 5 | NII - Unlicensed NII TX | 5180–5825 MHz（20/40/80/160 MHz） | 0.108〜0.162 | CC, MO, ND（TPC/DFS） | 1.07 / 1.37 W/kg |
| 6 | 15E 6 GHz Low Power Indoor Client | 5955–7115 MHz（20/40/80/160/320 MHz） | 0.011〜0.065（**EIRP**） | CC, EP, MO | 0.68 / 1.37 W/kg |

出典: idx.html（Grant 全文）。特記:
- 全 Grant の共通注記「**Power Output listed is conducted**」（6 GHz のみ EP = EIRP）。
- Composite Device: Yes / Modular Equipment: Does not apply / Short-Term & Long-Term Confidentiality: Yes（短期は 2026-03-08 まで）。
- NII は TPC・DFS 対応（ND 注記）、DTS は 20/40 MHz、NII は 20/40/80/160 MHz、6 GHz は 20/40/80/160/**320 MHz** 対応と明記。
- 6 GHz は「Device 6 GHz operation is intended for indoor use only」。

---

## 3. ラベル資料（label.pdf p.1）

図版はベクタ。描かれている内容（目視確認）:

| 項目 | 記載 |
|---|---|
| 見出し | "USA (Including Canada)" 用ラベルと "USA" 用ラベルの 2 種を 1 ページに併記（青破線が貼付エリア指示） |
| モデル | Model: **TB710FU** |
| FCC ID | **FCC ID: O57TB710FU** |
| IC | **IC: 10407A-TB710FU**（USA/Canada 版のみ） |
| Factory ID | **Factory ID: XX**（可変フィールド、未確定値） |
| 製造元表示 | **Manufactured for Lenovo** |
| 製造国 | **Made in China** |
| 安全認証マーク | **cULus（UL Recognized, "US LISTED", E302338）** + "I.T.E." |
| カナダ干渉マーク | **CAN ICES(B)/NMB(B)**（USA/Canada 版のみ） |
| その他 | **ENERGY STAR** ロゴ（緑） |
| 定格入力 | ラベルには**記載なし**（マニュアル側に記載。§9 参照） |

→ 米国向けラベルは「FCC ID + IC + cULus + ICES + Energy Star」のみで、**CMIIT ID・KC・VCCI・CE 等は含まれない**（これらは他地域向けラベル／マニュアルで告知）。

---

## 4. 無線構成（WLAN / Bluetooth）

| 項目 | 内容 | 出典 |
|---|---|---|
| WLAN 対応規格 | 802.11a/b/g/n/ac/ax/**be（Wi-Fi 7 / EHT）** | conducted-power.pdf（Mode 列） |
| 帯域幅 | 2.4G: 20/40 MHz、5G: 20/40/80/160 MHz、6G: 20/40/80/160/**320 MHz** | conducted-power.pdf, idx.html |
| Wi-Fi 7 / 6E | **両方対応**。6 GHz は 802.11be EHT320 まで測定あり（U-NII-5〜8）。6 GHz は Low Power Indoor Client（屋内限定） | conducted-power.pdf p.16–21, idx.html |
| アンテナ構成 | **2 本（ANT0 / ANT1 = chain0 / chain1）の 2×2 MIMO**。内部写真のアンテナ配置図に "2.4G/5G/6G/wifi 7 chain0 47*19.5mm²" / "chain1 47*19.5mm²" と明記 | internal-photos.pdf p.2 |
| Bluetooth | BR/EDR（GFSK, π/4DQPSK, 8DPSK）+ **LE 1M / LE 2M**。**Ant1 / Ant2 の 2 アンテナ**で測定（WLAN アンテナ兼用） | conducted-power.pdf p.22 |
| BT MIMO | 表なし（MIMO 評価は WLAN のみ） | conducted-power.pdf p.22 |
| チップ / モジュール型番 | **記載なし**。全テキスト PDF に Qualcomm/MediaTek/Broadcom 等の社名・型番の記述はゼロ。内部写真はシールド缶で覆われ、画像解像度（最大 1250×777 px）では刻印が判読不可 | - |
| アンテナ本数の合計 | WLAN/BT 共用 2 本 + WPT コイル 1（別途） | antenna-datasheet.pdf, antenna-justification.pdf |

補足: 2.4 GHz の MIMO 表は 802.11n/ax/be のみ（802.11b/g は SISO）。5 GHz・6 GHz の MIMO 表も n/ac/ax/be のみ。

---

## 5. 周波数帯別 最大送信電力（Conducted, Appendix E）

単位 dBm（Average）。「Tune-up」は規定の上限値。

### 5.1 2.4 GHz（2400–2483.5 MHz）

| パス | 最大実測 | Tune-up | モード / CH / 周波数 | 出典 |
|---|---|---|---|---|
| Ant1 | **21.42** | 22.00 | 802.11b / CH6 / 2437 MHz | p.2 |
| Ant2 | **21.32** | 22.00 | 802.11b / CH11 / 2462 MHz | p.3 |
| MIMO（2×2） | **18.00** | 19.00 | 802.11n HT20 / CH11 / 2462 MHz | p.3 |

（参考: 802.11g 15.38、11n HT20 15.17、11n HT40 14.88、11ax HE20 14.38、11be EHT20 14.47 dBm が Ant1 の最大級）

### 5.2 5 GHz（U-NII-1 / 2A / 2C / 3）

| 帯域 | 周波数 | Ant1 | Ant2 | MIMO | Tune-up（MIMO） | 最大時のモード |
|---|---|---|---|---|---|---|
| U-NII-1 | 5150–5250 MHz | 18.52 | 18.30 | **20.78** | 21.50 | 802.11be EHT80 / 5210 MHz |
| U-NII-2A | 5250–5350 MHz | 19.01 | 19.10 | **21.15** | 21.50 | EHT80 / 5290 MHz |
| U-NII-2C | 5470–5725 MHz | 18.80 | 18.80 | **21.17** | 21.50 | EHT80 / 5610 MHz |
| U-NII-3 | 5725–5850 MHz | 19.85 | 19.30 | **22.09** | 22.50 | EHT40 / 5795 MHz |

- SISO（Ant1）の最大は主に 802.11a（U-NII-3: 5765 MHz で 19.85 dBm）。
- 出典: Ant1 = p.4–7、Ant2 = p.8–11、MIMO = p.12–15。

### 5.3 6 GHz（U-NII-5〜8、Wi-Fi 6E/7）

| 帯域 | 周波数 | Ant1 | Ant2 | MIMO | Tune-up（MIMO） | 最大時のモード |
|---|---|---|---|---|---|---|
| U-NII-5 | 5925–6425 MHz | 17.82 | 18.17 | **21.01** | 22.00 | 802.11be EHT160 / 6345 MHz |
| U-NII-6 | 6425–6525 MHz | 14.55 | 15.06 | **17.82** | 19.00 | EHT320 / 6425 MHz |
| U-NII-7 | 6525–6875 MHz | 15.34 | 15.11 | **18.11** | 19.00 | EHT320 / 6535・6745 MHz |
| U-NII-8 | 6875–7125 MHz | 13.31 | 13.43 | **16.17** | 17.00 | EHT20 / 6985 MHz |

- 出典: Ant1 = p.16–17、Ant2 = p.18–19、MIMO = p.20–21。
- 320 MHz チャネル（ch95=6425、ch117=6535、ch159=6745）はサブバンド境界をまたぐため、表の所属帯域は概略。
- 6 GHz は帯域が上がるほど電力が低下（U-NII-8 は U-NII-5 より約 5 dB 低い）。

### 5.4 Bluetooth（2400–2483.5 MHz）

| パス | 変調 | 最大実測 | Tune-up | 出典 |
|---|---|---|---|---|
| Ant1 | GFSK（BR） | **17.23** | 18.00 | p.22 |
| Ant1 | π/4DQPSK | 14.03 | 15.00 | p.22 |
| Ant1 | 8DPSK | 13.86 | 14.00 | p.22 |
| Ant1 | BLE 1M / 2M | 14.99 / 14.95 | 15.00 | p.22 |
| Ant2 | GFSK（BR） | **16.88** | 17.50 | p.22 |
| Ant2 | π/4DQPSK / 8DPSK | 13.85 / 13.03 | 14.00 / 13.50 | p.22 |
| Ant2 | BLE 1M / 2M | 14.63 / 14.76 | 15.00 | p.22 |

（CH0=2402, CH39=2441, CH78=2480 MHz）

### 5.5 EIRP 推定（参考計算：最大 conducted + データシート利得）

| 帯域 | 最大 conducted (MIMO) | 利得 | EIRP 推定 | 参考: Grant 出力 |
|---|---|---|---|---|
| 2.4 GHz | 21.42 dBm | −4.5 dBi | 16.92 dBm（0.049 W） | 0.139 W（=21.43 dBm, conducted） |
| U-NII-1 | 20.78 | −5.5 | 15.28 dBm（0.034 W） | 0.112 W（20.49 dBm） |
| U-NII-2A | 21.15 | −5.5 | 15.65 dBm（0.037 W） | 0.130 W（21.14 dBm） |
| U-NII-2C | 21.17 | −5.5 | 15.67 dBm（0.037 W） | 0.133 W（21.24 dBm） |
| U-NII-3 | 22.09 | −5.5 | 16.59 dBm（0.046 W） | 0.162 W（22.09 dBm） |
| U-NII-5 | 21.01 | −6.0 | 15.01 dBm（0.032 W） | 0.065 W EIRP（18.13 dBm）※ |
| U-NII-8 | 16.17 | −6.0 | 10.17 dBm（0.010 W） | 0.011 W EIRP（10.41 dBm） |

**整合性メモ（推定）**: 2.4 G/5 G の Grant 出力は本表の conducted 最大値とほぼ完全一致（例: 22.09 dBm = 0.162 W）。一方 6 GHz の Grant は EIRP 表記で、データシート利得 −6 dBi を単純適用すると約 3 dB（2 倍）低くなる。Grant 側は実効利得 約 −3 dBi 相当で計算されている可能性がある（**要確認**。PD レポート／6E テストレポートに EIRP 算出根拠があるはず）。

---

## 6. アンテナ

### 6.1 データシート（antenna-datasheet.pdf）

| 項目 | 内容 | 出典 |
|---|---|---|
| 文書名 | Antenna Reports（Sample confirmation / 样品确认书） | p.1 |
| 会社 / モデル | Company: Lenovo / Model name: TB710FU / Issue date: 2025.06.12 | p.1 |
| 測定機関 | SPEED（ETS-LINDGREN）Lab（校正日 2025/06/10） | p.2 |
| アンテナメーカー | **Huizhou Speed Wireless Technology Co., Ltd.**（恵州、広東省） | p.2 |
| 住所 | No.SX-01-02 Shangxia Section, Hi-tech District of East-river, Huizhou, Guangdong, P.R.China | p.2 |
| 型番（Part Number） | **P805 Antenna** | p.2 |
| アンテナ種別 | **Cavity antenna**（キャビティ型、金属筐体の共振空洞を利用） | p.2, p.5 |
| 対応機能 | WiFi 2.4G / 5G / 6E / **7**（2.4–2.5 GHz、5.15–5.85 GHz、5.92–7.12 GHz）+ Bluetooth 2.4G | p.2 |
| 測定方法 | 電波暗室、3D スキャン、最高値を報告 | p.2 |

### 6.2 利得（antenna-datasheet.pdf p.5）

| 帯域 | 周波数 | ANT0 | ANT1 | 種別 |
|---|---|---|---|---|
| WiFi 2.4G | 2400–2483.5 MHz | **−4.5 dBi** | −4.5 dBi | Cavity |
| WiFi 5G | 5150–5250 MHz | **−5.5 dBi** | −5.5 dBi | Cavity |
| WiFi 5G | 5250–5350 MHz | −5.5 dBi | −5.5 dBi | Cavity |
| WiFi 5G | 5470–5725 MHz | −5.5 dBi | −5.5 dBi | Cavity |
| WiFi 5G | 5725–5850 MHz | −5.5 dBi | −5.5 dBi | Cavity |
| BT | 2400–2483.5 MHz | −4.5 dBi | −4.5 dBi | Cavity |
| WiFi 6G | 5925–7125 MHz | **−6.0 dBi** | −6.0 dBi | Cavity |

- **利得が負値**（筐体損失を含む実測値と解される）。ANT0/ANT1 は同一特性。
- パターン測定: ANT0/ANT1 各 2.4G 2412/2442/2472、5G 5180/5745/5805、6E 5925/6500/7100 MHz（p.6–15、画像）。
- 寸法図: ANT0 = p.3、ANT1 = p.4（mm 単位）。

### 6.3 アンテナ位置・搭載（internal-photos.pdf p.2 の配置図）

| 項目 | 内容 |
|---|---|
| WLAN/BT アンテナ | 筐体上端側に 2 本（chain0 / chain1）。各 **47 × 19.5 mm²** |
| 基板寸法 | 193 mm × 233.38 mm（図中）、外周 344.4 mm、アンテナ端から 7.5 mm 等の寸法指示 |
| WPT | 上端に **WPT コイル／モジュール**（"WPT" ラベル、コネクタ接続の小基板）。4 つの EUT すべてで WPT 部を明示（p.2, 6, 10, 14） |
| GPS / NFC | **記載・図示なし**（本申請は WLAN/BT/WPT のみ。GPS/NFC の記載は全書類にゼロ） |

### 6.4 WPT アンテナ（antenna-justification.pdf p.1）

| 項目 | 内容 |
|---|---|
| 文書 | Justification statement for Antenna（FCC宛、FCC ID: O57TB710FU） |
| 主張 | EUT は**放射測定のみ**で適合を示すため、追加のアンテナ利得資料は不要 |
| アンテナ種別 | **Loop Antenna** |
| 動作周波数 | **110 kHz – 145 kHz** |
| 外形寸法 | "Refer to internal photos" |

---

## 7. SAR / PD（Power Density）

| 項目 | 値 | 出典 |
|---|---|---|
| FCC 1g SAR（Body-worn, WLAN+BT） | **1.37 W/kg**（Limit 1.6 W/kg） | user-manual.pdf p.19 |
| Chile 1g SAR（Body-worn） | 1.37 W/kg | user-manual.pdf p.19 |
| EU/UK 10g SAR（Body-worn 0 mm） | **1.43 W/kg**（Limit 2.0 W/kg） | user-manual.pdf p.5 |
| EU/UK 10g SAR（Limb 0 mm） | 1.43 W/kg（Limit 4.0 W/kg） | user-manual.pdf p.5 |
| Grant 記載 SAR（DSS） | body 0.20 / simultaneous 1.37 W/kg | idx.html |
| Grant 記載 SAR（DTS） | body 0.68 / simultaneous 1.37 W/kg | idx.html |
| Grant 記載 SAR（NII） | body 1.07 / simultaneous 1.37 W/kg | idx.html |
| Grant 記載 SAR（6XD） | body 0.68 / simultaneous 1.37 W/kg | idx.html |
| **PD（Power Density）値** | **本 6 ファイルには数値記載なし**。`FCC_PD Report` / `Appendix B ..._PD` は未ダウンロード | - |
| 韓国向け試験条件 | 人体から **1.5 cm** 離隔で胴体 SAR 試験 | user-manual.pdf p.23 |

---

## 8. WPT（ワイヤレス給電）

| 項目 | 値 | 出典 |
|---|---|---|
| 方式 | 磁界結合（Loop アンテナ、110–145 kHz） | antenna-justification.pdf p.1 |
| 周波数 | **111–145 kHz**（EU 表記）／110–145 kHz（正当性説明）／0.111–0.145 MHz（Grant） | user-manual.pdf p.4, antenna-justification.pdf p.1, idx.html |
| 最大放射 | **25.51 dBμV/m @ 10 m** | user-manual.pdf p.4 |
| 出力（W） | **記載なし**（Grant の Output 欄も空欄） | idx.html |
| 用途 | ペン（スタイラス）の充電領域（"Pen charging area"） | user-manual.pdf p.2 |
| 関連レポート | FCC WPT Test Report / FCC WPT MPE Test Report（未取得） | idx.html |

---

## 9. 筐体・基板・電源・付属品

### 9.1 製品仕様（user-manual.pdf）

| 項目 | 内容 | 出典 |
|---|---|---|
| 外形・構成 | タブレット。Volume / Power ボタン、Microphone、Front/Rear camera、Flash、Speaker、USB-C、Keyboard connector、**Pen charging area** | p.2 |
| 充電 | USB PD、**15 W 以上**の充電器を推奨。入力範囲 **15–50 W** | p.6 |
| 最大 VDM 定格 | **11 V / 6.2 A（68 W）** | p.6 |
| 定格入力（韓国表記） | **5–11 V, 4.5 A** | p.23 |
| 電池 | **DC 3.91 V**（battery） | p.23 |
| 構成品 | 本体、直流電源装置、USB ケーブル、Pen（optional） | p.23 |
| 印刷物番号 | 7011AA006402 / MC（Quick Start Guide, © Lenovo 2025, V1.0_20250708） | p.7 |

### 9.2 基板・内部構造（internal-photos.pdf、画像目視）

| 項目 | 内容 | 出典 |
|---|---|---|
| EUT バリエーション | **EUT1〜EUT4 の 4 種**（各 EUT で WPT 部を明示） | p.1, 5, 9, 13 |
| 主板 | 黒色多層基板。**シールド缶**（金属キャン）で主要 IC 部を覆う | p.3, 7, 11, 15 |
| サブ基板 | USB-C コネクタ基板（独立小型基板、pogo/フレキ接続） | p.3 下段 |
| WPT モジュール | 小型基板（コネクタ + コイル、シルク "WPT" / "LV5080" 様の刻印） | p.3 上段 |
| その他 | カメラモジュール、バッテリコネクタ、同軸/FPC 接続、キーボード pogo ピン | 各ページ |
| **チップ型番** | **判読不可**（画像が 944×708〜1250×777 px、シールド缶で覆われているため刻印の読み取り不可） | - |

### 9.3 外部写真・同梱アクセサリ（external-photos.pdf）

| ページ | 内容 |
|---|---|
| 1–6 | 本体外観（各面、EUT バリエーション） |
| 7 | AC アダプタ **MC-451（Chenyang）** / **MC-451（Acbel）**（AC POWER SUPPLY、NOM マーク等） |
| 8 | AC アダプタ **SLQ-A273A（Saibao）** / **JWUB1931-L20H（Juwei）** |
| 9 | **AP600U**（Lenovo スタイラスペン）/ **KB710U**（キーボード + キックスタンドケース、pogo 接続） |

→ EUT1〜EUT4 は「本体＋同梱アダプタ／ペン／キーボード」の組合せ違いと解される。ペン・キーボードは無線機能の記載なし（ペンは WPT 受電）。

---

## 10. 規制表示・周波数表（マニュアル）

### 10.1 EU/UK 最大電力表（user-manual.pdf p.4）

| 帯域 | 最大電力 |
|---|---|
| WLAN 2400–2483.5 MHz | < 20 dBm |
| WLAN 5150–5250 MHz | < 20 dBm |
| WLAN 5250–5350 MHz | < 20 dBm |
| WLAN 5470–5725 MHz | < 20 dBm |
| WLAN 5725–5850 MHz | < 14 dBm |
| WLAN 6E 5945–6425 MHz | < 20 dBm |
| Bluetooth 2400–2483.5 MHz | < 14 dBm |
| WPT 111–145 kHz | 25.51 dBμV/m@10 m |

- 屋内限定: 5250–5350 MHz、5945–6425 MHz（EU/UK）。
- **EU の 6 GHz は 5945–6425 MHz のみ**（FCC は 5955–7115 MHz）。地域差あり。

### 10.2 韓国向け周波数表（user-manual.pdf p.23）

| 無線 | モード | 帯域 |
|---|---|---|
| WLAN | 802.11b/g/n | 20M: 2412–2472 |
| WLAN | 802.11n | 40M: 2422–2462 |
| WLAN | 802.11a/n/ac | 20M: 5180–5320 / 5500–5825 |
| WLAN | 802.11n/ac | 40M: 5190–5310 / 5510–5795 |
| WLAN | 802.11ac | 80M: 5210–5290 / 5530–5775 |
| BT | BR/EDR & LE 1M | 2402–2480 |
| BT | LE 2M | 2404–2478 |

（※韓国表は Wi-Fi 6E/7 の記載なし＝韓国向けは 2.4/5 GHz のみの整理）

### 10.3 その他の記載

- FCC Part 15 Subpart B, C, E 適合、Class B。5.925–7.125 GHz 帯での無人航空機（UAS）制御・通信は禁止（p.10）。
- カナダ: RSS-247、RSS-102 Issue 6 Section 5。5150–5250 MHz は屋内限定（p.10）。
- 日本: 2.4 GHz FH 方式、干渉距離 約 80 m。W52/W53 は屋内限定（p.20–21）。
- 無線 LAN/Bluetooth アダプタは「Lenovo (Shanghai) Electronics Technology Co., Ltd」名義で認証取得（p.20）。

---

## 11. 未取得・要確認事項

1. **PD（Power Density）レポート**（`FCC_PD Report`, `Appendix B ..._PD`）: 未ダウンロード。6 GHz の PD 値・測定距離はここに記載。
2. **SAR レポート本体**（`Test report for SAR`, `Appendix B Detailed Test Results`）: 未取得。部位別・モード別 SAR の内訳はここ。
3. **6E テストレポート（part1–6）**: EIRP 算出根拠（アンテナ利得の扱い）を確認する必要。§5.5 の 3 dB 差の原因。
4. **Block Diagram / Schematics / BOM / Operation Description / Tune up**: idx.html 上は "Metadata only"（非公開）。**チップ型番・シールド構成・チューニング値はここに記載**。現状の公開資料からは特定不能。
5. **CMIIT ID**: 中国向け資料が無いため確認不能（本 FCC 提出物には記載なし）。
6. 日本技適番号: マニュアル p.20 の表で「認証番号」欄が空。原本（PDF）では図中に埋め込まれている可能性あり（テキスト抽出では欠落）。

---

## 12. 出典対応表

| 記載内容 | ファイル | ページ |
|---|---|---|
| モデル・FCC ID・IC・UL・ICES・Energy Star | label.pdf | p.1 |
| EU 電力表・SAR(EU)・WPT 周波数 | user-manual.pdf | p.4（冊子 p.3） |
| EU/UK 10g SAR 1.43 W/kg | user-manual.pdf | p.5（冊子 p.4） |
| 充電 15–50 W、VDM 11V/6.2A | user-manual.pdf | p.6（冊子 p.5） |
| FCC ID / IC / Part15 B,C,E | user-manual.pdf | p.10（冊子 p.7 相当） |
| machine type ZAG6、SDoC | user-manual.pdf | p.11 |
| FCC 1g SAR 1.37 W/kg | user-manual.pdf | p.19 |
| 日本 技適表 | user-manual.pdf | p.20 |
| 韓国 KC・定格・周波数表 | user-manual.pdf | p.23 |
| メキシコ/パキスタン/ナイジェリア | user-manual.pdf | p.22 |
| アンテナ仕様・メーカー・型番 | antenna-datasheet.pdf | p.2 |
| アンテナ利得表 | antenna-datasheet.pdf | p.5 |
| アンテナ寸法図 | antenna-datasheet.pdf | p.3–4 |
| WPT ループアンテナ 110–145 kHz | antenna-justification.pdf | p.1 |
| 2.4 GHz conducted | conducted-power.pdf | p.2–3 |
| 5 GHz conducted（Ant1/Ant2/MIMO） | conducted-power.pdf | p.4–15 |
| 6 GHz conducted（Ant1/Ant2/MIMO） | conducted-power.pdf | p.16–21 |
| Bluetooth conducted | conducted-power.pdf | p.22 |
| Grant 出力・SAR・申請情報 | idx.html | - |
| アンテナ配置・WPT 位置・基板 | internal-photos.pdf | p.2–3 ほか |
| AC アダプタ・ペン・キーボード | external-photos.pdf | p.7–9 |

---

### 付記（解析上の注意）

- conducted-power.pdf の表は 1 行が折り返される箇所があり、本ファクトシートの数値は「同一行に周波数と電力が揃う行」のみを集計した最大値。取りこぼしの可能性は低いが、±0.01 dB 程度の差はあり得る。
- アンテナ利得が負値である点、6 GHz Grant が EIRP 表記である点は、PD/EIRP 計算の前提に関わるため、PD レポート入手後に再確認すること。
