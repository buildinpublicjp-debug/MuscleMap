import SwiftUI

// MARK: - プロフィール入力画面（トレ歴 + ニックネーム）

/// オンボーディング短縮（2026-06-13）: 身長 / 体重 / 体脂肪 / BMI をこの画面から撤去。
/// - 身長・体脂肪・BMI はコア計算（回復 / スコア / PR）に未使用だったため削除。
/// - 体重は Strength Map・自重種目 PR に使うが、未入力でも 70kg で動く設計のため
///   オンボでは聞かず、設定（SettingsView）で任意入力に移行（既存の編集 UI あり）。
/// 残すのは「トレ経験」（プログラム強度に効く）と「ニックネーム」のみ。
struct ProfileInputPage: View {
    let onNext: () -> Void

    @State private var selectedExperience: TrainingExperience?
    @State private var nickname: String = AppState.shared.userProfile.nickname
    @State private var isProceeding = false
    @State private var appeared = false

    /// 経験選択肢の定義
    private struct ExpOption {
        let experience: TrainingExperience
        let icon: String
        let shortName: String
    }

    private var expOptions: [ExpOption] {
        [
            ExpOption(experience: .beginner, icon: "leaf.fill",
                      shortName: L10n.expNewbie),
            ExpOption(experience: .halfYear, icon: "dumbbell.fill",
                      shortName: L10n.expSixMonths),
            ExpOption(experience: .oneYearPlus, icon: "flame.fill",
                      shortName: L10n.expOneYearPlus),
            ExpOption(experience: .veteran, icon: "bolt.fill",
                      shortName: L10n.expVeteran),
        ]
    }

    /// 経験レベルに応じた筋肉マップ状態
    private var experienceMapStates: [Muscle: MuscleVisualState] {
        var states: [Muscle: MuscleVisualState] = [:]
        for muscle in Muscle.allCases {
            switch selectedExperience {
            case .beginner, .none:
                states[muscle] = .inactive
            case .halfYear:
                let earlyMuscles: Set<Muscle> = [.chestUpper, .chestLower, .biceps, .deltoidAnterior]
                states[muscle] = earlyMuscles.contains(muscle) ? .recovering(progress: 0.6) : .inactive
            case .oneYearPlus:
                let mainMuscles: Set<Muscle> = [.chestUpper, .chestLower, .lats, .quadriceps, .biceps, .triceps, .deltoidAnterior, .deltoidLateral]
                states[muscle] = mainMuscles.contains(muscle) ? .recovering(progress: 0.3) : .inactive
            case .veteran:
                states[muscle] = .recovering(progress: 0.2)
            }
        }
        return states
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 16) {
                    Spacer().frame(height: 16)

                    // タイトル
                    VStack(spacing: 6) {
                        Text(L10n.profileInputTitle)
                            .font(.system(size: 24, weight: .heavy))
                            .foregroundStyle(Color.mmOnboardingTextMain)
                            .multilineTextAlignment(.center)

                        Text(L10n.profileInputSubtitle)
                            .font(.system(size: 14))
                            .foregroundStyle(Color.mmOnboardingTextSub)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 20)

                    // 筋肉マップミニビュー（経験レベルで色が変わる）
                    MuscleMapView(muscleStates: experienceMapStates)
                        .frame(height: 100)
                        .frame(maxWidth: 240)
                        .frame(maxWidth: .infinity)
                        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: selectedExperience)
                        .opacity(appeared ? 1 : 0)

                    // セクション1: トレーニング経験（横並び4択）
                    experienceSection

                    // セクション2: ニックネーム
                    nicknameSection
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 20)

            // 次へボタン
            nextButton
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.mmOnboardingBg)
        .onAppear {
            isProceeding = false  // スワイプ戻り時にボタンを有効化

            // 既存の値を読み込み（経験を一度選んでいれば復元）
            let profile = AppState.shared.userProfile
            if profile.trainingExperience != .beginner {
                selectedExperience = profile.trainingExperience
            }
            nickname = profile.nickname

            withAnimation(.easeOut(duration: 0.5).delay(0.2)) {
                appeared = true
            }
        }
    }

    // MARK: - トレーニング経験セクション

    private var experienceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.trainingExpTitle)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.mmOnboardingTextMain)

            HStack(spacing: 8) {
                ForEach(expOptions, id: \.experience) { option in
                    expButton(option)
                }
            }

            if selectedExperience == nil {
                Text(L10n.expRecommendNewbie)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.mmOnboardingTextSub.opacity(0.7))
            }
        }
    }

    private func expButton(_ option: ExpOption) -> some View {
        let isSelected = selectedExperience == option.experience

        return Button {
            guard !isProceeding else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                selectedExperience = option.experience
            }
            HapticManager.lightTap()
            AppState.shared.userProfile.trainingExperience = option.experience
        } label: {
            VStack(spacing: 6) {
                Image(systemName: option.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? Color.mmOnboardingAccent : Color.mmOnboardingTextSub)

                Text(option.shortName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.mmOnboardingAccent : Color.mmOnboardingTextSub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(isSelected ? Color.mmOnboardingAccent.opacity(0.1) : Color.mmOnboardingCard)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isSelected ? Color.mmOnboardingAccent : Color.clear,
                        lineWidth: 1.5
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - ニックネームセクション

    private var nicknameSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L10n.profileNicknameLabel)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.mmOnboardingTextMain)

                Text(L10n.profileOptional)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.mmOnboardingTextSub)
            }

            TextField(L10n.nicknamePlaceholder, text: $nickname)
                .font(.system(size: 18))
                .foregroundStyle(Color.mmOnboardingTextMain)
                .padding(16)
                .background(Color.mmOnboardingCard)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .onChange(of: nickname) { _, newValue in
                    AppState.shared.userProfile.nickname = newValue
                }
        }
    }

    // MARK: - 次へボタン

    private var nextButton: some View {
        Button {
            guard !isProceeding, selectedExperience != nil else { return }
            isProceeding = true
            if let exp = selectedExperience {
                AppState.shared.userProfile.trainingExperience = exp
            }
            AppState.shared.userProfile.nickname = nickname
            HapticManager.mediumTap()
            onNext()
        } label: {
            Text(L10n.next)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(selectedExperience != nil ? Color.mmOnboardingBg : Color.mmOnboardingTextSub)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(
                    Group {
                        if selectedExperience != nil {
                            LinearGradient(
                                colors: [.mmOnboardingAccent, .mmOnboardingAccentDark],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        } else {
                            Color.mmOnboardingCard
                        }
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(selectedExperience == nil)
        .padding(.horizontal, 24)
        .padding(.bottom, 32)
        .animation(.easeInOut(duration: 0.2), value: selectedExperience != nil)
        .opacity(appeared ? 1 : 0)
    }
}

#Preview {
    ZStack {
        Color.mmOnboardingBg.ignoresSafeArea()
        ProfileInputPage(onNext: {})
    }
}
