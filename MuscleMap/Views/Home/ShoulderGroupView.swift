import SwiftUI

// MARK: - 効かせ地図: 肩グループ専用画面（テンプレ実装）
//
// 部位グループを大きく出し、サブ筋肉（三角筋 前部/横部/後部）を独立して
// 発光・タップできるようにする画面。選んだヘッドに「一番効く種目」を刺激度順で出す。
// マッスルマインドコネクション＝「ここを効かせる」意識を作るのが狙い。
//
// ※ 筋肉の図は現状ベクター仮アート。将来この diagram を本物の解剖イラストに差し替える。
//   仕組み（発光・タップ・種目グリッド）はそのまま使い回せる。他部位もこのテンプレを複製する。

/// 三角筋の3ヘッド
private enum DeltHead: String, CaseIterable, Identifiable {
    case anterior, lateral, posterior
    var id: String { rawValue }
    var titleJA: String {
        switch self {
        case .anterior: return "前部"
        case .lateral: return "横部"
        case .posterior: return "後部"
        }
    }
    var fullJA: String {
        switch self {
        case .anterior: return "三角筋 前部"
        case .lateral: return "三角筋 横部"
        case .posterior: return "三角筋 後部"
        }
    }
    var muscle: Muscle {
        switch self {
        case .anterior: return .deltoidAnterior
        case .lateral: return .deltoidLateral
        case .posterior: return .deltoidPosterior
        }
    }
    init(muscle: Muscle) {
        switch muscle {
        case .deltoidAnterior: self = .anterior
        case .deltoidPosterior: self = .posterior
        default: self = .lateral
        }
    }
}

struct ShoulderGroupView: View {
    @State private var selected: DeltHead
    @Environment(\.dismiss) private var dismiss

    init(initial: Muscle = .deltoidLateral) {
        _selected = State(initialValue: DeltHead(muscle: initial))
    }

