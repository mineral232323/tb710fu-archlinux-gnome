# 24. 画面回転とタッチ/ペンの追従（2026-11-03 夜）

## 症状

- GNOME 設定 → ディスプレイ → 向き の**回転自体は動く**（表示は縦/横に回る）
- しかし**タッチ・ペンの座標が回転に追従しない**（縦にすると上下左右がずれる）

## 原因

- mutter 51（GNOME Wayland）は、この環境では**タッチ/ペン入力に出力の回転変換を適用してくれない**
  （udev 分類は正しい: touchscreen に `ID_INPUT_TOUCHSCREEN=1`、ペンに `ID_INPUT_TABLET=1`）
- NVT ドライバの `/proc/panel_direction` は**エッジ誤タッチ（グリップ）用の設定**で、
  座標回転には効かない（値 1/3 を試しても挙動が変わらないことを確認）
- ドライバ側にもソフト回転処理は無い（生の座標をそのまま report している）

## 解決策（ve: libinput 校正マトリクス）

libinput の `LIBINPUT_CALIBRATION_MATRIX` を udev ルールで与えると、タッチ/ペンの座標が回転する。

- 90°（縦: monitors.xml の `rotation=left` / mutter transform=1）用:
  `0 -1 1 1 0 0`（x' = 1 - y, y' = x）
- 0°（横）用: `1 0 0 0 1 0`（恒等）
- 180°用: `-1 0 1 0 -1 1`
- 270°用: `0 1 0 -1 0 1`

### 現在の状態（動作確認済み）

- 縦向き: 上記マトリクスで**タッチ・ペンとも位置が合う**（ユーザー確認）
- 設定は以下に保存:
  - `/etc/udev/rules.d/60-tb-rotation.rules`（touchscreen / tablet 両方にマトリクス）
  - `/home/arch/.config/monitors.xml`（`<rotation>left</rotation>` で縦を維持）
- **マトリクス変更は libinput のデバイス再初期化が必要**（セッション再起動 or 再起動で反映）

### スクリプト（`tools/steamos/rotation/`）

- `tb-apply-matrix <0|1|2|3>`: udev ルールを書き換え + udevadm 再読込 + NVT ドライバの unbind/bind を試行
- `tb-rotate-watch`: mutter の transform を 2 秒毎に監視して `tb-apply-matrix` を呼ぶ（systemd user unit 付き）

## 未解決・注意点

1. **横向き（transform 0）では、ペンは正しいがタッチだけ逆になる**現象を確認
   （同じマトリクスでは両立しない → **touchscreen と tablet(ペン) で別マトリクス**が必要な可能性）
2. `tb-apply-matrix` の **unbind/bind 方式は危険**:
   libinput が udev 変更を再読込せず、unbind 後に bind が失敗してタッチが消えることがある
   （再起動で復旧。現在 `tb-rotate-watch` は **disable 済み**）
3. 恒久対策案:
   - touchscreen / tablet で別々のマトリクスを持ち、向きごとに組み合わせを実測して確定
   - NVT ドライバに**ソフト回転の sysfs**（例: `/sys/module/nvt_36xxx/parameters/rotation`）を追加して
     座標変換をドライバ内で行う（再初期化不要になり、自動切替が安全にできる）
   - もしくは mutter 側で回転時にタッチ変換が効くよう、入力デバイスの出力関連付けを調査

## 現在の運用

- **縦向き（portrait）で運用**。タッチ・ペンとも位置が合っている状態
- 横向きに戻す場合は、`tb-apply-matrix 0` を実行してからセッション再起動が必要（タッチの校正は要調整）
