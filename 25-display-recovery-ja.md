# 25. 黒画面からの復帰（suspend/resume でディスプレイを再初期化）

## 症状

- ときどき**内蔵パネルが真っ黒**になる（バックライトは点いているが描画されない）
- 発生しやすい場面: USB-C DP の抜き差し後、起動直後など
- ログ: `gnome-shell: Page flip failed: drmModeAtomicCommit: 無効な引数です` /
  `dsi_err_worker: MDP FIFO underflow, sw_reset skipped (TB710FU)`
- 以前は**再起動が必要**だった

## 発見（ユーザー報告）

**suspend → 復帰**を 1 回行うだけで黒画面から復帰できる。
レジューム時にディスプレイパスが再初期化されるため。

## 自動化（実測で確認）

RTC のウェイクアラームを使って、ワンコマンドで suspend/resume を回せる:

```bash
sudo /usr/local/sbin/tb-screen-reset      # 既定 2 秒
sudo /usr/local/sbin/tb-screen-reset 4    # 秒数指定
```

中身は `rtcwake -m mem -s <秒>`。実測:

```
PM: suspend entry (s2idle)  23:50:52
PM: suspend exit            23:51:00   （RTC で自動復帰）
```

- `mem_sleep = s2idle`（既存設定）で動作
- 約 8 秒で復帰し、**ログアウトしない**（セッション・アプリは維持）
- 復帰時に WiFi が一瞬切れて再接続する（数秒）
- 画面が正常なときに実行しても、単に 8 秒スリープするだけ

## 使い方まとめ（ディスプレイ関連）

| 症状 | コマンド |
|---|---|
| 画面が黒い（描画されない） | `sudo /usr/local/sbin/tb-screen-reset` |
| 回転した（ペンの位置がずれる） | `sudo /usr/local/sbin/tb-rotate-sync` |

スクリプトは `tools/steamos/display/tb-screen-reset` と `tools/steamos/rotation/` に保存。

---

## 追加検証: ログイン時の黒画面には効かない（2026-11-04 19:15）

- 自動ログインを無効化 → GDM グリーターでログイン → **黒画面**（従来と同じ、GDM→ユーザーセッションの
  DRM 引き継ぎ問題）
- この状態で `tb-screen-reset`（suspend/resume）を実行 → 復帰せず、そのまま**リブート**が走った
- 電源ボタン操作後にデスクトップが表示（＝**再起動で復帰**したのと同じ）

**結論**: `tb-screen-reset` は「起動後・ホットプラグ後の黒画面」には有効だが、
**ログイン直後の黒画面（グリーター→セッション引き継ぎ失敗）には効かない**。
この場合は再起動が必要。

現在は **自動ログイン無効（GDM ログイン画面）で運用**し、ログイン後に黒くなった場合は
再起動で対処する方針（ユーザー判断）。
