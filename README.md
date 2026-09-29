# TB710FU まとめ（実機分析 + GitHub 調査）

作成: 2026-09-29 / 作成者: Hermes（mineral ホスト上のエージェント）
対象端末: Lenovo Xiaoxin Pad Pro GT 11.1 = **TB710FU**（SM8650Q / pineapple、CN ハード + ROW ROM）

このディレクトリは、**デスクトップ PC（192.168.11.200 / `ryouta`）上で 2026-09-24 に実施した実機分析**と、
**2026-09-29 に GitHub 上で実施した動向調査**を 1 箇所にまとめたもの。

> **📘 最新の統合版は `TB710FU-統合ドキュメント.md`。**
> 実機分析（01）・GitHub 調査（02）・次の一手（03）に加えて、
> **2026-09-29 に復元した mainline 移植の作業記録**（ノート PC の `NOTES.md` / `PROGRESS.md`）と
> **2026-09-26 のバックアップ事故・09-29 の復元**までを含めた 1 本の文書。
> 作業データ本体（17GB）がどこにあるかもそこで分かる。以下の 01〜03 は元になった個別文書。

---

## 構成

| ファイル | 内容 |
|---|---|
| `01-device-analysis.md` | 実機分析サマリ（AVB・防回滚・地域・カーネル自ビルド・Droidspaces 検証） |
| `02-github-survey-2026-09-29.md` | GitHub 動向調査（TB710FU 本体 / 隣接プロジェクト / 上流の状況） |
| `03-synthesis-next-steps.md` | 突き合わせ・矛盾点・次の一手 |
| `04-abl-rpmb-unlock-ja.md` | コミュニティ資料の日本語まとめ: ABL の構造、RPMB と devinfo、回滚指数、`oem unlock-go` / `sn.img` の認証方式、NO AVB、未対応コマンド |
| `sources/` | 上記の元データ（`DSH/tb710fu-droidspaces/` の各文書と `device-reads/reports/` の写し） |

元データの正典は残してある（このディレクトリは写し・要約であって移動ではない）:

- `~/DSH/tb710fu-droidspaces/`（手順書 + スクリプト + 実機読み取り + 吸い出しイメージ）
- `~/tb710fu-work/`（カーネルソース・ビルド成果物・**純正バックアップ**・AVB ツール）

---

## 3 行で言うと

1. **実機側は「Android 16 / ZUI 17.5.04.070 の純正を維持したまま、自ビルド 6.1.128 カーネル + Droidspaces」まで到達済み**。ABI ゲート PASS（8068 シンボル・CRC 不一致 0）、vendor モジュール 289 個正常ロード、ロールバックも 2 回実証。
2. **この端末の AVB は AOSP テストキーが root of trust（穴が開いている）**。さらに「AVB フッターは付けない」が実機で確定した（付けると ABL が拒否して fastboot に落ちる）。コミュニティ文書の「AVB2.0 は回避不可」は、この端末に関しては誤り。
3. **mainline 側は同 SoC 同族の Lenovo Y700（TB321FU）が GUF296 のツリーでフル動作**（カーネル 7.1.1 + 自作 DTS + 自作 NT36523 パネルドライバ、GRUB + ESP 経由）。TB710FU 用 DTS の最良の雛形で、ファームも WiFi/BT/オーディオまで SpendyYT 側に揃った。

---

## 最重要の未解決事項

- **防回滚のダウングレード経路が未検証**。実機の rollback index はビルド日付（`boot` = 2025-01-05 / `vbmeta_system` = 2026-06-05）で、fastboot からは読めない。LTBox は EDL 経由で床を読む実装なので理論上は通るが、**実地で試された実績はまだない**。ColorOS 移植（相対的にダウングレード）で初めてこの経路が働く。
- **OTA を止めること**。新しいファームでテストキーの穴が閉じる可能性がある。
- `~/tb710fu-work/kernel-backup/boot-stock-latest.img` は**生命線**。消さないこと（純正復帰は約 10 秒）。
