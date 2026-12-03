import SwiftUI
import WildCore

/// A small always-on card with each scenario goal's progress and the time left. Click the header to fold it
/// down to one line; the expand button opens the full goals panel.
struct GoalsTracker: View {
    let env: HUDEnv
    @AppStorage("goalsTracker.collapsed") private var collapsed = false

    var body: some View {
        let w = env.world
        let s = w.scenario
        if !s.goals.isEmpty {
            let main = s.goals.enumerated().map { WorldQuery.progress($0.element, index: $0.offset, world: w) }
            let bonus = s.bonus.enumerated().map { WorldQuery.progress($0.element, index: $0.offset, bonus: true, world: w) }
            let done = main.filter(\.done).count
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Button { collapsed.toggle() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                                .font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.inkSoft).frame(width: 10)
                            if let m = w.progress.medal {
                                MedalBadge(medal: m, size: 14)
                            } else {
                                Image(systemName: "flag.fill").font(.system(size: 11)).foregroundStyle(Theme.clay)
                            }
                            Text("Goals").hudText(12.5, weight: .bold)
                            Text("\(done)/\(main.count)").hudText(10.5).foregroundStyle(Theme.inkFaint).monospacedDigit()
                            if !bonus.isEmpty {
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill").font(.system(size: 8))
                                    Text("\(bonus.filter(\.done).count)/\(bonus.count)").monospacedDigit()
                                }
                                .hudText(10.5).foregroundStyle(Theme.sun)
                            }
                            Spacer(minLength: 4)
                            timeLeft(w)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(collapsed ? "Show goals" : "Fold goals away")
                    Button { env.ui.open(.goals, session: env.session) } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 9.5, weight: .bold))
                    }
                    .buttonStyle(.hud(.ghost))
                    .help("Open the goals panel (G)")
                }
                if !collapsed {
                    ForEach(Array(main.enumerated()), id: \.offset) { _, p in row(p, star: false) }
                    ForEach(Array(bonus.enumerated()), id: \.offset) { _, p in row(p, star: true) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .frame(width: 330)
            .paintedPanel(radius: 14)
        }
    }

    private func row(_ p: WorldQuery.GoalProgress, star: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: p.done ? "checkmark.circle.fill" : star ? "star" : "circle")
                    .font(.system(size: 10.5))
                    .foregroundStyle(p.done ? Theme.leaf : star ? Theme.sun : Theme.inkFaint)
                Text(Self.short(p.goal)).hudText(11.5, weight: .semibold)
                    .foregroundStyle(p.done ? Theme.inkFaint : Theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(status(p)).hudText(10.5, weight: .semibold).monospacedDigit()
                    .foregroundStyle(p.done ? Theme.leafDark : Theme.inkSoft)
                    .lineLimit(1)
            }
            if !p.done {
                MeterBar(value: p.fraction, color: star ? Theme.sky : Theme.sun, height: 4).padding(.leading, 17)
            }
        }
    }

    private func status(_ p: WorldQuery.GoalProgress) -> String {
        if p.done { return "Done" }
        if let h = p.goal.holdDays, h > 0, p.current >= p.goal.target {
            return "Holding \(Int(p.heldDays))/\(Int(h)) days"
        }
        return "\(p.currentText) / \(p.targetText)"
    }

    @ViewBuilder private func timeLeft(_ w: GameWorld) -> some View {
        if let deadline = w.scenario.deadlineDays, !w.goalsMet, !w.scenarioFailed {
            let left = deadline - w.clock.day
            HStack(spacing: 3) {
                Image(systemName: "hourglass").font(.system(size: 9.5, weight: .semibold))
                Text(left > 0 ? Fmt.countdown(days: left) : "Time's up").hudText(10.5, weight: .semibold)
            }
            .foregroundStyle(left < 60 ? Theme.clay : Theme.inkSoft)
        } else if w.goalsMet {
            Text("Complete").hudText(10.5, weight: .semibold).foregroundStyle(Theme.leafDark)
        }
    }

    /// A few words per goal, for the compact list (the full panel has the long form).
    static func short(_ g: ScenarioGoal) -> String {
        let t = Int(g.target)
        let base: String
        switch g.kind {
        case .zooRating: base = "Zoo rating \(t)"
        case .guestsInZoo: base = "\(t) guests at once"
        case .cash: base = "\(Fmt.money(g.target)) in the bank"
        case .speciesCount: base = "\(t) species"
        case .animalHappiness: base = "Happiness \(t)%"
        case .totalVisitors: base = "\(Fmt.int(g.target)) visitors"
        case .monthlyProfit: base = "\(Fmt.money(g.target)) profit in a month"
        case .standSales: base = "\(Fmt.money(g.target)) stand sales in a month"
        case .babiesBorn: base = t == 1 ? "A baby animal" : "\(t) baby animals"
        case .animalCount: base = "\(t) animals"
        }
        if let h = g.holdDays, h > 0 { return base + " for \(Int(h)) days" }
        return base
    }
}
