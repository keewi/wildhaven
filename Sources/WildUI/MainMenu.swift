import SwiftUI
import WildArt
import WildCore

/// Title screen: pick a scenario or load a save.
public struct MainMenuView: View {
    let onNewGame: (ScenarioDef, String) -> Void
    let onLoad: (URL) -> Void
    @State private var saves: [SaveInfo]
    @State private var zooName = ""
    @State private var unlockAll = CampaignStore.shared.data.unlockAll
    @FocusState private var naming: Bool

    public init(onNewGame: @escaping (ScenarioDef, String) -> Void, onLoad: @escaping (URL) -> Void) {
        self.onNewGame = onNewGame
        self.onLoad = onLoad
        let list = SaveGame.listSaves()
        _saves = State(initialValue: list)
        // Scenarios you already have a zoo in stay open, whatever the campaign order says.
        for info in list {
            if let s = ScenarioCatalog.all.first(where: { $0.name == info.scenarioName }) { CampaignStore.shared.markStarted(s.id) }
        }
    }

    public var body: some View {
        ZStack {
            PaintedBackdrop()

            HStack(alignment: .center, spacing: 48) {
                // Left: title + vignette
                VStack(alignment: .leading, spacing: 6) {
                    Text("Wildhaven")
                        .font(.system(size: 64, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .shadow(color: Theme.outline.opacity(0.18), radius: 1.5, x: -2, y: 2)
                    Text("Build a place where wild things thrive.")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.inkSoft)
                    Vignette()
                        .frame(width: 440, height: 300)
                        .padding(.top, 10)
                }
                .frame(width: 460)

                // Right: scenarios + saves
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Text("Start a new zoo").hudText(15, weight: .bold).foregroundStyle(Theme.inkSoft)
                        CampaignTally()
                        Spacer()
                        TextField("Name your zoo (optional)", text: $zooName)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5, design: .rounded))
                            .frame(width: 250)
                            .focused($naming)
                    }
                    // Five or more cards don't fit the 748pt window beside the saves list, so the cards scroll.
                    HUDScroll(maxHeight: saves.isEmpty ? 540 : 372) {
                        VStack(alignment: .leading, spacing: 12) {
                            let store = CampaignStore.shared
                            ForEach(Array(ScenarioCatalog.all.enumerated()), id: \.element.id) { i, s in
                                let open = unlockAll || store.isUnlocked(s)
                                ScenarioCard(scenario: s, index: i + 1, shortcutEnabled: !naming && open,
                                             medal: store.medal(s.id), locked: !open,
                                             isNext: store.nextUp?.id == s.id) { onNewGame(s, zooName) }
                            }
                            Toggle(isOn: Binding(get: { unlockAll }, set: { unlockAll = $0; CampaignStore.shared.setUnlockAll($0) })) {
                                Text("Unlock every scenario (skip the campaign order)").hudText(11.5).foregroundStyle(Theme.inkSoft)
                            }
                            .toggleStyle(.checkbox)
                            .padding(.leading, 4)
                        }
                        .padding(.leading, 6).padding(.trailing, 2).padding(.vertical, 6)
                    }
                    .padding(.leading, -6).padding(.trailing, -2)
                    if saves.isEmpty {
                        Text("Press 1–\(min(9, ScenarioCatalog.all.count)) to jump straight in. Saved zoos will appear here.")
                            .hudText(11.5).foregroundStyle(Theme.inkFaint).padding(.top, 4)
                    } else {
                        HStack {
                            Text("Continue").hudText(15, weight: .bold).foregroundStyle(Theme.inkSoft)
                            Spacer()
                            Button {
                                if let url = saves.first?.url { onLoad(url) }
                            } label: {
                                Label("Resume latest", systemImage: "play.fill")
                            }
                            .buttonStyle(.hud(.primary))
                            .keyboardShortcut(naming ? nil : .defaultAction)
                        }
                        .padding(.top, 6)
                        SaveList(saves: saves, maxHeight: 132, onLoad: onLoad, onDelete: { info in
                            SaveGame.delete(info)
                            saves = SaveGame.listSaves()
                        })
                            .frame(width: 560)
                    }
                }
                .frame(width: 560)
            }
            .padding(40)
        }
        .fontDesign(.rounded)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { saves = SaveGame.listSaves() }
    }
}

/// "3 / 7 medals" next to the scenario list heading.
private struct CampaignTally: View {
    var body: some View {
        let total = ScenarioCatalog.campaign.count
        let store = CampaignStore.shared
        let n = ScenarioCatalog.campaign.filter { store.medal($0.id) != nil }.count
        HStack(spacing: 4) {
            MedalBadge(medal: .gold, size: 13, dimmed: n == 0)
            Text("\(n) / \(total) medals").hudText(11, weight: .semibold).foregroundStyle(Theme.inkSoft)
        }
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(Theme.well.opacity(0.6)))
        .help("Campaign medals won")
    }
}

// MARK: - Background

