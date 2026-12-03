import AppKit
import SwiftUI
import WildArt
import WildCore

// MARK: - Stats (top left)

struct StatsBar: View {
    let env: HUDEnv

    var body: some View {
        let w = env.world
        let cash = w.finance.cash
        HStack(spacing: 14) {
            Stat(icon: .cash, tint: cash < 0 ? Theme.clay : Theme.leafDark, help: "Cash") {
                Text(Fmt.money(cash))
                    .hudText(14, weight: .bold)
                    .foregroundStyle(cash < 0 ? Theme.clay : Theme.ink)
                    .monospacedDigit().fixedSize()
            }
            divider
            Stat(icon: .calendar, tint: Theme.inkSoft, help: "Date") {
                Text(w.clock.displayDate).hudText(12.5, weight: .medium).monospacedDigit().fixedSize()
            }
            divider
            Stat(icon: .rating, tint: Theme.sun, help: "Zoo rating: \(Int(w.zooRating)) out of 100") {
                HStack(spacing: 6) {
                    MeterBar(value: w.zooRating / 100, color: Theme.sun, height: 6).frame(width: 46)
                    Text("\(Int(w.zooRating.rounded()))").hudText(12.5, weight: .bold).monospacedDigit().fixedSize()
                }
            }
            divider
            Stat(icon: .guests, tint: Theme.sky, help: "Guests in the zoo (\(Fmt.int(w.totalVisitors)) visitors so far)") {
                Text(Fmt.int(w.activeGuests.count)).hudText(12.5, weight: .bold).monospacedDigit().fixedSize()
            }
            divider
            let happy = w.averageAnimalHappiness
            Stat(icon: .animalHappiness, tint: w.animals.isEmpty ? Theme.inkFaint : Theme.meter(happy),
                 help: "Average animal happiness") {
                Text(w.animals.isEmpty ? "–" : Fmt.percent(happy)).hudText(12.5, weight: .bold).monospacedDigit().fixedSize()
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .paintedPanel(radius: 20)
    }

    private var divider: some View {
        Capsule().fill(Theme.outline.opacity(0.14)).frame(width: 1, height: 18)
    }
}

private struct Stat<Content: View>: View {
    let icon: UIIcon
    let tint: Color
    let help: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 6) {
            HUDIcon(icon: icon, size: 15, tint: tint)
            content
        }
        .help(help)
    }
}

// MARK: - Message ticker

struct MessageTicker: View {
    let env: HUDEnv

