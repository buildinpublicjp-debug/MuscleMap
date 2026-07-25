#!/bin/bash
# RevenueCat — 売上・アクティブサブ・トライアル・MRR の概況（v2 metrics overview）。
# 使い方: ./revenuecat.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_lib.sh"

require REVENUECAT_API_KEY || exit 0
require REVENUECAT_PROJECT_ID || exit 0

section "RevenueCat（概況）"

resp=$(curl -sS \
  -H "Authorization: Bearer $REVENUECAT_API_KEY" \
  -H "Accept: application/json" \
  "https://api.revenuecat.com/v2/projects/$REVENUECAT_PROJECT_ID/metrics/overview")

# エラー応答チェック
if echo "$resp" | jq -e '.type? // .error? // empty' >/dev/null 2>&1; then
  echo "  ${c_yellow}API エラー:${c_reset} $(echo "$resp" | jq -r '.message? // .error? // .')"
  exit 0
fi

# metrics 配列 → id: value をラベル付きで表示。主要指標を拾う。
echo "$resp" | jq -r '
  .metrics[]? |
  "  \(.name // .id)\t\(.value)\(if .unit=="USD" then " USD" elif .unit then " "+.unit else "" end)"
' 2>/dev/null || echo "  パース失敗: $resp"
