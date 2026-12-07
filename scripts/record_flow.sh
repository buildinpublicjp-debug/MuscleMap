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