    var body: some View {
        if let m = env.world.messages.last {
            HStack(spacing: 8) {
                Circle().fill(Theme.message(m.kind)).frame(width: 7, height: 7)
                    .overlay(Circle().strokeBorder(Theme.outline.opacity(0.4), lineWidth: 0.5))
                Button {
                    if let s = m.subject { env.select(s, focus: true) } else { env.ui.toggle(.messages, session: env.session) }
                } label: {
                    HStack(spacing: 6) {
                        Text(Fmt.shortDate(day: m.day)).hudText(11, weight: .semibold).foregroundStyle(Theme.inkFaint)
                        Text(m.text).hudText(11.5).lineLimit(1).truncationMode(.tail)
                        if m.subject != nil {
                            Image(systemName: "scope").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                .buttonStyle(.hud(.ghost))
                .help(m.subject != nil ? "Show me" : "Open messages")
                Button {
                    env.ui.toggle(.messages, session: env.session)
                } label: {
                    Image(systemName: "list.bullet").font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.hud(.ghost, active: env.ui.panel == .messages))
                .help("All messages (M)")
            }
            .padding(.leading, 12)
            .padding(.trailing, 4)
            .frame(height: 30)
            .frame(maxWidth: 520, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            .paintedPanel(radius: 15, opacity: 0.9)
        }
    }
}

// MARK: - Controls (top right)

struct ControlsBar: View {
    let env: HUDEnv

    var body: some View {
        let session = env.session
        let ui = env.ui
        HStack(spacing: 10) {
            // Speed
            HStack(spacing: 2) {
                speedButton(.paused, symbol: "pause.fill", help: "Pause (Space)")
                speedButton(.normal, label: "1×", help: "Normal speed (1)")
                speedButton(.fast, label: "2×", help: "Fast (2)")
                    .lessonPulse(Lesson.target(env) == .control(.fastSpeed), radius: 10)
                speedButton(.fastest, label: "4×", help: "Fastest (3)")
            }
            .padding(2)
            .background(Capsule().fill(Theme.well.opacity(0.6)))
            .overlay(Capsule().strokeBorder(Theme.outline.opacity(0.14), lineWidth: 0.75))

            divider

            AdmissionControl(env: env)

            divider

            HStack(spacing: 2) {
                panelButton(.finances, icon: .finances, help: "Finances (F)")
                panelButton(.goals, icon: .goals, help: "Goals (G)")
                    .lessonPulse(Lesson.target(env) == .control(.goalsButton), radius: 10)
                panelButton(.staff, icon: .staff, help: "Staff (T)")
                panelButton(.messages, symbol: "envelope.fill", help: "Messages (M)")
                Button {
                    ui.toggle(.menu, session: session)
                } label: {
                    Image(systemName: "line.3.horizontal").font(.system(size: 13, weight: .bold)).frame(width: 20, height: 20)
                }
                .buttonStyle(.hud(.plain, active: ui.panel == .menu))
                .help("Menu (Esc closes)")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .paintedPanel(radius: 20)
    }

    private var divider: some View {
        Capsule().fill(Theme.outline.opacity(0.14)).frame(width: 1, height: 18)
    }

    private func speedButton(_ s: GameSpeed, symbol: String? = nil, label: String? = nil, help: String) -> some View {
        let active = env.session.speed == s
        return Button {
            env.ui.setSpeed(s, env.session)
        } label: {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .bold)) }
                if let label { Text(label).font(.system(size: 11.5, weight: .bold, design: .rounded)) }
            }
            .frame(width: 26, height: 20)
            .foregroundStyle(active ? Theme.creamLit : Theme.ink)
            .background(Capsule().fill(active ? (s == .paused ? Theme.sun : Theme.leaf) : .clear))
            .overlay(Capsule().strokeBorder(active ? Theme.outline.opacity(0.5) : .clear, lineWidth: 0.75))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func panelButton(_ p: HUDState.Panel, icon: UIIcon? = nil, symbol: String? = nil, help: String) -> some View {
        Button {
            env.ui.toggle(p, session: env.session)
        } label: {
            Group {
                if let icon { HUDIcon(icon: icon, size: 16, tint: env.ui.panel == p ? Theme.leafDark : Theme.ink) }
                if let symbol { Image(systemName: symbol).font(.system(size: 12.5, weight: .semibold)) }
            }
            .frame(width: 20, height: 20)
        }
        .buttonStyle(.hud(.plain, active: env.ui.panel == p))
        .help(help)
    }
}

struct AdmissionControl: View {
    let env: HUDEnv

    var body: some View {
        let price = env.world.finance.admissionPrice
        HStack(spacing: 4) {
            Image(systemName: "ticket.fill").font(.system(size: 11.5)).foregroundStyle(Theme.sun)
                .help("Admission price")
            Button { set(price - 1) } label: {
                Image(systemName: "minus").font(.system(size: 9, weight: .heavy)).frame(width: 12, height: 14)
            }
            .buttonStyle(.hud(.plain))
            .disabled(price <= 0)
            .help("Lower admission by $1 (hold ⇧ for $5)")
            Text(Fmt.money(price)).hudText(12.5, weight: .bold).monospacedDigit().frame(minWidth: 30)
            Button { set(price + 1) } label: {
                Image(systemName: "plus").font(.system(size: 9, weight: .heavy)).frame(width: 12, height: 14)
            }
            .buttonStyle(.hud(.plain))
            .help("Raise admission by $1 (hold ⇧ for $5)")
        }
        .help("Admission price. Above $25, fewer guests come.")
    }

    private func set(_ raw: Double) {
        let step: Double = NSEvent.modifierFlags.contains(.shift) ? 5 : 1
        let current = env.world.finance.admissionPrice
        let target = raw > current ? current + step : current - step
        let clamped = max(0, min(100, target.rounded()))
        env.send(.setAdmissionPrice(clamped))
    }
}
