#!/bin/bash
# App Store Connect — サブスクのアクティブ数・状態の一次ソース（Subscription レポート）。
# ASC API キー（upload.sh と同じ .p8）で ES256 JWT を発行して salesReports を取得。
# 使い方: ./asc.sh [--days 1]   ※ サブスクレポートは日次。直近の確定日を取りに行く。
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_lib.sh"

require ASC_KEY_ID || exit 0
require ASC_ISSUER_ID || exit 0
require ASC_VENDOR_NUMBER || exit 0

KEY_PATH="${ASC_PRIVATE_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
if [[ ! -f "$KEY_PATH" ]]; then
  echo "  ${c_yellow}skip:${c_reset} .p8 が見つからない ($KEY_PATH)"
  exit 0
fi

section "App Store Connect（Subscription レポート）"

# ES256 JWT を python で発行（PyJWT + cryptography）
JWT=$(KEY_ID="$ASC_KEY_ID" ISSUER="$ASC_ISSUER_ID" KEY_PATH="$KEY_PATH" python3 - <<'PY'
import os, time, jwt
key = open(os.environ["KEY_PATH"]).read()
tok = jwt.encode(
    {"iss": os.environ["ISSUER"], "iat": int(time.time()),
     "exp": int(time.time())+1200, "aud": "appstoreconnect-v1"},
    key, algorithm="ES256",
    headers={"kid": os.environ["KEY_ID"], "typ": "JWT"})
print(tok)
PY
)

# 直近で確定しているレポート日を数日さかのぼって探す（当日分はまだ無いことが多い）
fetch_day() {
  local d="$1"
  curl -sS -G "https://api.appstoreconnect.apple.com/v1/salesReports" \
    -H "Authorization: Bearer $JWT" \
    --data-urlencode "filter[frequency]=DAILY" \
    --data-urlencode "filter[reportType]=SUBSCRIPTION" \
    --data-urlencode "filter[reportSubType]=SUMMARY" \
    --data-urlencode "filter[vendorNumber]=$ASC_VENDOR_NUMBER" \
    --data-urlencode "filter[version]=1_4" \
    --data-urlencode "filter[reportDate]=$d" \
    -o /tmp/mm_asc_report.gz -w '%{http_code}'
}

found=""
for back in 1 2 3 4 5; do
  d=$(date -v-"${back}"d +%Y-%m-%d 2>/dev/null || date -d "-${back} day" +%Y-%m-%d)
  code=$(fetch_day "$d")
  if [[ "$code" == "200" ]]; then found="$d"; break; fi
done

if [[ -z "$found" ]]; then
  echo "  ${c_yellow}確定済みレポートが見つからない（権限/Vendor番号を確認）${c_reset}"
  exit 0
fi

echo "  レポート日: $found"
# TSV を展開して主要列を集計（アクティブ標準価格サブスク数など）
gunzip -c /tmp/mm_asc_report.gz > /tmp/mm_asc_report.tsv 2>/dev/null || { echo "  展開失敗"; exit 0; }

python3 - <<'PY'
import csv
rows = list(csv.DictReader(open("/tmp/mm_asc_report.tsv"), delimiter="\t"))
if not rows:
    print("  行なし"); raise SystemExit
# 列名はレポートバージョンで変わるため緩く拾う
def col(r, *names):
    for n in names:
        if n in r: return r[n]
    return ""
tot_active = 0
for r in rows:
    v = col(r, "Active Standard Price Subscriptions", "Active Subscriptions")
    try: tot_active += int(v or 0)
    except: pass
print(f"  アクティブサブスク合計: {tot_active}")
# プラン別内訳
print("  プラン別:")
for r in rows[:12]:
    name = col(r, "Subscription Name", "App Name")
    dur  = col(r, "Standard Subscription Duration", "Subscription Duration")
    act  = col(r, "Active Standard Price Subscriptions", "Active Subscriptions")
    print(f"    {name} {dur}\t{act}")
PY
