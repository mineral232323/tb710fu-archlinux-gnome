# 15. Steam ログインまで到達（WARP / ポリシールーティング / Steam クライアント）

**結果: TB710FU の SteamOS で Steam にログインし、ライブラリ画面まで表示できた（ユーザー目視確認）。**
そのために必要だったネットワーク側の作業を記録する。

## 1. ネットワークの状況

この家のネットワークは **Steam 系ドメインの TLS をリセット**する（TCP は通る）。ホストの有線（enp8s0）・無線（wlp7s0）
の両方で `api.steampowered.com` / `store.steampowered.com` が `000`、`example.com`/`google.com` は 200 だった。
→ 端末側ではなく回線/ルータ側のフィルタ。**Cloudflare WARP 経由なら通る**ことをユーザーが確認済みだった。

## 2. 試したことと結果

| 手段 | 結果 |
|---|---|
| `wgcf`（WireGuard プロファイル生成） | アカウント作成・ハンドシェイクは成功するが**データが通らない**（WARP 側が MASQUE 前提に変わったため）。不採用 |
| `wg-quick` + ユーザー空間 `wireguard-go` | `ip rule` が `Operation not supported` で失敗。**カーネルにポリシールーティングが無い**ことが判明（後述） |
| **Cloudflare 公式クライアント（arm64 .deb）** | **成功**。`warp-svc` が **MASQUE/QUIC** で接続、`warp-cli status` = Connected / Network healthy |

## 3. 必要だったカーネル変更（ポリシールーティング）

`ip rule show` が失敗 → `CONFIG_IP_ADVANCED_ROUTER` が無効（`CONFIG_IP_MULTIPLE_TABLES` も無効）だった。
WARP クライアントは fwmark + ポリシールーティングでトンネルへ振り分けるため、これが無いと動かない。

- 変更（`config-good.txt` からの差分のみ）:
  `CONFIG_IP_ADVANCED_ROUTER=y`, `CONFIG_IP_MULTIPLE_TABLES=y`, `CONFIG_IPV6_MULTIPLE_TABLES=y`（+ `CONFIG_FIB_RULES=y`）
- ビルド: `kernel-build-x` + `ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-`、`KBUILD_BUILD_TIMESTAMP` 固定
  → `work/steamos/kernel-out/Image-routing`（49,089,024 B、arm64 magic OK、config 検証済み、initramfs busybox=aarch64）
  → `work/steamos/kernel-out/modules-7.2.6-tb710fu-routing.tar`
- **fastboot を使わない書き込み**: SteamOS 上で root を取り（sudo / root SSH）、boot パーティションは
  **`/dev/sde41` = `boot_b`**（`sde` LUN にある。`sda` には boot が無い）
  ```bash
  tar xf modules.tar -C /usr/lib/modules && depmod -a 7.2.6-tb710fu
  dd if=boot_new.img of=/dev/sde41 bs=1M conv=fsync && sync
  systemctl reboot
  ```
- 検証: 再起動後 `ip rule show` が通り、`CONFIG_IP_MULTIPLE_TABLES=y` を `/proc/config.gz` で確認

## 4. WARP クライアントの導入（Arch ベースに Ubuntu の deb を入れる）

SteamOS は Arch ベース（`pacman`、holo リポジトリ）で、WARP も `wgcf` も pacman には無い。
Cloudflare の `pool/noble/main/.../cloudflare-warp_2026.8.2115.0_arm64.deb` を展開し、バイナリだけ利用:

- `/usr/bin/warp-svc`（97 MB）、`/usr/bin/warp-cli`（14 MB）: **ARM64 の ELF、glibc のみ依存、不足ライブラリ無し**
  （`ldd` で確認）。`nft` は SteamOS に既存。GUI（warp-taskbar / webkit）は不要なので入れていない。
- 登録: `warp-cli --accept-tos registration new` → Connected（アカウントは無料枠、`/var/lib/cloudflare-warp` に保存）
- 実測: `warp-svc` のログに `MasqueTunnelStats`（QUIC）、`NetworkHealthy`。`curl https://store.steampowered.com` = **200**

## 5. 永続化（再起動しても自動で繋がる）

- `/usr/local/sbin/tb-warp-up`: usb0 の**ピア（PC）IP を ARP テーブルから取得**（DHCP は逆方向＝PC がクライアントなので
  lease ファイルはバイナリで使えない）→ `ip route replace default via <PC>` → DNS 1.1.1.1 → `warp-cli connect`
- `/etc/systemd/system/tb-warp.service`（oneshot、`Restart=on-failure`）と `warp-svc.service` を
  **lower `/etc`** に置き `multi-user.target.wants` にリンク（重要！）
- **SteamOS の `/etc` は overlay**（`lowerdir=/etc, upperdir=/var/lib/overlays/etc/upper`）。systemd は
  overlay マウント前にユニットを読むため、**実行中に作ったユニットは起動時に見えない**（今回まさにこれで詰まった）。
  修正: `mount --bind / /tmp/rootbind` して `/tmp/rootbind/etc/...`（= lower）に書く。upper 側の重複は削除。
- 検証: クリーン再起動 → **NCM 43 秒 → warp-svc/tb-warp active → Network healthy → Steam 200** を自動で確認。
  さらに Steam クライアントは自動ログインでライブラリ画面まで復帰。

## 6. 成果物

| 物 | 内容 |
|---|---|
| `work/steamos/kernel-out/Image-routing` | ポリシールーティング有効カーネル（`6b7e12c5…` 系の config + 追加 3 項） |
| `work/steamos/kernel-out/modules-7.2.6-tb710fu-routing.tar` | 対応モジュール |
| `work/steamos/boot-routing/boot_b-steamos-routing.img` | 上記 Image + usb-peripheral DTB（sha256 `3cc5d967…`） |
| `work/steamos/warp/` | `warp-svc`, `warp-cli`, `tb-warp-up`, `tb-warp.service`, deb 原本 |
| 端末側の設定 | `warp-svc` 登録済み、boot_b 更新済み、units を lower `/etc` に配置済み |

## 7. 次にやること

1. 上記 WARP 一式（バイナリ・units・tb-warp-up）を**rootfs イメージにも焼き込む**（今は端末側だけ）。
2. WiFi（`wlan0` は出ている）を SSID 接続して、NCM なしでも WARP/Steam が使えるように。
3. サスペンド、ゲーム起動、音声出力、ペン、Bluetooth の検証。
4. SteamOS の更新（atomupd）はこの port では使わない想定。`pacman -Syu` はしない（壊す可能性）。
