---
description: UI変更後のUX自己検証ループ(ビルド→操作しながら録画→フレーム評価→design-review採点→修正)
---
対象フロー: $ARGUMENTS (未指定ならアプリのメインフロー)

1. XcodeBuildMCPでビルドし、シミュレータでアプリを起動(済みなら再起動のみ)
2. `axe list-simulators` でUDID取得、`axe describe-ui --udid $UDID` で画面構造を確認し操作手順を決める
3. `scripts/record_flow.sh <flow名> 10 -- <axe操作>` で録画しながらフローを実際に操作(複数ステップはaxe batch)
4. `ux-artifacts/<flow名>/frame_*.png` を全て読み、ガタつき・レイアウトジャンプ・状態抜けを一次評価
5. ios-design-review サブエージェントを起動し、8フェーズ採点とseverity付き指摘を出させる
6. [Blocker]/[High] を修正 → 同じフローで再検証。最後に全指摘の解消状況を報告
7. 動きの判断に迷ったら `scripts/gemini_ux_review.sh ux-artifacts/<flow名>/<flow名>.mp4` で二次意見

注意: タップは座標でなく accessibilityIdentifier / label 優先。identifierが無い要素は先に付与してから検証。
