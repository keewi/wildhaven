import SwiftUI
import WildCore

/// "Getting started" checklist for new players. Each step ticks itself off from what's in the zoo,
/// so it never gets out of step with play. Hidden for good with the Hide button.
struct TutorialCard: View {
    let env: HUDEnv
    @AppStorage("tutorial.hidden") private var hidden = false

    struct Step: Identifiable {
        let id: Int
        let text: String
        let where_: String
        let done: Bool
    }

    static func steps(_ w: GameWorld, spedUp: Bool) -> [Step] {
        let hasFeedAndWater = w.enclosures.values.contains { e in
            !w.feederIds(in: e).isEmpty && e.tiles.contains { w.object(at: $0)?.def?.category == .waterTrough }
        }
        let cats = Set(w.objects.values.compactMap { $0.def?.category })
        return [
            Step(id: 1, text: "Put a feeder and a water trough in your enclosure", where_: "Care",
                 done: hasFeedAndWater),
            Step(id: 2, text: "Adopt a few animals into it", where_: "Animals", done: !w.animals.isEmpty),
            Step(id: 3, text: "Hire a zookeeper to feed them and clean up", where_: "Staff",
                 done: w.staff.values.contains { $0.role == .keeper }),
            Step(id: 4, text: "Build a snack or drink stand beside a path", where_: "Buildings",
                 done: cats.contains(.foodStand) || cats.contains(.drinkStand)),
            Step(id: 5, text: "Add a bench and a trash can on a path", where_: "Paths",
                 done: cats.contains(.bench) && cats.contains(.trashCan)),
            Step(id: 6, text: "Speed up time", where_: "2 or 3", done: spedUp),
        ]
    }

    var body: some View {
        if !hidden {
            let steps = Self.steps(env.world, spedUp: env.ui.tutorialSpedUp)
            let doneCount = steps.filter(\.done).count
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(Theme.sun)
                    Text(doneCount == steps.count ? "You're all set!" : "Getting started")
                        .hudText(12.5, weight: .bold)
                    Text("\(doneCount)/\(steps.count)").hudText(10.5).foregroundStyle(Theme.inkFaint).monospacedDigit()
                    Spacer()
                    Button("Hide") { hidden = true }
                        .buttonStyle(.hud(.ghost))
                        .help("Hide these tips (they won't come back)")
                }
                ForEach(steps) { s in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: s.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 11))
                            .foregroundStyle(s.done ? Theme.leaf : Theme.inkFaint)
                        Text(s.text).hudText(11.5)
                            .foregroundStyle(s.done ? Theme.inkFaint : Theme.ink)
                            .strikethrough(s.done, color: Theme.inkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        if !s.done {
                            Text(s.where_).hudText(10, weight: .semibold).foregroundStyle(Theme.inkSoft)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Capsule().fill(Theme.outline.opacity(0.08)))
                        }
                    }
                }
            }
            .padding(12)
            .frame(width: 330)
            .paintedPanel(radius: 16)
            .onChange(of: env.session.speed) { _, s in
                if s == .fast || s == .fastest { env.ui.tutorialSpedUp = true }
            }
        }
    }
}
