import SwiftUI
import WildCore

/// What the HUD last saw of goal progress; a change triggers a celebration card.
struct GoalTally: Equatable {
    var scenarioId: String
    var done: Set<Int>
    var silver: Set<Int>
    var gold: Set<Int>
    var medal: Int

    init(_ w: GameWorld) {
        scenarioId = w.scenario.id
        done = Set(w.progress.done.keys)
        silver = Set(w.progress.bonusDone.keys)
        gold = Set(w.progress.goldDone.keys)
        medal = w.progress.medal?.rawValue ?? 0
    }
}

/// A short-lived "Goal complete!" card.
struct Celebration: Equatable, Identifiable {
    let id = UUID()
    var title: String
    var detail: String
    var medal: Medal?
    var tier: GoalTier

    /// The celebration for a tally change, if any. A medal upgrade after the win re-opens the banner instead.
    static func make(from old: GoalTally, to new: GoalTally, world w: GameWorld) -> Celebration? {
        guard old.scenarioId == new.scenarioId else { return nil }
        let s = w.scenario
        for (tier, was, now) in [(GoalTier.gold, old.gold, new.gold), (.silver, old.silver, new.silver)] {
            guard let i = now.subtracting(was).sorted().first, i < s.goals(tier).count else { continue }
            let medal = new.medal > old.medal ? Medal(rawValue: new.medal) : nil
            var detail = s.goals(tier)[i].description
            let left = s.goals(tier).count - now.count
            if let m = medal { detail += ". Your medal is now \(m.name.lowercased())!" }
            else if left > 0 { detail += left == 1 ? ". One more for \(tier.name.lowercased())." : ". \(left) more for \(tier.name.lowercased())." }
            else if !w.goalsMet { detail += ". It counts once the bronze goals are done." }
            else if tier == .gold { detail += ". Finish the silver goals to claim gold." }
            return Celebration(title: "\(tier.name) goal complete!", detail: detail, medal: medal ?? tier.medal, tier: tier)
        }
        // Finishing the last main goal shows the win banner, so only celebrate the ones before it.
        if !w.goalsMet, let i = new.done.subtracting(old.done).sorted().first, i < s.goals.count {
            let g = s.goals[i]
            var detail = g.description
            if let r = g.reward, r > 0 { detail += ". A donor sent $\(Int(r).formatted())." }
            let left = s.goals.count - new.done.count
            detail += left == 1 ? " One goal to go!" : " \(left) goals to go."
            return Celebration(title: "Goal complete!", detail: detail, medal: nil, tier: .bronze)
        }
        return nil
    }
}

struct CelebrationCard: View {
    let c: Celebration

    var body: some View {
        HStack(spacing: 12) {
            if let m = c.medal {
                MedalBadge(medal: m, size: 30)
            } else {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.leaf)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(c.title).hudText(16, weight: .heavy)
                Text(c.detail).hudText(12).foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 340, alignment: .leading)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Theme.sunLight, Theme.cream], startPoint: .topTrailing, endPoint: .bottomLeading))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.outline.opacity(0.8), lineWidth: 1))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(Theme.sun.opacity(0.55), lineWidth: 1.2).padding(4))
        .compositingGroup()
        .shadow(color: Theme.outline.opacity(0.35), radius: 4, x: -3, y: 4)
        .allowsHitTesting(false)
    }
}
