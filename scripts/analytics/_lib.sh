#!/bin/bash
# 共通ヘルパー。各スクリプトの冒頭で source する。
set -euo pipefail

ANALYTICS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SECRETS_FILE="$ANALYTICS_DIR/secrets.env"

if [[ -f "$SECRETS_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a; source "$SECRETS_FILE"; set +a
else
  echo "⚠️  $SECRETS_FILE が無い。secrets.env.example をコピーして値を埋めて。" >&2
fi

# 期間（日数）。引数 --days N で上書き可。デフォルト30日。
DAYS="${DAYS:-30}"
for ((i=1; i<=$#; i++)); do
  if [[ "${!i}" == "--days" ]]; then j=$((i+1)); DAYS="${!j}"; fi
done

c_green=$'\033[32m'; c_cyan=$'\033[36m'; c_yellow=$'\033[33m'; c_dim=$'\033[2m'; c_bold=$'\033[1m'; c_reset=$'\033[0m'

hr() { printf '%s\n' "────────────────────────────────────────────"; }
section() { printf '\n%s%s%s\n' "$c_bold$c_cyan" "$1" "$c_reset"; }

require() {
  local name="$1"
  if [[ -z "${!name:-}" ]]; then
    echo "${c_yellow}skip: $name 未設定${c_reset}" >&2
    return 1
  fi
}
