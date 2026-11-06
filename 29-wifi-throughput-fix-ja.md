# 29. WiFi 下り速度の修正（ath12k の RX A-MPDU 拒否）— 2026-11-06

## 症状

- タブレットの WiFi 実効速度が **Download 18〜30 Mbps** しか出ない
- 一方 **Upload は 57〜174 Mbps** 出る（非対称）
- 同じ回線・同じサーバー（fdcservers.net Tokyo, id 28910, Ookla）の **スマホは Download 348 / Upload 351 Mbps**
- リンク自体は良好: VHT 80MHz 2x2・**866 Mbps**・信号 -35 dBm・リトライ 0

## 調査

1. **省電力**: `iw dev wlp1s0 get power_save` が **on** → off で Upload は改善するが Download は ~30 Mbps のまま
2. **A-MPDU エラー**: 起動中に `unable to perform ampdu action 0 ... ret -95` が 200〜300 回
3. **ドライバのソースを確認**（作者の TB710FU パッチ）:
   - `drivers/net/wireless/ath/ath12k/mac.c` に
     `/* acm53: accept RX block-ack sessions when set (0 = the old TB refusal). */`
     とあり、**デフォルト (tb_rx_ampdu=0) では RX の A-MPDU セッションを意図的に拒否**していた
   - RX 集約が無いため下りだけスループットが伸びない、という構造だった

## 修正

```
# /etc/modprobe.d/ath12k-tb710fu.conf
options ath12k tb_poll_off=1 tb_rx_ampdu=1
```

- `tb_poll_off=1` は従来どおり（CE ポーリング競合による Oops 回避）
- `tb_rx_ampdu=1` を追加（実行時も可: `echo 1 > /sys/module/ath12k/parameters/tb_rx_ampdu` → 再接続）
- あわせて省電力を無効化（`/etc/NetworkManager/conf.d/wifi-powersave-off.conf` で `wifi.powersave = 2`）

## 結果（実測・Ookla 公式 CLI、同一サーバー）

| 計測 | Download | Upload |
|---|---|---|
| 修正前 | 22.7 Mbps | 159 Mbps |
| 修正後 1 回目 | **393.0 Mbps** | 346.6 Mbps |
| 修正後 2 回目 | **319.9 Mbps** | 282.3 Mbps |
| スマホ（参考） | 348 Mbps | 351 Mbps |

- パケットロス 0%・A-MPDU は `accepted RX A-MPDU tid ...` として受理されることを確認
- → **スマホと同等の速度**に回復

## 注意

- RX A-MPDU を有効にすると HW REO の並び替えに起因する TCP の out-of-order が出る可能性が
  作者コメントにある（必要なら `tb_sw_reorder=1` を付けてロードし、mac80211 側で並び替え）
- 速度改善により、Thorium（VA-API HW デコード）での YouTube 再生のカクつきも解消する見込み
