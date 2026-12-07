import SwiftUI
import SwiftData

// MARK: - Muscle Rewind（筋肉タイムラプス再生）
// 過去のワークアウト履歴を日送りで再生し、筋肉マップが塗り変わっていく様子を見せる。
// 溜まった記録が「動く絵」になる、既存ユーザーへのご褒美機能。

struct MuscleRewindView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel: RewindViewModel?
    @State private var frameIndex: Int = 0
    @State private var isPlaying = false
    @State private var showSummary = false
    @State private var showingPaywall = false
    @State private var playbackTask: Task<Void, Never>?

    private var isJapanese: Bool {
        LocalizationManager.shared.currentLanguage == .japanese
    }

    private var isPremium: Bool {
        PurchaseManager.shared.isPremium
    }

    /// 1フレームの表示時間（全体約8秒に収まるよう調整）
    private var frameDuration: Double {
        guard let count = viewModel?.frames.count, count > 0 else { return 0.1 }
        return min(0.25, max(0.05, 8.0 / Double(count)))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // シェアカードと同系のダークグラデ背景
                LinearGradient(
                    colors: [Color(hex: "#0A0A0A"), Color(hex: "#1A1A2E")],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea()

                if let vm = viewModel {
                    if vm.hasEnoughData {
                        playerContent(vm)
                    } else {
                        emptyState
                    }
                }
            }
            .navigationTitle("Muscle Rewind")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.mmTextSecondary)
                    }
                }
            }
            .onAppear {
                if viewModel == nil {
                    let vm = RewindViewModel(modelContext: modelContext)
                    vm.load(isPremium: isPremium)
                    viewModel = vm
                    Analytics.feature(Analytics.Feature.rewind)
                    // 開いたら自動再生
                    if vm.hasEnoughData {
                        startPlayback()
                    }
                }
            }
            .onDisappear {
                playbackTask?.cancel()
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - プレイヤー本体

    @ViewBuilder
    private func playerContent(_ vm: RewindViewModel) -> some View {
        let frames = vm.frames
        let frame = frames[min(frameIndex, frames.count - 1)]

        VStack(spacing: 16) {
            // 日付表示（L2相当）
            Text(dateLabel(frame.date))
                .font(.title2.bold())
                .foregroundStyle(Color.mmTextPrimary)
                .monospacedDigit()
                .padding(.top, 8)

            // 筋肉マップ（画面の主役、上部1/3以上）
            ShareMuscleMapView(
                muscleMapping: frame.mapping,
                mapHeight: 300,
                glowEnabled: true
            )
            .animation(.easeOut(duration: 0.12), value: frameIndex)

            // 累計ボリューム（数値をカウントアップ表示）
            VStack(spacing: 2) {
                Text("\(Int(frame.cumulativeVolume))")
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundStyle(Color.mmAccentPrimary)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: frame.cumulativeVolume))
                Text(isJapanese ? "累計ボリューム (kg)" : "TOTAL VOLUME (kg)")
                    .font(.caption)
                    .foregroundStyle(Color.mmTextSecondary)
                    .tracking(1.5)
            }

            // セッション数
            Text(isJapanese
                 ? "\(frame.cumulativeSessions) ワークアウト"
                 : "\(frame.cumulativeSessions) workouts")
                .font(.subheadline.bold())
                .foregroundStyle(Color.mmTextSecondary)
                .monospacedDigit()

            Spacer()

            // シークバー + 再生コントロール
            controls(frames: frames)
        }
        .padding(.horizontal, 16)
        .sheet(isPresented: $showSummary) {
            if let summary = vm.summary {
                RewindSummarySheet(summary: summary, lastFrameMapping: frames.last?.mapping ?? [:])
                    .presentationDetents([.large])
            }
        }
    }

    // MARK: - コントロール

    @ViewBuilder
    private func controls(frames: [RewindFrame]) -> some View {
        VStack(spacing: 12) {
            Slider(
                value: Binding(
                    get: { Double(frameIndex) },
                    set: { newValue in
                        pausePlayback()
                        frameIndex = Int(newValue)
                    }
                ),
                in: 0...Double(max(1, frames.count - 1))
            )
            .tint(Color.mmAccentPrimary)

            HStack(spacing: 24) {
                // 無料ユーザー: 全期間解放バナー
                if !isPremium {
                    Button {
                        showingPaywall = true
                    } label: {
                        Label(isJapanese ? "全期間を見る" : "Full history",
                              systemImage: "lock.fill")
                            .font(.caption.bold())
                            .foregroundStyle(Color.mmAccentSecondary)
                    }
                }

                Spacer()

                // 再生/一時停止
                Button {
                    if isPlaying {
                        pausePlayback()
                    } else {
                        if frameIndex >= frames.count - 1 { frameIndex = 0 }
                        startPlayback()
                    }
                    HapticManager.lightTap()
                } label: {
                    Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(Color.mmAccentPrimary)
                }
                .accessibilityIdentifier("rewind_play_button")

                Spacer()

                // サマリー表示
                Button {
                    pausePlayback()
                    showSummary = true
                } label: {
                    Label(isJapanese ? "まとめ" : "Summary",
                          systemImage: "square.and.arrow.up")
                        .font(.caption.bold())
                        .foregroundStyle(Color.mmTextSecondary)
                }
                .accessibilityIdentifier("rewind_summary_button")
            }
        }
        .padding(.bottom, 16)
    }

    // MARK: - 空状態

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 56))
                .foregroundStyle(Color.mmTextSecondary)
            Text(isJapanese
                 ? "記録が2回以上たまるとRewindが再生できる"
                 : "Record at least 2 workouts to play your Rewind")
                .font(.body)
                .foregroundStyle(Color.mmTextSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    // MARK: - 再生制御

    private func startPlayback() {
        isPlaying = true
        playbackTask?.cancel()
        playbackTask = Task {
            guard let vm = viewModel else { return }
            while !Task.isCancelled && frameIndex < vm.frames.count - 1 {
                try? await Task.sleep(nanoseconds: UInt64(frameDuration * 1_000_000_000))
                if Task.isCancelled { return }
                frameIndex += 1
                // トレ日は軽いハプティクスで「刻む」
                if vm.frames[frameIndex].isTrainingDay {
                    HapticManager.lightTap()
                }
            }
            if !Task.isCancelled {
                isPlaying = false
                // 再生完了 → 自動でサマリーへ
                try? await Task.sleep(nanoseconds: 600_000_000)
                if !Task.isCancelled {
                    showSummary = true
                }
            }
        }
    }

    private func pausePlayback() {
        isPlaying = false
        playbackTask?.cancel()
    }

    // MARK: - 日付ラベル

    private func dateLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = isJapanese ? "M月d日 (E)" : "MMM d (E)"
        formatter.locale = Locale(identifier: isJapanese ? "ja_JP" : "en_US")
        return formatter.string(from: date)
    }
}

// MARK: - Preview

#Preview {
    MuscleRewindView()
        .modelContainer(for: [WorkoutSession.self, WorkoutSet.self, MuscleStimulation.self], inMemory: true)
}
