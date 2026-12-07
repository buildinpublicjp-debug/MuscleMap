import SwiftUI

// MARK: - Rewind サマリーシート + シェアカード
// 再生完了後に表示する集計。カードは 360×360pt → @3x で 1080×1080px 書き出し。

struct RewindSummarySheet: View {
    let summary: RewindSummary
    let lastFrameMapping: [String: Int]

    @Environment(\.dismiss) private var dismiss
    @State private var renderedImage: UIImage?
    @State private var showShareSheet = false

    private var isJapanese: Bool {
        LocalizationManager.shared.currentLanguage == .japanese
    }

    var body: some View {
        ZStack {
            Color.mmBgSecondary.ignoresSafeArea()

            VStack(spacing: 24) {
                Text(isJapanese ? "あなたのRewind" : "Your Rewind")
                    .font(.title2.bold())
                    .foregroundStyle(Color.mmTextPrimary)
                    .padding(.top, 24)

                // カードプレビュー
                RewindShareCard(summary: summary, muscleMapping: lastFrameMapping)
                    .frame(width: 320, height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: Color.mmAccentPrimary.opacity(0.15), radius: 16)

                Spacer()

                // シェアCTA
                Button {
                    renderAndShare()
                    HapticManager.mediumTap()
                } label: {
                    Label(isJapanese ? "シェアする" : "Share", systemImage: "square.and.arrow.up")
                        .font(.body.bold())
                        .foregroundStyle(Color.mmBgPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.mmAccentPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .accessibilityIdentifier("rewind_share_button")
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showShareSheet) {
            if let image = renderedImage {
                ShareSheet(items: [image, shareText])
            }
        }
    }

    private var shareText: String {
        isJapanese
            ? "MuscleMap で記録 \(AppConstants.appStoreURL)"
            : "Tracked with MuscleMap \(AppConstants.appStoreURL)"
    }

    private func renderAndShare() {
        let card = RewindShareCard(summary: summary, muscleMapping: lastFrameMapping)
            .frame(width: 360, height: 360)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            renderedImage = image
            showShareSheet = true
            Analytics.feature(Analytics.Feature.rewindShare)
        }
    }
}

// MARK: - シェアカード本体（360×360pt / 常にダーク）

struct RewindShareCard: View {
    let summary: RewindSummary
    let muscleMapping: [String: Int]

    private var isJapanese: Bool {
        LocalizationManager.shared.currentLanguage == .japanese
    }

    private var periodString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM.dd"
        return "\(formatter.string(from: summary.periodStart)) - \(formatter.string(from: summary.periodEnd))"
    }

    var body: some View {
        VStack(spacing: 12) {
            // ヘッダー
            HStack {
                Text("MuscleMap")
                    .font(.caption.bold())
                    .foregroundStyle(Color.mmTextPrimary)
                Spacer()
                Text(periodString)
                    .font(.caption2)
                    .foregroundStyle(Color.mmTextSecondary)
                    .monospacedDigit()
            }

            Text("MUSCLE REWIND")
                .font(.subheadline.bold())
                .foregroundStyle(Color.mmAccentPrimary)
                .tracking(3)

            // 筋肉マップ（前面・背面 + グロー）
            ShareMuscleMapView(
                muscleMapping: muscleMapping,
                mapHeight: 130,
                glowEnabled: true
            )

            // メインスタット: 総ボリューム
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(Int(summary.totalVolume))")
                        .font(.system(size: 40, weight: .heavy))
                        .foregroundStyle(Color.mmTextPrimary)
                        .monospacedDigit()
                    Text("kg")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.mmTextSecondary)
                }
                Text(isJapanese ? "総ボリューム" : "TOTAL VOLUME")
                    .font(.caption2)
                    .foregroundStyle(Color.mmTextSecondary)
                    .tracking(1.5)
            }

            // サブスタット
            HStack(spacing: 0) {
                statBox(value: "\(summary.sessionCount)",
                        label: isJapanese ? "ワークアウト" : "Workouts")
                divider
                statBox(value: "\(summary.totalSets)",
                        label: isJapanese ? "セット" : "Sets")
                divider
                statBox(value: summary.topMuscle?.localizedName ?? "-",
                        label: isJapanese ? "最多部位" : "Top Muscle")
            }

            // フッター
            Text("MuscleMap — Track Your Muscles")
                .font(.system(size: 9))
                .foregroundStyle(Color.mmTextSecondary.opacity(0.7))
        }
        .padding(20)
        .frame(width: 360, height: 360)
        .background(
            LinearGradient(
                colors: [Color(hex: "#0A0A0A"), Color(hex: "#1A1A2E")],
                startPoint: .top, endPoint: .bottom
            )
        )
        .environment(\.colorScheme, .dark)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.mmTextSecondary.opacity(0.3))
            .frame(width: 1, height: 24)
    }

    private func statBox(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.mmTextPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(Color.mmTextSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Preview

#Preview {
    ZStack {
        Color.mmBgPrimary.ignoresSafeArea()
        RewindShareCard(
            summary: RewindSummary(
                periodStart: Date().addingTimeInterval(-86400 * 60),
                periodEnd: Date(),
                totalVolume: 48250,
                sessionCount: 24,
                totalSets: 312,
                topMuscle: .chestUpper,
                stimulatedMuscleCount: 18
            ),
            muscleMapping: [
                "chest_upper": 90, "chest_lower": 75, "lats": 60,
                "deltoid_anterior": 55, "biceps": 40, "quadriceps": 80
            ]
        )
    }
}
