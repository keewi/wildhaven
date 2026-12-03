import Charts
import SwiftUI
import WildArt
import WildCore

/// Title row shared by floating panels.
struct PanelHeader: View {
    let title: String
    var subtitle: String? = nil
    var icon: UIIcon? = nil
    var symbol: String? = nil
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let icon { HUDIcon(icon: icon, size: 17, tint: Theme.leafDark) }
            if let symbol { Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.leafDark) }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).hudText(15, weight: .bold)
                if let subtitle { Text(subtitle).hudText(11).foregroundStyle(Theme.inkSoft) }
            }
            Spacer()
            Button(action: onClose) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)) }
                .buttonStyle(.hud(.ghost))
                .help("Close (Esc)")
        }
    }
}

// MARK: - Finances

struct FinancesPanel: View {
    let env: HUDEnv

    var body: some View {
        let f = env.world.finance
        let net = f.monthIncome - f.monthExpenses
        VStack(alignment: .leading, spacing: 12) {
            PanelHeader(title: "Finances", subtitle: "\(ZooClock.monthNames[env.world.clock.month]), year \(env.world.clock.year) so far",
                        icon: .finances) { env.ui.close(session: env.session) }
            HStack(alignment: .top, spacing: 16) {
                // Ledger
                VStack(alignment: .leading, spacing: 10) {
                    ledgerSection("Income", cats: LedgerCategory.allCases.filter(\.isIncome), total: f.monthIncome,
                                  color: Theme.leafDark, ledger: f.thisMonth)
                    ledgerSection("Expenses", cats: LedgerCategory.allCases.filter { !$0.isIncome }, total: f.monthExpenses,
                                  color: Theme.clay, ledger: f.thisMonth)
                    HStack {
                        Text("Net this month").hudText(13, weight: .bold)
                        Spacer()
                        Text(Fmt.signedMoney(net)).hudText(15, weight: .heavy).monospacedDigit()
                            .foregroundStyle(net >= 0 ? Theme.leafDark : Theme.clay)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill((net >= 0 ? Theme.leafLight : Theme.clay.opacity(0.15)).opacity(0.8)))
                    HStack {
                        Text("Cash").hudText(12).foregroundStyle(Theme.inkSoft)
                        Spacer()
                        Text(Fmt.money(f.cash)).hudText(13, weight: .bold).monospacedDigit()
                            .foregroundStyle(f.cash < 0 ? Theme.clay : Theme.ink)
                    }
                    .padding(.horizontal, 10)
                }
                .frame(width: 270)

                // History
                VStack(alignment: .leading, spacing: 8) {
                    if f.history.isEmpty {
                        Well {
                            VStack(spacing: 6) {
                                Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 22)).foregroundStyle(Theme.inkFaint)
                                Text("History appears after your first full month.").hudText(12).foregroundStyle(Theme.inkSoft)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    } else {
                        SectionLabel("Cash at the end of each month")
                        Well(padding: 8) { CashChart(history: f.history) }
                        SectionLabel("Monthly profit or loss")
                        Well(padding: 8) { NetChart(history: f.history) }
                    }
                }
                .frame(width: 380)
            }
        }
        .padding(16)
        .frame(width: 700)
        .paintedPanel(radius: 18)
    }

    private func ledgerSection(_ title: String, cats: [LedgerCategory], total: Double, color: Color,
                               ledger: [LedgerCategory: Double]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SectionLabel(title)
                Spacer()
                Text(Fmt.money(total)).hudText(12, weight: .bold).foregroundStyle(color).monospacedDigit()
            }
            Well(padding: 8) {
                VStack(spacing: 4) {
                    ForEach(cats, id: \.self) { c in
                        let v = ledger[c] ?? 0
                        HStack {
                            Text(c.displayName).hudText(11.5).foregroundStyle(v > 0 ? Theme.ink : Theme.inkFaint)
                            Spacer()
                            Text(v > 0 ? Fmt.money(v) : "–").hudText(11.5, weight: .semibold).monospacedDigit()
                                .foregroundStyle(v > 0 ? Theme.ink : Theme.inkFaint)
                        }
                    }
                }
            }
        }
    }
}

private struct CashChart: View {
    let history: [MonthSummary]

