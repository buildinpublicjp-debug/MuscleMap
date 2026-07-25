#!/bin/bash
# PostHog ファネル — オンボ離脱 / 課金 CVR / 定着。HogQL で集計。
# 使い方: ./posthog.sh [--days 30]
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_lib.sh"

require POSTHOG_PERSONAL_API_KEY || exit 0
require POSTHOG_PROJECT_ID || exit 0

API="$POSTHOG_API_HOST/api/projects/$POSTHOG_PROJECT_ID/query/"

# HogQL を投げて結果(results配列)を返す
hogql() {
  local q="$1"
  curl -sS -X POST "$API" \
    -H "Authorization: Bearer $POSTHOG_PERSONAL_API_KEY" \
    -H "Content-Type: application/json" \
    -d "$(jq -n --arg q "$q" '{query:{kind:"HogQLQuery",query:$q}}')"
}

# production のみ・直近 DAYS 日
WHERE="properties.environment = 'production' AND timestamp > now() - INTERVAL $DAYS DAY"

section "PostHog（直近 ${DAYS}日 / production）"

# ── オンボファネル ──
echo "${c_dim}オンボーディング${c_reset}"
onb=$(hogql "SELECT
  countIf(event='onboarding_started') AS started,
  countIf(event='onboarding_completed') AS completed
FROM events WHERE $WHERE")
read -r o_start o_done < <(echo "$onb" | jq -r '.results[0] | "\(.[0]) \(.[1])"' 2>/dev/null || echo "0 0")
if [[ "${o_start:-0}" -gt 0 ]]; then
  rate=$(awk -v a="$o_done" -v b="$o_start" 'BEGIN{printf "%.1f", (a/b)*100}')
  printf "  開始 %s → 完了 %s  (%s%s%%完了%s)\n" "$o_start" "$o_done" "$c_green" "$rate" "$c_reset"
else
  echo "  データなし"
fi

# ステップ別離脱
echo "${c_dim}ステップ別完了数${c_reset}"
hogql "SELECT properties.step AS step, count() AS n
FROM events WHERE event='onboarding_step_completed' AND $WHERE
GROUP BY step ORDER BY n DESC" \
  | jq -r '.results[]? | "  \(.[0] // "?")\t\(.[1])"' 2>/dev/null || echo "  データなし"

# ── 課金ファネル ──
echo "${c_dim}課金ファネル${c_reset}"
pay=$(hogql "SELECT
  countIf(event='paywall_shown') AS shown,
  countIf(event='paywall_purchased') AS bought,
  countIf(event='paywall_dismissed') AS dismissed
FROM events WHERE $WHERE")
read -r p_shown p_buy p_dismiss < <(echo "$pay" | jq -r '.results[0] | "\(.[0]) \(.[1]) \(.[2])"' 2>/dev/null || echo "0 0 0")
if [[ "${p_shown:-0}" -gt 0 ]]; then
  cvr=$(awk -v a="$p_buy" -v b="$p_shown" 'BEGIN{printf "%.2f", (a/b)*100}')
  printf "  表示 %s → 購入 %s  (%sCVR %s%%%s) / 閉じ %s\n" "$p_shown" "$p_buy" "$c_green" "$cvr" "$c_reset" "$p_dismiss"
else
  echo "  データなし"
fi

# source 別ペイウォール表示→購入
echo "${c_dim}ペイウォール source 別${c_reset}"
hogql "SELECT properties.source AS src,
  countIf(event='paywall_shown') AS shown,
  countIf(event='paywall_purchased') AS bought
FROM events WHERE event IN ('paywall_shown','paywall_purchased') AND $WHERE
GROUP BY src ORDER BY shown DESC" \
  | jq -r '.results[]? | "  \(.[0] // "?")\t表示\(.[1]) 購入\(.[2])"' 2>/dev/null || echo "  データなし"

# ── 定着 ──
echo "${c_dim}定着（ワークアウト記録）${c_reset}"
hogql "SELECT count() AS records, uniq(person_id) AS users
FROM events WHERE event='workout_recorded' AND $WHERE" \
  | jq -r '.results[0]? | "  記録\(.[0]) 件 / \(.[1]) 人"' 2>/dev/null || echo "  データなし"
