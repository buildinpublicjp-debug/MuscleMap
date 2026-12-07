import SwiftUI
import SwiftData

// MARK: - 履歴・統計画面

/// 履歴画面の表示モード
enum HistoryViewMode: String, CaseIterable {
    case map = "マップ"
    case calendar = "カレンダー"

    var englishName: String {
        switch self {
        case .map: return "Map"
        case .calendar: return "Calendar"
        }
    }

    @MainActor
    var localizedName: String {
        switch self {
        case .map: return L10n.historyMapTab
        case .calendar: return L10n.historyCalendarTab
        }
    }
}

struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel: HistoryViewModel?
    @State private var selectedCalendarDate: SelectedDate?
    @State private var selectedMuscle: SelectedMuscle?
    @State private var viewMode: HistoryViewMode = .map
    @State private var showingPaywall = false
    @State private var showingRewind = false

    /// シート表示用のラッパー（Identifiable対応）
    struct SelectedDate: Identifiable {
        let id = UUID()
        let date: Date
    }

    struct SelectedMuscle: Identifiable {
        let id = UUID()
        let muscle: Muscle
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.mmBgPrimary.ignoresSafeArea()

                if let vm = viewModel {
                    VStack(spacing: 0) {
                        // セグメントコントロール
                        Picker("View Mode", selection: $viewMode) {
                            ForEach(HistoryViewMode.allCases, id: \.self) { mode in
                                Text(mode.localizedName)
                                    .tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                        .onAppear {
                            Analytics.feature(viewMode == .map ? Analytics.Feature.historyMap : Analytics.Feature.historyCalendar)
                        }
                        .onChange(of: viewMode) { _, mode in
                            Analytics.feature(mode == .map ? Analytics.Feature.historyMap : Analytics.Feature.historyCalendar)
                        }

                        // コンテンツ切り替え
                        switch viewMode {
                        case .map:
                            HistoryMapView(
                                viewModel: vm,
                                onMuscleTap: { muscle in
                                    selectedMuscle = SelectedMuscle(muscle: muscle)
                                },
                                onProBannerTap: {
                                    showingPaywall = true
                                }
                            )
                        case .calendar:
                            HistoryCalendarView(
                                viewModel: vm,
                                onDateSelected: { date in
                                    selectedCalendarDate = SelectedDate(date: date)
                                }
                            )
                        }
                    }
                }
            }
            .navigationTitle(L10n.history)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                // Muscle Rewind 入口（タイムラプス再生）
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingRewind = true
                        HapticManager.lightTap()
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(Color.mmAccentPrimary)
                    }
                    .accessibilityIdentifier("history_rewind_button")
                }
            }
            .fullScreenCover(isPresented: $showingRewind) {
                MuscleRewindView()
            }
            .onAppear {
                if viewModel == nil {
                    viewModel = HistoryViewModel(modelContext: modelContext)
                }
                viewModel?.load()
            }
            .sheet(item: $selectedCalendarDate) { selected in
                DayWorkoutDetailView(date: selected.date)
            }
            .sheet(item: $selectedMuscle) { selected in
                if let vm = viewModel {
                    MuscleHistoryDetailSheet(
                        detail: vm.getMuscleHistoryDetail(for: selected.muscle),
                        period: vm.selectedPeriod
                    )
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }
            .onChange(of: viewMode) {
                HapticManager.lightTap()
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
        }
    }
}

// MARK: - Preview

#Preview {
    HistoryView()
        .modelContainer(for: [WorkoutSession.self, WorkoutSet.self, MuscleStimulation.self], inMemory: true)
}