    var body: some View {
        let recent = Array(history.suffix(24))
        Chart(recent, id: \.monthIndex) { m in
            AreaMark(x: .value("Month", m.monthIndex), y: .value("Cash", m.endingCash))
                .foregroundStyle(LinearGradient(colors: [Theme.leaf.opacity(0.35), Theme.leaf.opacity(0.04)],
                                                startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Month", m.monthIndex), y: .value("Cash", m.endingCash))
                .foregroundStyle(Theme.leafDark)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .interpolationMethod(.monotone)
            PointMark(x: .value("Month", m.monthIndex), y: .value("Cash", m.endingCash))
                .foregroundStyle(m.endingCash < 0 ? Theme.clay : Theme.leafDark)
                .symbolSize(14)
        }
        .chartXAxis { monthAxis(recent) }
        .chartYAxis { moneyAxis }
        .chartXScale(domain: (recent.first?.monthIndex ?? 0)...(max((recent.last?.monthIndex ?? 1), (recent.first?.monthIndex ?? 0) + 1)))
        .frame(height: 120)
    }
}

private struct NetChart: View {
    let history: [MonthSummary]

    var body: some View {
        let recent = Array(history.suffix(24))
        let barWidth = max(4, min(18, 300 / CGFloat(max(1, recent.count + 2))))
        Chart {
            ForEach(recent, id: \.monthIndex) { m in
                let net = WorldQuery.monthNet(m.ledger)
                BarMark(x: .value("Month", m.monthIndex), y: .value("Net", net), width: .fixed(barWidth))
                    .foregroundStyle(net >= 0 ? Theme.leaf : Theme.clay)
                    .cornerRadius(3)
            }
            RuleMark(y: .value("Zero", 0)).foregroundStyle(Theme.outline.opacity(0.3)).lineStyle(StrokeStyle(lineWidth: 0.75))
        }
        .chartXAxis { monthAxis(recent) }
        .chartYAxis { moneyAxis }
        .chartXScale(domain: ((recent.first?.monthIndex ?? 0) - 1)...((recent.last?.monthIndex ?? 0) + 1))
        .frame(height: 100)
    }
}

@AxisContentBuilder
private func monthAxis(_ months: [MonthSummary]) -> some AxisContent {
    let stride = max(1, months.count / 6)
    AxisMarks(values: months.map(\.monthIndex).enumerated().filter { $0.offset % stride == 0 }.map(\.element)) { v in
        AxisValueLabel {
            if let i = v.as(Int.self) {
                Text(Fmt.monthLabel(i)).font(.system(size: 9, design: .rounded)).foregroundStyle(Theme.inkSoft)
            }
        }
    }
}

private var moneyAxis: some AxisContent {
    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3])).foregroundStyle(Theme.outline.opacity(0.18))
        AxisValueLabel {
            if let d = v.as(Double.self) {
                Text(Fmt.compactMoney(d)).font(.system(size: 9, design: .rounded)).foregroundStyle(Theme.inkSoft)
            }
        }
    }
}

// MARK: - Goals

struct GoalsPanel: View {
    let env: HUDEnv