private struct PaintedBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xF2D6B8), Color(hex: 0xF4EBDD)], startPoint: .top, endPoint: .bottom)
            // Soft painterly blobs, lit from the top right.
            Canvas { ctx, size in
                func blob(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color, _ blur: CGFloat) {
                    var layer = ctx
                    layer.addFilter(.blur(radius: blur))
                    layer.fill(Path(ellipseIn: CGRect(x: size.width * x - w / 2, y: size.height * y - h / 2, width: w, height: h)),
                               with: .color(c))
                }
                blob(0.85, 0.08, 520, 260, Color(hex: 0xFFF4E0, opacity: 0.8), 60)
                blob(0.18, 0.92, 760, 260, Color(hex: 0xA9C48A, opacity: 0.35), 70)
                blob(0.78, 1.02, 900, 240, Color(hex: 0xC9B46E, opacity: 0.28), 70)
                blob(0.05, 0.25, 300, 300, Color(hex: 0xE3D59A, opacity: 0.25), 80)
            }
            // Faint paper grain.
            Canvas { ctx, size in
                var rng = SplitMix(seed: 7)
                for _ in 0..<1400 {
                    let x = CGFloat(rng.next() % 10_000) / 10_000 * size.width
                    let y = CGFloat(rng.next() % 10_000) / 10_000 * size.height
                    let r = CGFloat(rng.next() % 100) / 100 * 1.4 + 0.4
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                             with: .color(Color(hex: 0x7E6044, opacity: 0.08)))
                }
            }
        }
        .ignoresSafeArea()
    }
}

private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Vignette

/// A little iso diorama built from game sprites: savanna, a waterhole, an acacia, an elephant and a guest on a path.
private struct Vignette: View {
    private let scale: CGFloat = 1.45
    private let n = 5

    private func terrain(_ x: Int, _ y: Int) -> Terrain {
        if x == n - 1 { return .path }
        if (x == 0 && y == 3) || (x == 1 && y == 3) || (x == 0 && y == 4) { return .water }
        if (x + y) % 4 == 1 && x < n - 1 { return .dirt }
        return .savanna
    }

    var body: some View {
        GeometryReader { geo in
            let origin = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2 - CGFloat(n) * 16 * scale + 10)
            ZStack(alignment: .topLeading) {
                // Ground shadow under the diorama.
                Ellipse()
                    .fill(Theme.outline.opacity(0.18))
                    .frame(width: 64 * CGFloat(n) * scale * 0.95, height: 32 * CGFloat(n) * scale * 0.55)
                    .blur(radius: 14)
                    .position(x: origin.x - 8, y: origin.y + CGFloat(n) * 16 * scale + 26)

                ForEach(0..<(n * n), id: \.self) { i in
                    let x = i % n, y = i / n
                    sprite(.terrain(terrain(x, y), variant: (x * 3 + y) % 4), at: Vec2(Double(x) + 0.5, Double(y) + 0.5), origin: origin)
                }
                // Fence along the back-left edge, so it reads as an exhibit.
                ForEach(0..<(n - 1), id: \.self) { y in
                    sprite(.fence(.wood, side: .west, damaged: false), at: EdgeKey(n - 1, y, .west).midpoint, origin: origin)
                }
                let things: [(SpriteKey, Vec2)] = [
                    (.object("acacia"), Vec2(1.5, 0.7)),
                    (.object("boulder"), Vec2(2.6, 3.6)),
                    (.animal(species: "elephant", pose: .stand, frame: 0, baby: false), Vec2(2.2, 2.0)),
                    (.object("tallGrass"), Vec2(0.6, 1.8)),
                    (.person(.guest(look: 2), pose: .stand, frame: 0), Vec2(4.5, 2.6)),
                    (.person(.guest(look: 5), pose: .stand, frame: 0), Vec2(4.4, 3.5)),
                ]
                ForEach(Array(things.sorted { Iso.depth($0.1) < Iso.depth($1.1) }.enumerated()), id: \.offset) { _, t in
                    sprite(t.0, at: t.1, origin: origin)
                }
            }
        }
    }

    /// Place a sprite so its anchor sits on a tile-space point.
    private func sprite(_ key: SpriteKey, at v: Vec2, origin: CGPoint) -> some View {
        let s = SpriteFactory.shared.sprite(key)
        let p = Iso.toScreen(v)
        let ground = CGPoint(x: origin.x + p.x * scale, y: origin.y - p.y * scale)
        let w = s.size.width * scale, h = s.size.height * scale
        let center = CGPoint(x: ground.x + (0.5 - s.anchor.x) * w, y: ground.y + (s.anchor.y - 0.5) * h)
        return Image(nsImage: SpriteFactory.shared.nsImage(key))
            .resizable()
            .interpolation(.high)
            .frame(width: w, height: h)
            .position(center)
    }
}

// MARK: - Scenario card

