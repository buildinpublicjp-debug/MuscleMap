#!/bin/bash
# MuscleMap 改善ダッシュボード — PostHog + RevenueCat + ASC を一発で。
# 使い方: ./scripts/analytics/dashboard.sh [--days 30]
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

printf '\033[1m═══ MuscleMap 改善ダッシュボード ═══\033[0m\n'

bash "$DIR/posthog.sh" "$@"     || true
bash "$DIR/revenuecat.sh" "$@"  || true
bash "$DIR/asc.sh" "$@"         || true

printf '\n\033[2m読み方: 課金CVR(paywall_shown→purchased)とオンボ完了率が改善の二大KPI。\033[0m\n'
