import Foundation
import SwiftData

// MARK: - Muscle Rewind ViewModel
// 過去のワークアウト履歴から「日ごとの筋肉マップ状態」を再構築し、
// タイムラプス再生用のフレーム列を生成する。

/// 1日分のリプレイフレーム
struct RewindFrame: Identifiable {
    var id: Date { date }
    let date: Date
    /// 筋肉ID(snake_case) → 残存刺激度% (0-100)。回復とともに減衰する
    let mapping: [String: Int]
    /// この日までの累計ボリューム(kg)
    let cumulativeVolume: Double
    /// この日までの累計セッション数
    let cumulativeSessions: Int
    /// この日がトレーニング日か
    let isTrainingDay: Bool
}

/// リプレイ全体のサマリー（最終カード用）
struct RewindSummary {
    let periodStart: Date
    let periodEnd: Date
    let totalVolume: Double
    let sessionCount: Int
    let totalSets: Int
    let topMuscle: Muscle?
    let stimulatedMuscleCount: Int
}

@MainActor
@Observable
class RewindViewModel {
    private let workoutRepo: WorkoutRepository
    private let exerciseStore: ExerciseStore

    /// 再生フレーム列（古い→新しい）
    var frames: [RewindFrame] = []
    /// 最終サマリー
    var summary: RewindSummary?
    /// 履歴が短すぎて再生できない（トレ日2日未満）
    var hasEnoughData: Bool = false

    /// 無料ユーザーの遡り上限（日）
    static let freeLookbackDays = 28
    /// Proの遡り上限（日）— メモリ保護のため1年で打ち切り
    static let proLookbackDays = 365

    init(modelContext: ModelContext) {
        self.workoutRepo = WorkoutRepository(modelContext: modelContext)
        self.exerciseStore = ExerciseStore.shared
    }

    /// フレーム列を構築する
    /// - Parameter isPremium: true なら全期間（最大1年）、false なら直近28日
    func load(isPremium: Bool) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let lookback = isPremium ? Self.proLookbackDays : Self.freeLookbackDays

        // 全セッション取得（空セッション除外、古い順）
        let sessions = workoutRepo.fetchRecentSessions(limit: 1000)
            .filter { !$0.sets.isEmpty }
            .sorted { $0.startDate < $1.startDate }

        guard let firstDate = sessions.first?.startDate else {
            hasEnoughData = false
            return
        }

        // 再生開始日 = max(初回トレ日, 遡り上限)
        let lookbackStart = calendar.date(byAdding: .day, value: -lookback, to: today) ?? today
        let startDay = max(calendar.startOfDay(for: firstDate), lookbackStart)

        // 刺激イベント: 日単位で (筋肉 → 最大刺激度, セット数) を集計
        struct StimEvent {
            let day: Date
            let muscle: Muscle
            let intensity: Int   // 0-100
            let sets: Int
        }
        var eventsByDay: [Date: [Muscle: (intensity: Int, sets: Int)]] = [:]
        var dailyVolume: [Date: Double] = [:]
        var dailySets: [Date: Int] = [:]
        var muscleSetTotals: [Muscle: Int] = [:]

        for session in sessions {
            let day = calendar.startOfDay(for: session.startDate)
            for ws in session.sets {
                dailyVolume[day, default: 0] += ws.weight * Double(ws.reps)
                dailySets[day, default: 0] += 1
                guard let exercise = exerciseStore.exercise(for: ws.exerciseId) else { continue }
                for (muscleId, intensity) in exercise.muscleMapping {
                    guard let muscle = Muscle(rawValue: muscleId) else { continue }
                    var entry = eventsByDay[day] ?? [:]
                    let prev = entry[muscle] ?? (intensity: 0, sets: 0)
                    entry[muscle] = (intensity: max(prev.intensity, intensity), sets: prev.sets + 1)
                    eventsByDay[day] = entry
                    if day >= startDay {
                        muscleSetTotals[muscle, default: 0] += 1
                    }
                }
            }
        }

        var events: [StimEvent] = []
        for (day, muscles) in eventsByDay {
            for (muscle, value) in muscles {
                events.append(StimEvent(day: day, muscle: muscle, intensity: value.intensity, sets: value.sets))
            }
        }

        // 日ごとにフレームを構築
        var result: [RewindFrame] = []
        var cumVolume: Double = 0
        var cumSessions = 0
        let sessionDays = Set(sessions.map { calendar.startOfDay(for: $0.startDate) })

        var day = startDay
        while day <= today {
            // その日終了時点の残存刺激（回復計算で減衰）
            let frameTime = calendar.date(byAdding: .hour, value: 23, to: day) ?? day
            var mapping: [String: Int] = [:]
            for event in events where event.day <= day {
                let stimTime = calendar.date(byAdding: .hour, value: 18, to: event.day) ?? event.day
                let progress = RecoveryCalculator.recoveryProgress(
                    stimulationDate: stimTime,
                    muscle: event.muscle,
                    totalSets: event.sets,
                    now: frameTime
                )
                let residual = Int(Double(event.intensity) * (1.0 - progress))
                if residual > 0 {
                    let key = event.muscle.rawValue
                    mapping[key] = max(mapping[key] ?? 0, residual)
                }
            }

            let isTraining = sessionDays.contains(day)
            if isTraining {
                cumVolume += dailyVolume[day] ?? 0
                cumSessions += 1
            }

            result.append(RewindFrame(
                date: day,
                mapping: mapping,
                cumulativeVolume: cumVolume,
                cumulativeSessions: cumSessions,
                isTrainingDay: isTraining
            ))

            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        frames = result
        hasEnoughData = cumSessions >= 2

        let periodSets = dailySets.filter { $0.key >= startDay }.values.reduce(0, +)
        let topMuscle = muscleSetTotals.max { $0.value < $1.value }?.key
        summary = RewindSummary(
            periodStart: startDay,
            periodEnd: today,
            totalVolume: cumVolume,
            sessionCount: cumSessions,
            totalSets: periodSets,
            topMuscle: topMuscle,
            stimulatedMuscleCount: muscleSetTotals.count
        )
    }
}
