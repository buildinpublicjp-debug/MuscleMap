# MuscleMap Analytics CLI

課金・継続・オンボの実数値を **API で** 一発確認するためのスクリプト群。
改善の優先度を「勘」でなく「数字」で決めるための土台。

## セットアップ（初回だけ）

```bash
cp scripts/analytics/secrets.env.example scripts/analytics/secrets.env
# secrets.env を開いて値を埋める（*.env なのでコミットされない）
```

必要なキー（`secrets.env.example` にコメント付き）:

| ソース | 必要なもの | 取得場所 |
|:---|:---|:---|
| PostHog | Personal API Key (read) + Project ID | Settings → Personal API keys / Project |
| RevenueCat | Secret API Key v2 (`sk_`) + Project ID | Project settings → API keys |
| App Store Connect | Key ID + Issuer ID + .p8 + Vendor番号 | upload.sh と同じキー流用可 |

## 使い方

```bash
# 全部まとめて（直近30日）
./scripts/analytics/dashboard.sh

# 期間指定
./scripts/analytics/dashboard.sh --days 7

# 個別
./scripts/analytics/posthog.sh      # オンボ完了率 / 課金CVR / 定着
./scripts/analytics/revenuecat.sh   # MRR / アクティブサブ / トライアル
./scripts/analytics/asc.sh          # サブスク実数（一次ソース）
```

一部キーだけ埋めても動く（未設定ソースは skip）。

## 二大KPI

1. **課金CVR** = `paywall_purchased / paywall_shown`（source別に見る）
2. **オンボ完了率** = `onboarding_completed / onboarding_started`（step別離脱）

この2つが改善の最優先ターゲット。
