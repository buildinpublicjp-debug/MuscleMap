import Foundation
#if canImport(PostHog)
import PostHog
#endif

// MARK: - アプリ定数

enum AppConstants {
    /// App Store URL
    static let appStoreURL = "https://apps.apple.com/app/id6758854092"

    /// アプリ名
    static let appName = "MuscleMap"

    /// シェア用ハッシュタグ
    static let shareHashtag = "#MuscleMap"
}

// MARK: - 計測（PostHog ラッパー）

/// 計測ラッパー — PostHog を薄く包む。
///
/// 設計（docs: vault Projects/MuscleMap/analytics_funnel_plan.md）:
/// - オンボ離脱ファネル / 課金ファネル / 定着 を捕捉
/// - 個人特定情報は送らない（匿名 distinct_id のみ）
///
/// SDK 非依存設計:
/// - `#if canImport(PostHog)` でガードしているので、PostHog SDK 未追加でもビルドが通る
/// - SDK を Xcode で追加した瞬間に実送信が有効化される（コード変更不要）
///
/// 設置場所メモ: 本来 Analytics.swift として独立させたいが、MuscleMap は手作り pbxproj で
/// 新規ファイルのターゲット登録が要る。登録済みの本ファイルに同居させて確実にビルドを通す。
/// PostHog SDK を Xcode で追加するタイミングで Analytics.swift へ切り出すのは任意。
enum Analytics {

    // PostHog（US Cloud）。phc_ キーは write-only の公開キーでクライアント埋め込み前提（RevenueCat の appl_ と同じ扱い）。
    private static let apiKey = "phc_vmVeCz6QLuvKD4o5VKSAJsyvny5tYMu7XHzaBeK9YS3e"
    private static let host = "https://us.i.posthog.com"

    /// アプリ起動時に1回。MuscleMapApp から呼ぶ。
    static func configure() {
        #if canImport(PostHog)
        let config = PostHogConfig(apiKey: apiKey, host: host)
        config.captureScreenViews = false
        config.captureApplicationLifecycleEvents = true
        PostHogSDK.shared.setup(config)
        #endif
    }

    /// 機能利用を記録する糖衣。`feature_used` イベントに feature 名を載せる。
    /// PostHog で feature ごとの利用数/利用ユーザー数を横棒で出せる（使われてる/死んでる機能の可視化）。
    static func feature(_ name: String, _ props: [String: Any] = [:]) {
        var merged = props
        merged["feature"] = name
        capture(Event.featureUsed, merged)
    }

    /// イベント送信。props は任意。
    /// 動作確認のため DEBUG でも実送信し、environment プロパティで debug/production を区別する。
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
        static let paywallPurchaseTapped = "paywall_purchase_tapped"   // 購入ボタンを押した（意図）
        static let paywallPurchased = "paywall_purchased"              // 課金完了
        static let paywallPurchaseCancelled = "paywall_purchase_cancelled" // SKシートでキャンセル
        static let paywallPurchaseFailed = "paywall_purchase_failed"   // 購入エラー
        static let paywallDismissed = "paywall_dismissed"
        // 定着
        static let workoutRecorded = "workout_recorded"
        // 機能利用（使われてる/使われてない機能の可視化）
        static let featureUsed = "feature_used"
    }

    /// feature 名の集約（タイプミス防止）。ここに無い名前は使わない。
    /// 実在する機能のみ。新機能を足したらここに1行追加して入口に Analytics.feature(...) を仕込む。
    enum Feature {
        static let workoutShare = "workout_share"          // ワークアウトシェアカード書き出し
        static let menuPreview = "menu_preview"            // メニュープレビューシート
        static let menuStarted = "menu_started"            // おすすめメニューからワークアウト開始
        static let routineEdit = "routine_edit"            // ルーティン編集画面
        static let recoveryDetail = "recovery_detail"      // フルスクリーン回復マップ
        static let historyMap = "history_map"              // 履歴(マップ表示)
        static let historyCalendar = "history_calendar"    // 履歴(カレンダー表示)
        static let exerciseDetail = "exercise_detail"      // 種目詳細
        static let muscleDetail = "muscle_detail"          // 部位詳細(2D)
        static let exerciseLibrary = "exercise_library"    // 種目辞典タブ
        static let rewind = "rewind"                       // Muscle Rewind 再生
        static let rewindShare = "rewind_share"            // Rewind シェアカード書き出し
    }
}