    var body: some View {
        let w = env.world
        let s = w.scenario
        VStack(alignment: .leading, spacing: 10) {
            PanelHeader(title: s.name, subtitle: "Scenario goals", icon: .goals) { env.ui.close(session: env.session) }
            Text(s.blurb).hudText(11.5).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)

            if w.goalsMet {
                statusRow(symbol: "checkmark.seal.fill",
                          text: "All goals met: \((w.progress.medal ?? .bronze).name.lowercased()) medal!", color: Theme.leafDark)
            } else if w.scenarioFailed {
                statusRow(symbol: "xmark.octagon.fill", text: "The scenario has ended without all goals met.", color: Theme.clay)
            }

            if s.goals.isEmpty {
                Text("No goals here. Build the zoo you want.").hudText(12).foregroundStyle(Theme.inkSoft)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(s.goals.enumerated()), id: \.offset) { i, g in
                        GoalRow(p: WorldQuery.progress(g, index: i, world: w))
                    }
                }
                if !s.bonus.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Theme.sun)
                        Text("Bonus goals").hudText(11.5, weight: .bold).foregroundStyle(Theme.inkSoft)
                    }
                    .padding(.top, 2)
                    VStack(spacing: 8) {
                        ForEach(Array(s.bonus.enumerated()), id: \.offset) { i, g in
                            GoalRow(p: WorldQuery.progress(g, index: i, bonus: true, world: w))
                        }
                    }
                }
                MedalLadder(world: w)
            }

            if let deadline = s.deadlineDays, !w.goalsMet {
                let left = deadline - w.clock.day
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "hourglass").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(left < 60 ? Theme.clay : Theme.inkSoft)
                        Text(left > 0 ? "\(Fmt.countdown(days: left)) left" : "Time's up")
                            .hudText(12, weight: .semibold)
                            .foregroundStyle(left < 60 ? Theme.clay : Theme.ink)
                        Spacer()
                        Text("Deadline: \(Fmt.clock(day: deadline).displayDate)").hudText(10.5).foregroundStyle(Theme.inkFaint)
                    }
                    MeterBar(value: max(0, left) / deadline, color: left < 60 ? Theme.clay : Theme.sky, height: 5)
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(width: 330)
        .paintedPanel(radius: 16)
    }

    private func statusRow(symbol: String, text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text).hudText(12, weight: .semibold).foregroundStyle(color)
        }
    }
}

