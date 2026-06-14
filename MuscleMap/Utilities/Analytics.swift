import Foundation
#if canImport(PostHog)
import PostHog
#endif

/// 計測ラッパー — PostHog を薄く包む。
///
/// 設計（docs: vault Projects/MuscleMap/analytics_funnel_plan.md）:
/// - オンボ離脱ファネル / 課金ファネル / 定着 を捕捉
/// - 個人特定情報は送らない（匿名 distinct_id のみ）
/// - DEBUG ビルドは PostHog に送らずコンソールログのみ（本番ファネルを開発ノイズで汚さない）
///
/// SDK 非依存設計:
/// - `#if canImport(PostHog)` でガードしているので、PostHog SDK 未追加でもビルドが通る
/// - SDK を Xcode で追加した瞬間に実送信が有効化される（コード変更不要）
enum Analytics {

    // PostHog（US Cloud）。phc_ キーは write-only の公開キーでクライアント埋め込み前提（RevenueCat の appl_ と同じ扱い）。
    private static let apiKey = "phc_vmVeCz6QLuvKD4o5VKSAJsyvny5tYMu7XHzaBeK9YS3e"
    private static let host = "https://us.i.posthog.com"

    /// アプリ起動時に1回。MuscleMapApp から呼ぶ。
    static func configure() {
        #if canImport(PostHog)
        let config = PostHogConfig(apiKey: apiKey, host: host)
        // セッション録画は使わない（プライバシー + コスト）。イベントのみ。
        config.captureScreenViews = false
        config.captureApplicationLifecycleEvents = true
        PostHogSDK.shared.setup(config)
        #endif
    }

    /// イベント送信。props は任意。
    /// DEBUG/本番を environment プロパティで区別して送る（PostHog 側でフィルタできる）。
    /// 動作確認のため DEBUG でも実送信する。本番ファネルは environment=production で絞る。
    static func capture(_ event: String, _ props: [String: Any] = [:]) {
        #if DEBUG
        print("[Analytics] \(event)\(props.isEmpty ? "" : " \(props)")")
        let env = "debug"
        #else
        let env = "production"
        #endif
        #if canImport(PostHog)
        var merged = props
        merged["environment"] = env
        PostHogSDK.shared.capture(event, properties: merged)
        #endif
    }

    // MARK: - イベント定義（タイプミス防止のためここに集約）

    enum Event {
        // オンボファネル
        static let onboardingStarted = "onboarding_started"
        static let onboardingStepCompleted = "onboarding_step_completed"
        static let onboardingCompleted = "onboarding_completed"
        // 課金ファネル
        static let paywallShown = "paywall_shown"
        static let paywallPurchased = "paywall_purchased"
        static let paywallDismissed = "paywall_dismissed"
        // 定着
        static let workoutRecorded = "workout_recorded"
    }
}
