# 結果: TB710FU への Droidspaces 導入

実施: 2026-09-24 / 対象: Lenovo Xiaoxin Pad Pro GT 11.1（TB710FU / SM8650Q / CN ハード + ROW ROM / KernelSU-Next）

---

## 達成状況

| 項目 | 結果 |
|---|---|
| カスタムカーネルのビルド | **完了** |
| ABI ゲート（公式 Module.symvers との CRC 照合） | **PASS** — 8068 シンボル、欠落 0、CRC 不一致 0 |
| release 文字列 | `6.1.128-android14-11-g5c2cea985a84-ab13606743`（純正と完全一致） |
| `boot` のみ差し替え（`init_boot` は無傷） | **完了** — KernelSU-Next は維持 |
| 端末での稼働 | **確認済み** — `uname` のビルド日時が `Thu Sep 24 23:45:43 JST 2026` |
| vendor モジュール（Lenovo 289 個） | **正常ロード** — dmesg に vermagic 不一致 0 件、WiFi 動作 |
| Droidspaces 要件チェック | **全 27 項目 PASS**（MUST 10 / RECOMMENDED 9 / OPTIONAL 8） |
| バックアップ | **取得済み**（boot / init_boot / dtbo / abl / vbmeta / vendor_boot） |
| ロールバック | **2 回実施して動作確認済み**（約 10 秒で純正復帰） |
| Arch rootfs | ダウンロード済み・sha256 が公式マニフェストと完全一致 |

残作業は Droidspaces アプリで **Install** を押してコンテナを展開するだけ（利用者側で実施）。

---

## 実機で確認できた決定的な事実

### 1. AVB フッターは「付けてはいけない」

| 試行 | image | 結果 |
|---|---|---|
| 1 | 純正値どおり `add_hash_footer` + AOSP テストキー署名 | **ABL が拒否 → fastboot に落ちた** |
| 2 | フッター無し（mkbootimg の生出力） | **正常起動** |

`vbmeta_a` の `boot` は **Chain Partition descriptor** で公開鍵（テストキー）を固定しており、
フッター無しなら ABL は検証をスキップする。起動実績のある ACLaniakea の r3 イメージも
フッター無し。→ **既定をフッター無しにした**（`ADD_AVB_FOOTER=1` で旧方式を試せる）。

### 2. `TRIM_UNUSED_KSYMS` には生のシンボルリストが必須

素の ACK には `abi_symbollist.raw` が無く、ビルドが
`whitelist file not found` で停止する。公式 CI の `abi_symbollist` は
`[abi_symbol_list]` 形式の KMI リストで別物。ACLaniakea の生リストを使う
（公式 vmlinux シンボル 8068 件をすべてカバー）。

### 3. `CONFIG_CGROUP_DEVICE` は必須ではない

Droidspaces の非 GKI 向け資料には必須と書かれているが、実機で動いている
Droidspaces 版 config（ACLaniakea の r3）でも `# ... is not set`。
Droidspaces 公式の GKI 用推奨リストにも含まれていない（= kABI 安全圏外）ので、
**触らないのが正解**。実機の要件チェックも Cgroup v2 / Cgroup namespace ともに PASS。

### 4. 地域とブートローダ

- `product: topaz_prc_wifi`（CN ハード）、`vendor_boot` に `.PRC` マーカー、ビルドは ROW
  → 利用者自身が LTBox で CN→ROW の地域変換を行った状態
- `stored_rollback_index` は fastboot に存在しない。ただし LTBox は **EDL 経由で
  vbmeta_system / boot を両スロット分ダンプして床を求める**ので問題にならない
- 防回滚 index はビルド日付のタイムスタンプ（`vbmeta_system` = 2026-06-05 / `boot` = 2025-01-05）

---

## 手順（実機で確定した版）

```bash
export WORK=$HOME/tb710fu-work

# 1) 準備（ソース・公式 Clang r487747c・ABI 基準・パッチ・config・シンボルリスト）
bash scripts/01-prepare.sh

# 2) ビルド + ABI ゲート（PASS しない限り次へ進まない）
bash scripts/02-build.sh

# 3) バックアップ + 再パック（既定は AVB フッター無し）
bash scripts/03-repack-and-flash.sh all

# 4) 書き込み（要確認プロンプト。init_boot には触れない）
bash scripts/03-repack-and-flash.sh flash

# 5) 検証
bash scripts/03-repack-and-flash.sh verify

# 失敗したら
bash scripts/03-repack-and-flash.sh rollback
```

### 書き込み後の確認方法

`release` 文字列は意図的に純正と同一なので、**`uname` のリリース文字列では判定できない**。
`uname -a` の**ビルド日時**で判定する。

```
純正  : Thu Jun  5 16:43:05 UTC 2025
自ビルド: Thu Sep 24 23:45:43 JST 2026   ← これなら成功
```

---

## 主要ファイル

| パス | 内容 |
|---|---|
| `scripts/01-prepare.sh` | 取得・パッチ・config・release 検査・シンボルリスト |
| `scripts/02-build.sh` | ビルドと ABI ゲート |
| `scripts/03-repack-and-flash.sh` | バックアップ / 再パック / 書込 / 検証 / 復旧 |
| `scripts/verify-abi.py` | 公式 Module.symvers との CRC 照合 |
| `config-droidspaces.fragment` | 純正→Droidspaces の config 差分 |
| `device-reads/FINDINGS.md` | 端末調査の記録（AVB・地域・防回滚） |
| `device-reads/reports/` | prop / AVB 解析 / fastboot 全出力 |
| `$HOME/tb710fu-work/kernel-backup/` | **純正パーティションのバックアップ（消さないこと）** |

## 注意

- `$HOME/tb710fu-work/kernel-backup/boot-stock-latest.img` がロールバックの生命線。消さないこと。
- **OTA を止めること。** 新しいファームで ABL のテストキー穴が閉じる可能性がある。
- root 化・unlock により TEE / Play Integrity は既に影響を受けている（支払い済みのコスト）。