private struct GoalRow: View {
    let p: WorldQuery.GoalProgress

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: p.done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 14))
                .foregroundStyle(p.done ? Theme.leaf : Theme.inkFaint)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(p.goal.description).hudText(12, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Text(p.done ? "Done" : "\(p.currentText) / \(p.targetText)").hudText(11, weight: .semibold).monospacedDigit()
                        .foregroundStyle(p.done ? Theme.leafDark : Theme.inkSoft)
                }
                MeterBar(value: p.fraction, color: p.done ? Theme.leaf : Theme.sun, height: 6)
                if let note {
                    Text(note).hudText(10.5).foregroundStyle(Theme.inkFaint)
                }
            }
        }
    }

    private var note: String? {
        var parts: [String] = []
        if !p.done, let h = p.goal.holdDays, h > 0 {
            parts.append(p.heldDays > 0 ? "Held \(Int(p.heldDays)) of \(Int(h)) days" : "Must hold for \(Int(h)) days in a row")
        }
        if !p.done, let r = p.goal.reward, r > 0 { parts.append("Reward \(Fmt.money(r))") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Bronze / silver / gold, with what each needs and which is won so far.
private struct MedalLadder: View {
    let world: GameWorld

    var body: some View {
        let s = world.scenario
        let won = world.progress.medal
        VStack(alignment: .leading, spacing: 5) {
            row(.bronze, "Complete every goal", won)
            if !s.bonus.isEmpty { row(.silver, "Also complete the bonus goals", won) }
            if let par = s.parDays, !s.bonus.isEmpty {
                row(.gold, "All of that by \(Fmt.clock(day: par).displayDate)", won)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.well.opacity(0.45)))
    }

    private func row(_ m: Medal, _ text: String, _ won: Medal?) -> some View {
        let got = (won ?? .bronze) >= m && won != nil
        return HStack(spacing: 7) {
            MedalBadge(medal: m, size: 15, dimmed: !got)
            Text(m.name).hudText(11.5, weight: .bold).frame(width: 46, alignment: .leading)
            Text(text).hudText(11).foregroundStyle(got ? Theme.leafDark : Theme.inkSoft)
            Spacer(minLength: 0)
            if got { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.leafDark) }
        }
    }
}

/// A round medal: bronze, silver or gold.
public struct MedalBadge: View {
    let medal: Medal
    var size: CGFloat = 18
    var dimmed = false

    public init(medal: Medal, size: CGFloat = 18, dimmed: Bool = false) {
        self.medal = medal; self.size = size; self.dimmed = dimmed
    }

    public var body: some View {
        let (light, dark): (Color, Color) = {
            switch medal {
            case .bronze: return (Color(hex: 0xE7A86C), Color(hex: 0x9A5A2C))
            case .silver: return (Color(hex: 0xF1F1EC), Color(hex: 0x8F9599))
            case .gold: return (Color(hex: 0xFBE08A), Color(hex: 0xC48A1E))
            }
        }()
        ZStack {
            Circle().fill(LinearGradient(colors: [light, dark], startPoint: .topTrailing, endPoint: .bottomLeading))
            Circle().strokeBorder(Theme.outline.opacity(0.7), lineWidth: max(0.8, size * 0.06))
            Image(systemName: "star.fill").font(.system(size: size * 0.48, weight: .bold)).foregroundStyle(dark.opacity(0.85))
        }
        .frame(width: size, height: size)
        .opacity(dimmed ? 0.3 : 1)
        .saturation(dimmed ? 0.2 : 1)
    }
}

// MARK: - Messages

struct MessagesPanel: View {
    let env: HUDEnv

    var body: some View {
        let msgs = Array(env.world.messages.suffix(80).reversed())
        VStack(alignment: .leading, spacing: 8) {
            PanelHeader(title: "Messages", subtitle: "\(env.world.messages.count) so far", symbol: "envelope.fill") {
                env.ui.close(session: env.session)
            }
            if msgs.isEmpty {
                Text("Nothing to report yet.").hudText(12).foregroundStyle(Theme.inkSoft)
            } else {
                HUDScroll(maxHeight: 330) {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(msgs) { m in MessageRow(env: env, message: m) }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 360)
        .paintedPanel(radius: 16)
    }
}

private struct MessageRow: View {
    let env: HUDEnv
    let message: GameMessage
    @State private var hovered = false

    var body: some View {
        let m = message
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(Theme.message(m.kind)).frame(width: 7, height: 7).padding(.top, 5)
            VStack(alignment: .leading, spacing: 1) {
                Text(m.text).hudText(11.5).fixedSize(horizontal: false, vertical: true)
                Text(Fmt.clock(day: m.day).displayDate).hudText(10).foregroundStyle(Theme.inkFaint)
            }
            Spacer(minLength: 0)
            if m.subject != nil {
                Image(systemName: "scope").font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(hovered ? Theme.leafDark : Theme.inkFaint).padding(.top, 2)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovered && m.subject != nil ? Theme.well.opacity(0.7) : .clear))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture {
            if let s = m.subject { env.select(s, focus: true) }
        }
        .help(m.subject != nil ? "Click to show on the map" : "")
    }
}

// MARK: - Scenario banner

struct ScenarioBanner: View {
    let env: HUDEnv

    var body: some View {
        let w = env.world
        if (w.goalsMet || w.scenarioFailed) && !env.ui.bannerDismissed {
            let won = w.goalsMet
            let onTime = w.failedOnTime
            HStack(spacing: 14) {
                if won {
                    MedalBadge(medal: w.progress.medal ?? .bronze, size: 34)
                } else {
                    Image(systemName: onTime ? "hourglass.bottomhalf.filled" : "banknote")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Theme.clay)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(won ? "You did it! \((w.progress.medal ?? .bronze).name) medal" : onTime ? "Out of time" : "Out of money")
                        .hudText(18, weight: .heavy)
                    Text(won ? wonText(w)
                             : onTime ? "The deadline for \(w.scenario.name) has passed."
                             : "The zoo was in debt for three months in a row. \(w.scenario.name) has failed.")
                        .hudText(12).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 360, alignment: .leading)
                }
                VStack(spacing: 4) {
                    if won, let next = ScenarioCatalog.next(after: w.scenario.id) {
                        Button("Next: \(next.name)") { env.actions.startScenario(next) }.buttonStyle(.hud(.primary))
                        Button("Keep playing") { env.ui.bannerDismissed = true }.buttonStyle(.hud(.ghost))
                    } else {
                        Button("Keep playing") { env.ui.bannerDismissed = true }.buttonStyle(.hud(.primary))
                    }
                    Button("Back to title") { env.actions.quitToMenu() }.buttonStyle(.hud(.ghost))
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [won ? Theme.sunLight : Theme.creamLit, Theme.cream],
                                         startPoint: .topTrailing, endPoint: .bottomLeading))
            )
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.outline.opacity(0.8), lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder((won ? Theme.sun : Theme.clay).opacity(0.5), lineWidth: 1.2).padding(4))
            .compositingGroup()
            .shadow(color: Theme.outline.opacity(0.35), radius: 4, x: -3, y: 4)
        }
    }
}

