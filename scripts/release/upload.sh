#!/bin/bash
# MuscleMap — App Store Connect アップロード自動化
# archive → export(.ipa) → ASC アップロード までを一発で。審査の最終「提出」だけ web に残る。
#
# 必要なもの（初回だけ zDOG が App Store Connect で作る、5分）:
#   1. appstoreconnect.apple.com → Users and Access → Integrations → App Store Connect API
#   2. 「+」でキー生成（Access: App Manager）。.p8 をダウンロード（1回のみ）、Key ID と Issuer ID を控える
#   3. .p8 を ~/.appstoreconnect/private_keys/AuthKey_<KEYID>.p8 に置く
#   4. 下の環境変数を埋める or 実行時に渡す
#
# 使い方:
#   ASC_KEY_ID=XXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-... ./scripts/release/upload.sh
#
# ⚠️ まだ未検証（API キーが無いため通しテストしていない）。キーが来たら 1 回検証する。

set -euo pipefail
cd "$(dirname "$0")/../.."

SCHEME="MuscleMap"
BUILD_DIR="build"
ARCHIVE_PATH="$BUILD_DIR/MuscleMap.xcarchive"
EXPORT_PATH="$BUILD_DIR/export"
EXPORT_OPTS="scripts/release/exportOptions.plist"

: "${ASC_KEY_ID:?ASC_KEY_ID 未設定。App Store Connect API キーの Key ID を渡してください}"
: "${ASC_ISSUER_ID:?ASC_ISSUER_ID 未設定。Issuer ID を渡してください}"

echo "==> 1/3 archive"
xcodebuild archive \
  -scheme "$SCHEME" \
  -archivePath "$ARCHIVE_PATH" \
  -destination 'generic/platform=iOS' \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-CSQ9X74Y5Z}"

echo "==> 2/3 export (.ipa)"
rm -rf "$EXPORT_PATH"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist "$EXPORT_OPTS" \
  -allowProvisioningUpdates

IPA="$(ls "$EXPORT_PATH"/*.ipa | head -1)"
echo "    ipa: $IPA"

echo "==> 3/3 upload to App Store Connect"
xcrun altool --upload-app -t ios -f "$IPA" \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"

echo "==> 完了。あとは App Store Connect の web で新バージョンを審査提出する（最終ボタンのみ手作業）。"
