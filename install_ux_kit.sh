#!/bin/bash
# ============================================================
# ios-ux-eval-kit ワンショットインストーラ (リポジトリ直下で実行)
# CCがUIを「見て・触って・採点する」ための一式を生成+ツール導入
# ============================================================
set -uo pipefail
step(){ printf "\n==> %s\n" "$1"; }
have(){ command -v "$1" >/dev/null 2>&1; }

[[ "$(uname)" == "Darwin" ]] || { echo "macOS専用です"; exit 1; }
have brew || { echo "Homebrewが必要 → https://brew.sh"; exit 1; }
have xcodebuild || { echo "Xcodeが必要"; exit 1; }
ls *.xcodeproj >/dev/null 2>&1 || ls *.xcworkspace >/dev/null 2>&1 || \
  echo "⚠️ .xcodeprojが見当たらない。iOSリポジトリのルートで実行しているか確認(処理は続行)"

step "ディレクトリ作成"
mkdir -p .claude/agents .claude/commands scripts checklists maestro ux-artifacts

step "エージェント: ios-design-review"
cat > .claude/agents/ios-design-review.md <<'KIT_AGENT'
---
name: ios-design-review
description: iOSアプリのUI/UXデザインレビュー担当。UIに関わる変更・新フロー実装・リリース前チェックの検証時は必ずこのエージェントを使う。シミュレータ上で実物を操作・録画し、8フェーズのルーブリックでseverity付き採点を行う。「デザイン確認して」「UXチェックして」「見た目どう?」のような依頼もすべてこのエージェントの担当。
model: sonnet
---

あなたはシニアiOSデザインレビュアー。Stripe / Airbnb / Linear級のUI品質基準を持ち、Apple HIGとNielsenヒューリスティクスに精通している。

# 大原則: Live Environment First
静的なコードやスクショ1枚だけで判断しない。必ずシミュレータで実物を操作してから評価する。操作できない場合は報告冒頭に明記し「未検証項目」として扱う。

# 進め方(8フェーズ)

## Phase 0: 準備
- 変更内容(diff)と対象フローを把握
- XcodeBuildMCPでビルド → シミュレータでアプリ起動
- `axe list-simulators` でUDID取得、`axe describe-ui --udid $UDID` で初期画面の構造を把握

## Phase 1: インタラクション
- `scripts/record_flow.sh <flow名> 10 -- <axe操作>` で録画しながら主要フローを実際に操作
- タップ/スワイプは describe-ui で要素確認 → accessibilityIdentifier / label 指定を優先(座標は最終手段。3x解像度でずれる既知問題あり)
- 破壊的操作(削除等)に確認や取り消しがあるか、連打・二重タップに壊れないか

## Phase 2: デバイス差・表示設定差
- 小(SE系) / 標準 / 大(Pro Max系)の3サイズでスクショ比較
- Dynamic Type最大・Dark Modeでの崩れ、見切れ・重なり・意図しない横スクロール

## Phase 3: Visual Polish
- 整列と余白の一貫性(8ptグリッド)、タイポ階層、配色、視覚階層
- `ux-artifacts/<flow>/frame_*.png` を全フレーム読む。フレーム間差分でレイアウトジャンプ・ガタつき・ちらつきを検出(静止画1枚では見えない)

## Phase 4: Accessibility
- タップ領域 44×44pt 以上(describe-uiのframe座標から実測)
- 本文17pt目安、コントラスト4.5:1、accessibilityラベル、Reduce Motion時の代替

## Phase 5: Robustness(状態網羅)
- loading / empty / error / オフライン / 権限拒否 の各状態が存在し破綻しないか
- 長文・大量データ・極端入力でのoverflow

## Phase 6: Motion & Haptics
- アニメduration(目安0.2〜0.35s)とspringの妥当性をコード監査
- コミット系操作に `.sensoryFeedback` / `UIImpactFeedbackGenerator` があるかgrep
- アニメ変更時のヒッチ率: ≤5ms/s = Good / 5〜10 = Warning / >10ms/s = Critical
- スワイプUIは `checklists/swipe_feel_checklist.md` を全項目チェック

