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
