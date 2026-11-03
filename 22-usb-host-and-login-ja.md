# 22. USB ホストモード対応と、ログイン画面の試行錯誤（2026-11-03 夜）

## 1. USB ホストモード（キーボード・ハブ）— 解決

### 原因
- 作者の DTB は `usb@a600000` を **`dr_mode = "peripheral"` 固定**にしていた
  （コメント: ADSP/UCSI が無い環境では DRD ロールが解決せず UDC が出ないため。
  USB NCM ガジェット = 172.16.42.1 の SSH を通すための措置）
- ベンダーファーム（ADSP/UCSI）が載る今は **OTG に戻せる**

### 修正
- `work/steamos/dtb/usb-peripheral.dts` の当該ノードを
  `dr_mode = "otg";` + `usb-role-switch;` に変更
- boot イメージ再パック: `work/arch/boot/boot_b-arch-usbhost.img`
  （Image-archdbg + archdbg.dtb、sha256 `04b94789…`）
- 書き込み: `dd if=... of=/dev/sde41 bs=1M conv=fsync`（Arch 上から）

### 結果（実測）
- `/sys/class/usb_role/a600000.usb-role-switch` が出現（Type-C ロールスイッチ = UCSI 連携 OK）
- `data_role=[host]` に切り替わり、**xhci の root hub が登録**
- USB ハブ経由でキーボード（RDR IQUNIX MQ80 KB）・Ethernet アダプタ（r8152）等が列挙
- **USB キーボードで入力可能**（ユーザー確認）
- 注意: ホストモード中は USB NCM ガジェット（172.16.42.1）は使えない → **SSH は WiFi**
  （`tb-usb-route` は失敗ループの元なので disable 済み）

## 2. コンソールのログ騒ぎ — 解決

- `kernel.printk = 3 4 1 3` を `/etc/sysctl.d/99-quiet-console.conf` で設定
  （ath12k の workqueue WARN などがコンソール/login 画面を上書きしないように）
- ath12k の WARN 本体:
  `workqueue: ath12k_tb_ps is using neither WQ_PERCPU or WQ_UNBOUND. Setting WQ_PERCPU.`
  （作者の `alloc_workqueue("ath12k_tb_ps", 0, 0)`。動作影響なし、ログのみ。
   修正版モジュールの再ビルドは tree の Module.symvers 問題で見送り）

## 3. ログイン画面（自動ログイン無効化）— 未解決 → オートログインに戻した

| 方式 | 結果 |
|---|---|
| **GDM グリーター** | ログイン画面は出るが、ログイン後に**黒画面**（グリーター→ユーザーセッションの DRM 引き継ぎで mutter が描画できない） |
| **greetd + tuigreet**（テキスト） | ログイン後 `gnome-shell: Failed to setup: Failed to find any matching session` で即終了（mutter のセッション検出が通らない） |
| **greetd + gtkgreet (cage)** | 起動後 Android にフォールバック（cage がカーネルを巻き込んで落ちた可能性） |
| **SDDM (Wayland greeter + weston + seatd)** | seatd 導入で weston は DRM を開けるようになったが、`sddm-greeter` が `sddm-helper exited with 3` で即死 |

→ **GDM + オートログイン（`AutomaticLoginEnable=True`）に戻して運用**。
ログイン画面は今後の課題（候補: lightdm+X11 グリーター、GDM の引き継ぎ回避策）。

## 4. その他

- `seatd` をインストール・有効化（wlroots 系コンポジタ用。weston/cage が DRM を開くのに必要）
- `greetd` / `sdmm` はインストール済みだが未使用（`display-manager.service` は gdm）
- テキストコンソールのフォントを `latarcyrheb-sun32` に設定（`/etc/vconsole.conf`）

## 現在の状態

- **GDM オートログイン → GNOME デスクトップ表示 OK**
- **USB ホストモード OK**（キーボード・ハブ）
- SSH: WiFi（192.168.11.223）/ 必要なら NCM（デバイスモード時）
- 画面のログイン画面化は保留

---

## 5. USB テザリング（Android スマホの RNDIS）対応 — 解決

### 症状
- ハブ経由の**有線 LAN は動く**のに、**スマホの USB テザリングは繋がらない**
- スマホ（Samsung Galaxy, `04e8:6863` tethering mode）は SuperSpeed で
  `lsusb` に見え、`cdc_acm` が ttyACM0 を作るが、**ネットワークインターフェースができない**

### 原因
1. **`CONFIG_USB_NET_RNDIS_HOST` が無効**（カーネルに rndis_host ドライバが無い）
2. rndis_host を入れても失敗:
   `rndis_host 2-1:1.0: missing cdc ether descriptor`
   - Android の RNDIS は **class 224 (Wireless) / subclass 1 / protocol 3** で列挙される
   - カーネルの `is_rndis()`（`drivers/net/usb/cdc_ether.c`）は
     **class 2 (COMM)/subclass 2/protocol 0xff しか受け付けない**ため、
     CDC Ethernet 記述子チェックに進み失敗する
   - デスクリプタは正しい: `bInterfaceClass 224 Wireless`, `bInterfaceProtocol 3 RNDIS`,
     `bInterfaceClass 10 CDC Data`（RNDIS として完全に正しい形）

### 修正
1. `.config` に `CONFIG_USB_NET_RNDIS_HOST=m` と `CONFIG_USB_NET_CDC_MBIM=m` を追加して `make modules`
2. `cdc_ether.c` の `is_rndis()` に**Android 型（224/1/3）を追加**（パッチ:
   `tools/steamos/patches/cdc_ether-android-rndis.patch`）
3. `cdc_ether.ko` を再ビルドして実機へ配置 → `depmod -a 7.2.6-tb710fu`
   （`/root/cdc_ether.ko.bak` に旧版をバックアップ）

### 結果（実測）
```
rndis_host 2-1:1.0 usb1: register 'rndis_host' ... RNDIS device, 7a:1a:6d:dc:24:d6
rndis_host 2-1:1.0 enu1: renamed from usb1
```
- `enu1` が出現し **NetworkManager が「有線接続 1」として自動接続**
- DHCP で `172.22.82.215/24`、デフォルト GW `172.22.82.132`（スマホ）
- `ping -I enu1 1.1.1.1` 33ms、HTTP 200 → **インターネット疎通 OK**
- WiFi とテザリングの同時接続も可能（NM が優先度で選択）

### 補足
- 旧インターフェース名 `usb0` は**タブレット自身の NCM ガジェット**（DOWN）。
  スマホ側は `enu1` になるので衝突しない
- パッチ版 `cdc_ether` は out-of-tree 扱いで taint ログが出るが動作に影響なし
- `cdc_mbim` は `usb_cdc_wdm_register` の未解決シンボルで失敗（MBIM テザリング用。
  RNDIS には不要。必要なら `cdc_wdm` をビルドして追加）