private struct ScenarioCard: View {
    let scenario: ScenarioDef
    let index: Int
    /// Off while the zoo-name field is being typed in, so "1" types a 1 instead of starting a game.
    var shortcutEnabled = true
    var medal: Medal? = nil
    var locked = false
    var isNext = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        let s = scenario
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        if let step = s.campaignStep {
                            Text("\(step)").font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(Theme.creamLit)
                                .frame(width: 19, height: 19)
                                .background(Circle().fill(locked ? Theme.inkFaint : Theme.leafDark))
                        }
                        Text(s.name).hudText(17, weight: .heavy)
                        if let medal {
                            HStack(spacing: 4) {
                                MedalBadge(medal: medal, size: 18)
                                Text("\(medal.name) medal").font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.inkSoft)
                            }
                            .help("You won a \(medal.name.lowercased()) medal here")
                        }
                        if isNext && medal == nil && !locked {
                            Text("Up next").font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.leafDark)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(Theme.leafLight))
                        }
                    }
                    if locked, let prev = ScenarioCatalog.campaign.first(where: { $0.campaignStep == (s.campaignStep ?? 0) - 1 }) {
                        Label("Win a medal in \(prev.name) to unlock", systemImage: "lock.fill")
                            .hudText(11.5, weight: .semibold).foregroundStyle(Theme.clay)
                    }
                    Text(s.blurb).hudText(12).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        chip("banknote", Fmt.money(s.startingCash))
                        chip("map", "\(s.mapWidth)×\(s.mapHeight)")
                        chip("hourglass", s.deadlineDays.map { "\(Int($0 / 360)) yr\(Int($0 / 360) == 1 ? "" : "s")" } ?? "No deadline")
                        if !s.allowedSpecies.isEmpty {
                            chip("pawprint.fill", "\(s.allowedSpecies.count) species")
                        }
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    if s.goals.isEmpty {
                        Text("No goals").hudText(11.5, weight: .semibold).foregroundStyle(Theme.inkFaint)
                        Text("Build freely").hudText(11).foregroundStyle(Theme.inkFaint)
                    } else {
                        Text("Goals").hudText(10.5, weight: .bold).foregroundStyle(Theme.inkFaint)
                        // A medal means every goal was met; silver and gold also mean the bonus goals were.
                        let won = medal != nil
                        ForEach(Array(s.goals.enumerated()), id: \.offset) { _, g in
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                if won {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 9)).foregroundStyle(Theme.leaf)
                                } else {
                                    Image(systemName: "flag.fill").font(.system(size: 8)).foregroundStyle(Theme.sun)
                                }
                                Text(g.description).hudText(11).foregroundStyle(won ? Theme.inkSoft : Theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if !s.bonus.isEmpty {
                            let bonusDone = (medal ?? .bronze) >= .silver
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                if bonusDone {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 9)).foregroundStyle(Theme.leaf)
                                } else {
                                    Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(won ? Theme.sun : Theme.inkFaint)
                                }
                                Text(bonusDone ? "\(s.bonus.count == 1 ? "Bonus goal" : "All \(s.bonus.count) bonus goals") done"
                                         : won ? "Finish the \(s.bonus.count == 1 ? "bonus goal" : "\(s.bonus.count) bonus goals") for silver"
                                         : "+\(s.bonus.count) bonus goal\(s.bonus.count == 1 ? "" : "s") for silver and gold")
                                    .hudText(10.5).foregroundStyle(bonusDone ? Theme.inkSoft : Theme.inkFaint)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let par = s.parDays, medal == .silver || medal == .gold {
                                HStack(alignment: .firstTextBaseline, spacing: 5) {
                                    if medal == .gold {
                                        Image(systemName: "checkmark.circle.fill").font(.system(size: 9)).foregroundStyle(Theme.leaf)
                                    } else {
                                        Image(systemName: "hourglass").font(.system(size: 8)).foregroundStyle(Theme.sun)
                                    }
                                    Text(medal == .gold ? "Finished within \(Int(par)) days"
                                                        : "Do it all within \(Int(par)) days for gold")
                                        .hudText(10.5).foregroundStyle(medal == .gold ? Theme.inkSoft : Theme.inkFaint)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .frame(width: 180, alignment: .leading)

                Image(systemName: "arrow.right.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(hovered ? Theme.leaf : Theme.inkFaint.opacity(0.6))
                    .padding(.top, 14)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.creamLit, hovered ? Theme.creamLit : Theme.cream],
                                         startPoint: .topTrailing, endPoint: .bottomLeading).opacity(0.96))
            )
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(hovered ? Theme.leafDark : Theme.outline.opacity(0.8), lineWidth: hovered ? 1.4 : 0.9))
            .compositingGroup()
            .shadow(color: Theme.outline.opacity(hovered ? 0.36 : 0.26), radius: hovered ? 5 : 3, x: hovered ? -4 : -3, y: hovered ? 5 : 3)
            .offset(x: hovered ? 1 : 0, y: hovered ? -2 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .opacity(locked ? 0.62 : 1)
        .onHover { hovered = $0 && !locked }
        .animation(.easeOut(duration: 0.14), value: hovered)
        .keyboardShortcut(shortcutEnabled ? KeyboardShortcut(KeyEquivalent(Character("\(index)")), modifiers: []) : nil)
        .help("Start \(s.name) (\(index))")
    }

    private func chip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold))
            Text(text).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1)
        }
        .fixedSize()
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(Theme.well.opacity(0.7)))
    }
}