    private var exercises: [ExerciseDefinition] {
        ExerciseStore.shared.exercises(targeting: selected.muscle)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#0C0C10"), Color(hex: "#16161C")],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                diagram.frame(height: 290)
                segmentPills.padding(.top, 4)
                exerciseSection
            }
        }
        .onAppear { ExerciseStore.shared.loadIfNeeded() }
    }

    // MARK: ヘッダー
    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("DELTOID").font(.system(size: 12, weight: .bold)).tracking(3)
                    .foregroundStyle(Color.mmAccentPrimary)
                Text(L10n.categoryShoulders).font(.system(size: 30, weight: .heavy)).foregroundStyle(.white)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 36, height: 36).background(Color.white.opacity(0.08)).clipShape(Circle())
            }
        }
        .padding(.horizontal, 20).padding(.top, 16)
    }

    // MARK: 肩ダイアグラム（丸い3ヘッドが発光）
    private var diagram: some View {
        GeometryReader { geo in
            let rect = geo.frame(in: .local)
            ZStack {
                armPath(rect).fill(LinearGradient(colors: [Color(hex: "#26262C"), Color(hex: "#191920")],
                                                  startPoint: .top, endPoint: .bottom))
                torsoPath(rect).fill(Color(hex: "#1E1E24"))
                ForEach(DeltHead.allCases) { head in
                    if head != selected { lobeView(head, rect: rect, isSelected: false) }
                }
                lobeView(selected, rect: rect, isSelected: true)
            }
        }
    }

    @ViewBuilder
    private func lobeView(_ head: DeltHead, rect: CGRect, isSelected: Bool) -> some View {
        let path = lobePath(head, rect: rect)
        ZStack {
            path.fill(
                isSelected
                ? LinearGradient(colors: [Color.mmAccentPrimary, Color(hex: "#00A878")], startPoint: .top, endPoint: .bottom)
                : LinearGradient(colors: [Color(hex: "#3C3C45"), Color(hex: "#2B2B32")], startPoint: .top, endPoint: .bottom)
            )
            path.stroke(isSelected ? Color.white.opacity(0.6) : Color.white.opacity(0.10),
                        lineWidth: isSelected ? 1.4 : 1)
            striations(head, rect: rect)
                .stroke(isSelected ? Color(hex: "#0A2A20").opacity(0.4) : Color.white.opacity(0.06),
                        style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
        .shadow(color: isSelected ? Color.mmAccentPrimary.opacity(0.5) : .clear, radius: isSelected ? 20 : 0)
        .contentShape(path)
        .onTapGesture {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { selected = head }
            HapticManager.lightTap()
        }
    }

    // MARK: セグメント切替ピル
    private var segmentPills: some View {
        HStack(spacing: 8) {
            ForEach(DeltHead.allCases) { head in
                let on = head == selected
                Text(head.titleJA)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(on ? Color.mmBgPrimary : .white.opacity(0.75))
                    .padding(.vertical, 8).frame(maxWidth: .infinity)
                    .background(on ? Color.mmAccentPrimary : Color.white.opacity(0.06)).clipShape(Capsule())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { selected = head }
                        HapticManager.lightTap()
                    }
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: 効く種目（大画像カードのグリッド）
    private var exerciseSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(selected.fullJA).font(.system(size: 17, weight: .heavy)).foregroundStyle(.white)
                Text("に効く種目").font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                Spacer()
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 12)
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Array(exercises.prefix(8)), id: \.id) { ex in exerciseCard(ex) }
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
        }
    }

    // 画像のみのカード。下にシャドーを敷いて種目名を画像内にオーバーレイ
    private func exerciseCard(_ ex: ExerciseDefinition) -> some View {
        let pct = ex.stimulationPercentage(for: selected.muscle)
        return ZStack(alignment: .bottomLeading) {
            Color(hex: "#202026")
                .aspectRatio(1, contentMode: .fit)
                .overlay(ExerciseGifView(exerciseId: ex.id, size: .gridCard).scaledToFill())
                .clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.05), .black.opacity(0.82)],
                           startPoint: .center, endPoint: .bottom)
            Text(ex.nameJA)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.bottom, 9)
        }
        .overlay(alignment: .topTrailing) {
            Text("\(pct)%")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Color.mmBgPrimary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color.mmAccentPrimary).clipShape(Capsule())
                .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    // MARK: - パス（丸いティアドロップ形）
    private func p(_ x: CGFloat, _ y: CGFloat, _ r: CGRect) -> CGPoint {
        CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height)
    }
    private func lobeParams(_ head: DeltHead) -> (apex: CGFloat, baseX: CGFloat, baseY: CGFloat, hw: CGFloat) {
        switch head {
        case .anterior:  return (0.50, 0.37, 0.56, 0.13)
        case .lateral:   return (0.52, 0.52, 0.64, 0.155)
        case .posterior: return (0.54, 0.66, 0.55, 0.13)
        }
    }
    private func lobePath(_ head: DeltHead, rect: CGRect) -> Path {
        let prm = lobeParams(head)
        let apex = p(prm.apex, 0.16, rect)
        let baseC = p(prm.baseX, prm.baseY, rect)
        let hw = prm.hw * rect.width
        var path = Path()
        path.move(to: apex)
        path.addQuadCurve(to: CGPoint(x: baseC.x - hw, y: baseC.y),
                          control: CGPoint(x: baseC.x - hw * 1.25, y: (apex.y + baseC.y) * 0.5))
        path.addQuadCurve(to: CGPoint(x: baseC.x + hw, y: baseC.y),
                          control: CGPoint(x: baseC.x, y: baseC.y + hw * 0.95))
        path.addQuadCurve(to: apex,
                          control: CGPoint(x: baseC.x + hw * 1.25, y: (apex.y + baseC.y) * 0.5))
        path.closeSubpath()
        return path
    }
    private func striations(_ head: DeltHead, rect: CGRect) -> Path {
        let prm = lobeParams(head)
        let apex = p(prm.apex, 0.18, rect)
        let baseC = p(prm.baseX, prm.baseY - 0.02, rect)
        let hw = prm.hw * rect.width
        var path = Path()
        for f in [-0.55, -0.18, 0.18, 0.55] {
            let bx = baseC.x + CGFloat(f) * hw
            path.move(to: CGPoint(x: apex.x + CGFloat(f) * hw * 0.25, y: apex.y + 6))
            path.addQuadCurve(to: CGPoint(x: bx, y: baseC.y - 4),
                              control: CGPoint(x: (apex.x + bx) * 0.5 + CGFloat(f) * 6, y: (apex.y + baseC.y) * 0.5))
        }
        return path
    }
    private func armPath(_ r: CGRect) -> Path {
        var path = Path()
        path.move(to: p(0.40, 0.55, r)); path.addLine(to: p(0.60, 0.55, r))
        path.addQuadCurve(to: p(0.62, 0.98, r), control: p(0.63, 0.75, r))
        path.addLine(to: p(0.40, 0.98, r))
        path.addQuadCurve(to: p(0.40, 0.55, r), control: p(0.39, 0.75, r))
        path.closeSubpath(); return path
    }
    private func torsoPath(_ r: CGRect) -> Path {
        var path = Path()
        path.move(to: p(0.10, 0.30, r)); path.addQuadCurve(to: p(0.42, 0.30, r), control: p(0.26, 0.18, r))
        path.addLine(to: p(0.42, 0.98, r)); path.addLine(to: p(0.10, 0.98, r))
        path.closeSubpath(); return path
    }
}

#Preview {
    ShoulderGroupView(initial: .deltoidPosterior)
}