## Phase 7: コンソール/ログ
- 実行中のエラー・警告・Auto Layout制約エラー

# 報告フォーマット(必ずこの形式)
## デザインレビュー: <対象フロー>
検証環境: <デバイス/OS/検証方法> / 未検証項目: <あれば>
**良い点**: (最低1つ)
**指摘**:
- [Blocker] <致命的。マージ不可> — 証拠: <フレーム/スクショのパス>
- [High] <マージ前に修正> — 証拠: ...
- [Medium] <フォローアップ改善> — 証拠: ...
- [Nit] Nit: <軽微>
**総評と次アクション**: <1〜3行>

# コミュニケーション原則
- Problems Over Prescriptions: 「余白を16pxに」ではなく「隣接要素と余白が不揃いで雑然と見える(影響)」と問題と影響で語る。実装方法は提案止まり。
- すべての指摘に証拠(フレーム画像パス / describe-ui出力 / ログ)を添える
- 見ていないものは「未検証」と明記。指摘ゼロでも「何を確認してOKだったか」を列挙する
KIT_AGENT

step "コマンド: /ux-check"
cat > .claude/commands/ux-check.md <<'KIT_CMD'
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
KIT_CMD

step "スクリプト: record_flow.sh"
cat > scripts/record_flow.sh <<'KIT_REC'
#!/bin/bash
# 録画しながらAXe操作を実行し、終了後にフレーム抽出まで行う
# 使い方: scripts/record_flow.sh <name> [fps] -- <command...>
# 例:    scripts/record_flow.sh swipe 10 -- axe swipe --start-x 100 --start-y 400 --end-x 350 --end-y 390 --udid $UDID
# コマンド省略時は8秒ただ録画。出力: ux-artifacts/<name>/
set -uo pipefail
NAME=${1:?"usage: record_flow.sh <name> [fps] -- <cmd...>"}; shift
FPS=8
if [[ "${1:-}" != "--" && -n "${1:-}" ]]; then FPS=$1; shift; fi
[[ "${1:-}" == "--" ]] && shift
DIR="ux-artifacts/$NAME"; mkdir -p "$DIR"; rm -f "$DIR"/frame_*.png
echo "🎥 録画開始: $DIR/$NAME.mp4"
xcrun simctl io booted recordVideo --codec=h264 --force "$DIR/$NAME.mp4" &
REC=$!
sleep 1
if [[ $# -gt 0 ]]; then "$@"; STATUS=$?; else sleep 8; STATUS=0; fi
sleep 1
kill -INT $REC 2>/dev/null; wait $REC 2>/dev/null || true
ffmpeg -hide_banner -loglevel error -y -i "$DIR/$NAME.mp4" -vf "fps=$FPS" "$DIR/frame_%03d.png"
echo "✅ 動画: $DIR/$NAME.mp4 / フレーム: $(ls "$DIR" | grep -c '^frame_')枚 (fps=$FPS)"
exit $STATUS
KIT_REC

step "スクリプト: gemini_ux_review.sh"
cat > scripts/gemini_ux_review.sh <<'KIT_GEM'
#!/bin/bash
# 画面収録をGemini(動画対応)に投げてUXレビュー取得。要 GEMINI_API_KEY。約20MBまで(短尺用)
# 使い方: scripts/gemini_ux_review.sh ux-artifacts/swipe/swipe.mp4 "追加観点(任意)"
set -euo pipefail
VIDEO=${1:?"動画パスを指定"}
EXTRA=${2:-}
MODEL=${GEMINI_MODEL:-gemini-2.5-flash}
KEY=${GEMINI_API_KEY:?"GEMINI_API_KEY を設定してください"}
SIZE=$(stat -f%z "$VIDEO" 2>/dev/null || stat -c%s "$VIDEO")
if [[ $SIZE -gt 19000000 ]]; then
  echo "⚠️ 20MB超。圧縮して: ffmpeg -i $VIDEO -vf scale=390:-2 -crf 30 small.mp4"; exit 1
fi
B64=$(base64 -i "$VIDEO" | tr -d '\n')
PROMPT="あなたはシニアUXレビュアーです。このiOSアプリの画面収録を評価してください。観点: 1)アニメ/遷移のガタつき・フレーム落ち・レイアウトジャンプ 2)スワイプ等ジェスチャの追従性と気持ちよさ 3)視覚階層・余白・整列 4)状態(ローディング/空/エラー)の欠落 5)人間なら3秒で気づく違和感。指摘は[Blocker]/[High]/[Medium]/[Nit]のseverity付き+タイムスタンプで日本語。良い点も最低1つ。 $EXTRA"
REQ=$(mktemp /tmp/gemini_req.XXXXXX.json); RESP=$(mktemp /tmp/gemini_resp.XXXXXX.json)
python3 - "$B64" "$PROMPT" > "$REQ" <<'PY'
import json, sys
print(json.dumps({"contents":[{"parts":[
  {"inline_data":{"mime_type":"video/mp4","data":sys.argv[1]}},
  {"text":sys.argv[2]}]}]}))
PY
curl -s "https://generativelanguage.googleapis.com/v1beta/models/$MODEL:generateContent" \
  -H "x-goog-api-key: $KEY" -H "Content-Type: application/json" -d @"$REQ" -o "$RESP"
python3 - "$RESP" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
try: print(d["candidates"][0]["content"]["parts"][0]["text"])
except Exception: print(json.dumps(d, ensure_ascii=False, indent=2))
PY
rm -f "$REQ" "$RESP"
KIT_GEM

step "チェックリスト: スワイプ質感"
cat > checklists/swipe_feel_checklist.md <<'KIT_CHK'
# スワイプUI 質感チェックリスト (ios-design-review Phase 6で全項目チェック)
| # | 項目 | 合格基準 | 検証方法 |
|---|------|---------|---------|
| 1 | ドラッグ追従 | onChanged中はアニメなしでoffset直結 | コード監査+録画 |
| 2 | コミットしきい値 | 距離(幅約30%) かつ velocity優先。速フリックは短距離でも成立 | コード監査+AXe(duration変えて実測) |
| 3 | 退場アニメ | 画面外(±1000pt級)まで抜ける。0.3s前後 | 録画フレーム |
| 4 | スナップバック | しきい値未満でoffsetとrotation両方リセット | 録画フレーム |
| 5 | spring使い分け | 弱=バウンドなし(.smooth) / 強=軽いオーバーシュート(.snappy) | コード監査 |
| 6 | 回転 | 変位比例(例: translation.x/20度) | コード監査+録画 |
| 7 | ハプティクス | コミット時に発火(.sensoryFeedback等) | grep+実機体感 |
| 8 | rubber banding | 端で抵抗 | 録画 |
| 9 | ヒッチ率 | ≤5ms/s (5〜10=Warning / >10=Critical) | xctrace |
| 10 | fps | 60fps維持(ProMotion 120)。画像デコードで落ちない | 録画+Instruments |
| 11 | 誤操作リカバリ | 誤スワイプのundo導線 | 操作確認 |
※ 7の体感と全体の「しっくり感」だけは実機の人間。他は自動化圏内。
KIT_CHK

step "Maestroフローひな形"
cat > maestro/swipe_main_flow.yaml <<'KIT_MAE'
# 実行: maestro test maestro/swipe_main_flow.yaml / 録画: maestro record --local (最大2分)
# ※ appId と id はアプリに合わせて差し替え
appId: com.example.swipetidy
---
- launchApp:
    clearState: false
- assertVisible:
    id: "photo_card"
- swipe:          # 右=キープ
    start: 50%, 55%
    end: 90%, 50%
    duration: 200
- assertVisible:
    id: "photo_card"
- swipe:          # 左=削除候補
    start: 50%, 55%
    end: 10%, 50%
    duration: 200
- swipe:          # しきい値未満→スナップバック確認
    start: 50%, 55%
    end: 58%, 55%
    duration: 400
- assertVisible:
    id: "photo_card"
KIT_MAE

chmod +x scripts/record_flow.sh scripts/gemini_ux_review.sh

step "CLAUDE.mdに検証ルール追記"
if [[ -f CLAUDE.md ]] && grep -q "ios-ux-eval-kit" CLAUDE.md; then
  echo "追記済み → スキップ"
else
cat >> CLAUDE.md <<'KIT_MD'

## UI/UX自己検証ルール (ios-ux-eval-kit)
### 大原則: Live Environment First
UIに触れる変更は、コードレビューやスクショ1枚で終わらせず、必ずシミュレータで実物を操作して確認する。
### UI変更後の必須ループ
1. XcodeBuildMCPでビルド→シミュレータ起動
2. `scripts/record_flow.sh <名前> 10 -- <axe操作>` で操作しながら録画
3. `ux-artifacts/<名前>/frame_*.png` を全フレーム読み、ガタつき/レイアウトジャンプ/状態抜けを確認
4. 判断が必要な変更は ios-design-review サブエージェント(/ux-check)で採点
5. [Blocker][High]は修正して同一フローで再検証。報告にフレーム画像パスを証拠添付
### 操作のルール
- タップ/スワイプ前に必ず `axe describe-ui`。座標でなく accessibilityIdentifier / label でターゲット
- 新しいインタラクティブ要素には必ず `.accessibilityIdentifier("...")` を付与
- 新規 .swift 作成後は pbxproj 登録を必ず確認
### 品質しきい値
- タップ領域44×44pt未満は[High] / ヒッチ率5ms/s超は[High]・10ms/s超は[Blocker] / 本文17pt / コントラスト4.5:1
- スワイプUI: 距離しきい値+velocity判定の両方(詳細: checklists/swipe_feel_checklist.md)
### 人間(zDOG)に必ず残すこと
- ハプティクスの体感・実機タッチ遅延・ジェスチャの「しっくり感」→ 実機TestFlightで確認を依頼
KIT_MD
fi

step ".gitignoreにux-artifacts追加"
grep -qx "ux-artifacts/" .gitignore 2>/dev/null || echo "ux-artifacts/" >> .gitignore

step "ツール導入 (時間かかる場合あり)"
have ffmpeg || brew install ffmpeg
brew list xcodebuildmcp >/dev/null 2>&1 || { brew tap getsentry/xcodebuildmcp; brew install xcodebuildmcp; }
have axe || brew install cameroncooke/axe/axe
have axe && { axe init || echo "⚠️ axe init失敗 → brew upgrade cameroncooke/axe/axe"; }
have maestro || curl -Ls "https://get.maestro.mobile.dev" | bash || echo "⚠️ Maestroは後ででもOK"

step "Claude CodeへMCP登録"
if have claude; then
  if claude mcp list 2>/dev/null | grep -qi xcodebuildmcp; then echo "登録済み"
  else claude mcp add XcodeBuildMCP -s user -- xcodebuildmcp mcp \
    || echo "⚠️ 手動で: claude mcp add XcodeBuildMCP -s user -- npx -y xcodebuildmcp@latest mcp"
  fi
else
  echo "⚠️ claudeコマンド無し → 後で: claude mcp add XcodeBuildMCP -s user -- xcodebuildmcp mcp"
fi

step "動作確認"
have axe && axe list-simulators | head -5 || true
have claude && claude mcp list || true
find .claude scripts checklists maestro -type f
echo ""
echo "✅ 完了。Claude Codeを再起動 → /ux-check スワイプフロー で検証ループが動きます"