private func wonText(_ w: GameWorld) -> String {
    let s = w.scenario
    let days = Int((w.progress.wonDay ?? w.clock.day).rounded())
    var t = "\(s.name) is complete in \(days) days."
    switch w.progress.medal ?? .bronze {
    case .bronze where !s.bonus.isEmpty: t += " Finish the bonus goals for silver."
    case .silver where s.parDays != nil: t += " Next time, beat \(Int(s.parDays!)) days for gold."
    default: break
    }
    if let next = ScenarioCatalog.next(after: s.id) { t += " \(next.name) is now unlocked." }
    return t
}

// MARK: - Pause menu

struct PauseMenu: View {
    let env: HUDEnv
    @State private var showLoad = false
    @State private var saves: [SaveInfo] = []
    @State private var confirmQuit = false

    var body: some View {
        if env.ui.showControls {
            ControlsList { env.ui.showControls = false }
                .padding(20)
                .frame(width: 340)
                .paintedPanel(radius: 20)
        } else {
            menu
        }
    }

    private var menu: some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                Text("Paused").hudText(22, weight: .heavy)
                Text("\(env.world.scenario.name) · \(env.world.clock.displayDate)").hudText(11.5).foregroundStyle(Theme.inkSoft)
            }
            .padding(.bottom, 4)

            VStack(alignment: .leading, spacing: 3) {
                Text("Zoo name").hudText(10.5, weight: .bold).foregroundStyle(Theme.inkFaint)
                TextField("Name your zoo", text: Binding(get: { env.world.zooName },
                                                         set: { env.world.zooName = $0 }))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5, design: .rounded))
                    .onSubmit { env.actions.save(); refreshSaves() }
            }
            .padding(.bottom, 4)

            menuButton("Resume", symbol: "play.fill", primary: true) { env.ui.close(session: env.session) }
            menuButton("Save game", symbol: "square.and.arrow.down") {
                env.actions.save()
                refreshSaves()
            }
            menuButton(showLoad ? "Hide saves" : "Load game", symbol: "folder") {
                showLoad.toggle()
                if showLoad { refreshSaves() }
            }
            if showLoad {
                SaveList(saves: saves) { url in
                    env.ui.close(session: env.session)
                    env.actions.load(url)
                }
            }
            menuButton("Controls", symbol: "keyboard") { env.ui.showControls = true }
            if let sound = UISound.settings { SoundControls(sound: sound) }
            menuButton("Quit to title", symbol: "house") { confirmQuit = true }
                .confirmationDialog("Quit to the title screen?", isPresented: $confirmQuit) {
                    Button("Save and quit") { env.actions.save(); env.actions.quitToMenu() }
                    Button("Quit without saving", role: .destructive) { env.actions.quitToMenu() }
                }
            Text("Esc to resume").hudText(10.5).foregroundStyle(Theme.inkFaint).padding(.top, 2)
        }
        .padding(20)
        .frame(width: 300)
        .paintedPanel(radius: 20)
    }

    private func refreshSaves() { saves = SaveGame.listSaves() }

    private func menuButton(_ title: String, symbol: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 18)
                Text(title)
                Spacer()
            }
            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
        }
        .buttonStyle(.hud(primary ? .primary : .chip))
    }
}

/// Every mouse and keyboard control, shown from the pause menu (or H / ?).
struct ControlsList: View {
    let onBack: () -> Void

