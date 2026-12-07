#!/bin/bash
# PostHog 深掘り — 収益改善の意思決定用に生データを JSON で書き出す。
# 使い方: ./deep_posthog.sh [--days 90]  → scripts/analytics/out/*.json
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_lib.sh"
require POSTHOG_PERSONAL_API_KEY || exit 0
require POSTHOG_PROJECT_ID || exit 0
API="$POSTHOG_API_HOST/api/projects/$POSTHOG_PROJECT_ID/query/"
OUT="$ANALYTICS_DIR/out"; mkdir -p "$OUT"
DAYS="${DAYS:-90}"
hogql() { curl -sS -X POST "$API" -H "Authorization: Bearer $POSTHOG_PERSONAL_API_KEY" -H "Content-Type: application/json" \
  -d "$(jq -n --arg q "$1" '{query:{kind:"HogQLQuery",query:$q}}')"; }
run() { local name="$1"; shift; echo "→ $name"; hogql "$*" > "$OUT/$name.json"; jq -c '{cols:.columns, n:(.results|length), err:.error?, detail:.detail?}' "$OUT/$name.json"; }
W="properties.environment = 'production' AND timestamp > now() - INTERVAL $DAYS DAY"

run 00_event_counts "SELECT event, count() c, uniq(person_id) u FROM events WHERE $W GROUP BY event ORDER BY c DESC"
run 01_weekly_active "SELECT toStartOfWeek(timestamp) wk, uniq(person_id) u, countIf(event='workout_recorded') workouts, uniqIf(person_id, event='workout_recorded') wo_users FROM events WHERE $W GROUP BY wk ORDER BY wk"
run 02_onb_steps "SELECT properties.step step, count() c, uniq(person_id) u FROM events WHERE event='onboarding_step_completed' AND $W GROUP BY step ORDER BY u DESC"
run 03_onb_funnel "SELECT uniqIf(person_id,event='onboarding_started') started, uniqIf(person_id,event='onboarding_completed') completed FROM events WHERE $W"
run 04_paywall_by_source "SELECT properties.source src, event, count() c, uniq(person_id) u FROM events WHERE event LIKE 'paywall_%' AND $W GROUP BY src, event ORDER BY src, event"
run 05_paywall_by_plan "SELECT properties.plan plan, event, count() c, uniq(person_id) u FROM events WHERE event IN ('paywall_purchase_tapped','paywall_purchased','paywall_purchase_cancelled','paywall_purchase_failed') AND $W GROUP BY plan, event ORDER BY plan, event"
run 06_paywall_failed_reasons "SELECT properties.reason r, count() c FROM events WHERE event='paywall_purchase_failed' AND $W GROUP BY r ORDER BY c DESC LIMIT 20"
run 07_paywall_shown_per_person "SELECT n_shown, count() persons FROM (SELECT person_id, count() n_shown FROM events WHERE event='paywall_shown' AND $W GROUP BY person_id) GROUP BY n_shown ORDER BY n_shown"
run 08_workouts_per_person "SELECT n, count() persons FROM (SELECT person_id, count() n FROM events WHERE event='workout_recorded' AND $W GROUP BY person_id) GROUP BY n ORDER BY n"
run 09_weekly_limit_hits "SELECT person_id, toStartOfWeek(timestamp) wk, count() n FROM events WHERE event='workout_recorded' AND $W GROUP BY person_id, wk HAVING n >= 2 ORDER BY wk"
run 10_feature_used "SELECT properties.feature f, count() c, uniq(person_id) u FROM events WHERE event='feature_used' AND $W GROUP BY f ORDER BY u DESC"
run 11_purchasers_timeline "SELECT person_id, min(timestamp) first_seen, minIf(timestamp, event='paywall_purchased') purchased_at, countIf(event='paywall_shown') shown_before, countIf(event='workout_recorded') workouts, any(properties.\$geoip_country_code) country, any(properties.\$app_version) ver FROM events WHERE $W GROUP BY person_id HAVING purchased_at IS NOT NULL ORDER BY purchased_at"
run 12_retention_d1_d7 "SELECT toStartOfWeek(first_seen) cohort, count() users, countIf(d1) d1, countIf(d7) d7, countIf(d30) d30 FROM (SELECT person_id, min(timestamp) first_seen, max(timestamp) last_seen, max(timestamp) >= min(timestamp) + INTERVAL 1 DAY d1, max(timestamp) >= min(timestamp) + INTERVAL 7 DAY d7, max(timestamp) >= min(timestamp) + INTERVAL 30 DAY d30 FROM events WHERE $W GROUP BY person_id) GROUP BY cohort ORDER BY cohort"
run 13_country "SELECT properties.\$geoip_country_code cc, uniq(person_id) u, uniqIf(person_id, event='paywall_purchased') buyers, uniqIf(person_id, event='workout_recorded') wo FROM events WHERE $W GROUP BY cc ORDER BY u DESC LIMIT 15"
run 14_app_version "SELECT properties.\$app_version v, uniq(person_id) u, countIf(event='workout_recorded') wo FROM events WHERE $W GROUP BY v ORDER BY u DESC"
run 15_paywall_dwell "SELECT properties.source src, count() c FROM events WHERE event='paywall_dismissed' AND $W GROUP BY src"
run 16_onb_to_first_workout "SELECT count() users, countIf(first_wo IS NOT NULL) did_workout, avg(dateDiff('hour', done, first_wo)) avg_hours FROM (SELECT person_id, minIf(timestamp, event='onboarding_completed') done, minIf(timestamp, event='workout_recorded') first_wo FROM events WHERE $W GROUP BY person_id HAVING done IS NOT NULL)"
run 17_lang "SELECT properties.\$locale l, uniq(person_id) u, uniqIf(person_id, event='paywall_purchased') buyers FROM events WHERE $W GROUP BY l ORDER BY u DESC LIMIT 15"
run 18_persons_props_sample "SELECT * FROM events WHERE $W ORDER BY timestamp DESC LIMIT 3"
echo "done → $OUT"
