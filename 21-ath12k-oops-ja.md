# 21. フリーズ/ブラックアウトの原因は ath12k（WiFi）のカーネル Oops

## 症状

- 作業中に突然 **画面がブラックアウトして操作不能**（何も表示されない）
- WiFi・SSH も応答しなくなり、**電源長押し以外で復帰しない**
- 2026-11-02 23:56（scp 中）と 2026-11-03 00:23（GNOME 設定でスケール変更中）の 2 回発生
- 画面が固まる直前に GNOME 設定や表示の変更をしていたため、当初は「125% スケーリングが原因」に見えた

## 真因（ジャーナルで確認）

復帰後の `journalctl -b -1` に **カーネル Oops** が残っていた。

```
Workqueue: ath12k_tb_poll ath12k_tb710fu_ce_poll_work [ath12k]
pc : netif_receive_skb_list_internal+0x68/0x2d0
Call trace:
  netif_receive_skb_list_internal+0x68/0x2d0
  gro_receive_skb+0x290/0x358
  ieee80211_rx_napi+0x90/0xe4 [mac80211]
  ath12k_dp_rx_deliver_msdu+0xb8/0xdc [ath12k]
  ...
Internal error: Oops: 0000000096000044 [#1] SMP
```

- TB710FU では **CE 割り込みが来ない**ため、作者のカーネルは
  `ath12k_tb710fu_ce_poll_work` という**20ms 周期の遅延ワークで RX をポーリング**している
  （`drivers/net/wireless/ath/ath12k/core.c`, `ATH12K_TB710FU_POLL_MS=20`, `BUDGET=64`）
- このワークは process コンテキストで BH を disabled にして `ath12k_dp_service_srng()` を呼ぶが、
  通常の NAPI/softirq 経路と**同じ RX リングを競合**して処理する構造
- skb リストが壊れて `netif_receive_skb_list_internal` で Oops → そのままハング
- **WiFi の通信量が多いほど踏みやすい**（scp 中の 23:56 も同一起因と推定）
- スケーリング 125% は直接の原因ではなかった（変更直後にたまたまクラッシュした）

## 対策（現状の運用）

1. **大きいファイル転送は WiFi を使わない** — USB NCM（PC 接続）経由にする
   （`ssh root@172.16.42.1`、ホスト側 172.16.42.2）
2. WiFi は通常利用（Web・SSH 程度）なら概ね安定。負荷の高い操作（pacman の大量ダウンロード、
   scp、動画ストリーミング等）はクラッシュのリスクあり
3. **復旧手順**: 電源 15 秒長押し → 再起動。
   再起動後に画面設定が原因だった場合は
   `rm -f /home/arch/.config/monitors.xml && systemctl restart gdm`
4. 画面を大きくしたい場合は**分数スケーリングではなく文字サイズ**を使う（安全）:
   `gsettings set org.gnome.desktop.interface text-scaling-factor 1.25`
   （GNOME 設定 → アクセシビリティ → 大きな文字 でも可）
   なお `DSI-1` のモードは **3200x2000 の 1 つだけ**なので「解像度を下げる」選択肢は無い

## 恒久対策の候補（未着手）

- ath12k の TB710FU ポーリングを **NAPI/softirq と排他**にする（ロック追加、または
  `napi_schedule()` 経由で既存 NAPI に載せる）パッチを書く
- ポーリング周期を遅くする（`poll_ms=50` 等）実験 — ただし現状はモジュールパラメータ化されておらず、
  ソース変更＋再ビルドが必要
- 最悪の場合の運用回避: WiFi を使わず USB NCM / USB-Ethernet を使う

## 教訓

- 「画面が黒くなった」ときは**画面設定を疑う前に** `journalctl -b -1` を必ず見る
  （今回は Oops が残っていて、原因が WiFi ドライバだと分かった）
- カーネル Oops はユーザー空間からは回復できないので、電源長押しが必要