    private let rows: [(String, String)] = [
        ("Click", "Select, place or build"),
        ("Drag", "Paint terrain and paths, build fences"),
        ("Right-drag or two-finger scroll", "Move around the map"),
        ("Mouse wheel, pinch or ⌘-scroll", "Zoom"),
        ("W A S D or arrow keys", "Move around the map"),
        ("R", "Turn the bench in hand"),
        ("Esc or ⌃-click", "Stop building / close panels"),
        ("B", "Bulldoze"),
        ("Space", "Pause / resume"),
        ("1  2  3", "Normal, fast and fastest speed"),
        ("F  G  S  M", "Finances, goals, staff, messages"),
        ("H or ?", "These controls"),
        ("⌘S", "Save the zoo"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(action: onBack) { Label("Back", systemImage: "chevron.left") }
                    .buttonStyle(.hud(.ghost))
                Spacer()
                Text("Controls").hudText(18, weight: .heavy)
                Spacer()
                Color.clear.frame(width: 56, height: 1)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(rows, id: \.0) { key, what in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(key).hudText(11.5, weight: .bold)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.well.opacity(0.7)))
                            .frame(width: 150, alignment: .leading)
                        Text(what).hudText(11.5).foregroundStyle(Theme.inkSoft)
                        Spacer(minLength: 0)
                    }
                }
            }
            Text("Esc to resume").hudText(10.5).foregroundStyle(Theme.inkFaint).frame(maxWidth: .infinity)
        }
    }
}

/// Mute toggle and music / effects volume, shown in the pause menu.
struct SoundControls: View {
    let sound: UISoundSettings
    @State private var muted = false
    @State private var music = 0.0
    @State private var effects = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Sound").hudText(10.5, weight: .bold).foregroundStyle(Theme.inkFaint)
                Spacer()
                Toggle("Mute", isOn: $muted)
                    .toggleStyle(.switch).controlSize(.mini)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .onChange(of: muted) { _, v in sound.setMuted(v) }
            }
            slider("Music", symbol: "music.note", value: $music) { sound.setMusic($0) }
            slider("Effects", symbol: "speaker.wave.2.fill", value: $effects) { sound.setEffects($0) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.well.opacity(0.5)))
        .onAppear { muted = sound.isMuted(); music = sound.music(); effects = sound.effects() }
    }

    private func slider(_ title: String, symbol: String, value: Binding<Double>,
                        set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).frame(width: 16).foregroundStyle(Theme.inkSoft)
            Text(title).hudText(11.5, weight: .semibold).frame(width: 46, alignment: .leading)
            Slider(value: value, in: 0...1).controlSize(.small)
                .onChange(of: value.wrappedValue) { _, v in set(v) }
                .disabled(muted)
        }
    }
}

/// The saved zoos, newest first: title and when each was last saved (shared by the pause menu and the title screen).
struct SaveList: View {
    let saves: [SaveInfo]
    var maxHeight: CGFloat = 180
    let onLoad: (URL) -> Void
    var onDelete: ((SaveInfo) -> Void)? = nil
    @State private var pendingDelete: SaveInfo?

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        f.doesRelativeDateFormatting = true
        return f
    }()

    var body: some View {
        Well(padding: 4) {
            if saves.isEmpty {
                Text("No saved zoos yet.").hudText(11.5).foregroundStyle(Theme.inkFaint)
                    .frame(maxWidth: .infinity).padding(8)
            } else {
                HUDScroll(maxHeight: maxHeight) {
                    VStack(spacing: 1) {
                        ForEach(saves) { info in
                            HStack(spacing: 4) {
                                Button { if let u = info.url { onLoad(u) } } label: {
                                    HStack {
                                        Image(systemName: "leaf.fill").font(.system(size: 10)).foregroundStyle(Theme.leaf)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(info.title).hudText(12, weight: .semibold).lineLimit(1)
                                            Text(subtitle(info)).hudText(10).foregroundStyle(Theme.inkFaint).lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.hud(.ghost))
                                if onDelete != nil {
                                    Button { pendingDelete = info } label: {
                                        Image(systemName: "trash").font(.system(size: 10.5))
                                    }
                                    .buttonStyle(.hud(.ghost))
                                    .help("Delete this save")
                                }
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog("Delete \u{201C}\(pendingDelete?.title ?? "")\u{201D}?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Delete", role: .destructive) {
                if let p = pendingDelete { onDelete?(p) }
                pendingDelete = nil
            }
        } message: {
            Text("This can't be undone.")
        }
    }

    private func subtitle(_ info: SaveInfo) -> String {
        var parts = ["Saved \(Self.dateFormatter.string(from: info.savedAt))"]
        if !info.scenarioName.isEmpty { parts.append(info.scenarioName) }
        if !info.gameDate.isEmpty { parts.append(info.gameDate) }
        return parts.joined(separator: " · ")
    }
}
