# 30. Thorium + qcom-va-driver + patched iris でブラウザの HW 動画デコード成功 — 2026-11-06

## 結論

**Thorium Browser（Chromium 系フォーク）で VA-API のハードウェアデコードが動作した。**
YouTube も `/dev/video0`（Iris Decoder）を使い、CPU 負荷が大幅に低下（ソフトデコード時 ~110% → 約 30%）。

Arch の純正 Chromium は VA-API が組み込まれておらず（`libva` をロードしない）、Firefox は
`iris-vaapi` の SOURCE_CHANGE タイムアウトで不可だったが、**Thorium の arm64 ビルドには
VA-API が組み込まれている**ことが勝因。

## 必要なピース（3 つ）

| ピース | 状態 |
|---|---|
| **qcom-va-driver**（VA-API バックエンド） | `/usr/lib/dri/qcom_drv_video.so`（v1.1.1、自前ビルド） |
| **パッチ済み iris**（VA-API 用 5 パッチ） | `/usr/lib/modules/7.2.6-tb710fu/.../qcom-iris.ko`（sha 先頭 `76d05512…`） |
| **Thorium**（VA-API 入り Chromium） | `/opt/chromium.org/thorium/thorium`、ラッパー `/usr/local/bin/thorium` |

## 重要な発見

パッチ前の iris では VA-API クライアントがこう失敗していた:

```
iris-vaapi: S_CTRL DISPLAY_DELAY (Iris decode-order patch required): Invalid argument (VA status 0x1)
vaBeginPicture failed, VA error: operation failed
```

→ まさに **decode-order 出力パッチ**（`work/arch/iris-va-patches/0001…`）が必要だった。
パッチ版に差し替えた後はエラーが消え、VA-API デコードが動作した。

## Thorium のインストール手順（arm64）

1. [Thorium-Raspi](https://github.com/Alex313031/Thorium-Raspi) のリリースから **arm64 .deb** を取得
   （Raspberry Pi 3B+/4B/400 向け = aarch64。SM8650 でも動作）
2. 展開して配置:

```bash
cd /tmp && mkdir thx && cd thx
ar x thorium-browser_<ver>_arm64.deb
tar -xf data.tar.xz -C /          # /opt/chromium.org/thorium に展開される
```

3. ラッパー `/usr/local/bin/thorium`（VA-API を有効にして起動）:

```sh
#!/bin/sh
export LIBVA_DRIVER_NAME=qcom
exec /opt/chromium.org/thorium/thorium \
  --ozone-platform=wayland \
  --enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL \
  --ignore-gpu-blocklist "$@"
```

4. デスクトップエントリ `/usr/share/applications/thorium.desktop`
   （`Exec=/usr/local/bin/thorium %U`）

## 検証結果

- `thorium://gpu`: **Video Decode: Hardware accelerated**
- `/dev/video0` を **thorium プロセスが open**（`fuser` で確認）
- VA-API エラーなし（`iris-vaapi` のタイムアウト・`vaBeginPicture` 失敗が消えた）
- ローカル 1080p60 H.264 / 1080p VP9 再生: HW デコード（CPU 38% / 21%）、滑らか
- YouTube: HW デコードで再生（WiFi 速度修正後はカクつきも解消）

## 注意・運用

- **カーネル/モジュールを再ビルドすると iris パッチが消える**。その際は
  `work/arch/iris-va-patches/` の 5 パッチを再適用して `qcom-iris.ko` を作り直す
  （在庫版のバックアップは実機 `/root/qcom-iris.ko.bak`、sha 先頭 `043d09…`）
- Thorium の更新は .deb を取り直して同じ手順で展開するだけ
- ラッパーで `LIBVA_DRIVER_NAME=qcom` を渡すため、VA-API を使う他アプリ（mpv/ffmpeg 等）には
  別途同環境変数が必要（グローバル設定は Firefox 等の挙動への影響を避けて無効化したまま）
- 純正 Chromium は VA-API 非対応のため、**YouTube は Thorium か GNOME Web で見る**のが快適

---

## paru（pacman）管理にする — 2026-11-06 23:20

### AUR は使えない

- AUR の `thorium-browser-bin`（v138, 59 votes）などは **x86_64 専用**（SSE3/AVX/AVX2 版 .deb を展開する PKGBUILD）。
  aarch64 では動作しないため、AUR パッケージは利用不可。
- ただし実機には **paru / makepkg / base-devel が導入済み**で、`paru -B` によるローカル PKGBUILD ビルドは使える。

### ローカル PKGBUILD で管理（推奨）

リポジトリに **`packaging/thorium-browser-raspi-bin/PKGBUILD`** を追加した。
Thorium-Raspi の arm64 .deb を取得して展開し、VA-API 有効ラッパーと desktop entry を入れる。

```bash
# ビルド + インストール
cd packaging/thorium-browser-raspi-bin
paru -Bi .            # -B は「ビルドのみ」、-i を付けるとインストールまで行う

# 確認
pacman -Q thorium-browser-raspi-bin
```

- 更新時は PKGBUILD の `pkgver` と `sha256sums`（新しい .deb の sha256）を書き換えて `paru -Bi .`
- 初回は手動展開した `/opt/chromium.org/thorium` や `/usr/share/applications/thorium-*.desktop` が
  pacman 未管理ファイルとして衝突するため、先に削除してから入れる
- 依存は Chromium と同等のもの（gtk3, nss, libva, libdrm, mesa 等）を `depends` に列挙済み

### 動作確認（パッケージ版）

- `/dev/video0` を thorium が open（VA-API 使用中）・VA-API エラーなし
- ローカル 1080p60 H.264 再生で CPU 約 42%
