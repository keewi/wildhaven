import AppKit
import SwiftUI
import WildArt
import WildCore

// MARK: - Categories

enum BuildCategory: String, CaseIterable, Identifiable {
    case select, terrain, paths, fences, scenery, animalCare, guestBuildings, animals, staff, bulldoze

    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: return "Select"
        case .terrain: return "Terrain"
        case .paths: return "Paths"
        case .fences: return "Fences"
        case .scenery: return "Scenery"
        case .animalCare: return "Animal care"
        case .guestBuildings: return "Guest buildings"
        case .animals: return "Animals"
        case .staff: return "Staff"
        case .bulldoze: return "Bulldoze"
        }
    }

    var shortTitle: String {
        switch self {
        case .animalCare: return "Care"
        case .guestBuildings: return "Buildings"
        default: return title
        }
    }

    var icon: UIIcon? {
        switch self {
        case .select: return .select
        case .terrain: return .terrain
        case .paths: return .path
        case .fences: return .fence
        case .scenery: return .scenery
        case .guestBuildings: return .buildings
        case .animals: return .animals
        case .staff: return .staff
        case .bulldoze: return .bulldoze
        case .animalCare: return nil
        }
    }

    var symbol: String {
        switch self {
        case .animalCare: return "tent.fill"
        default: return icon.map(SpriteArt.symbol) ?? "questionmark"
        }
    }

    /// Select and bulldoze are direct tools; the rest open a palette.
    var directTool: Tool? {
        switch self {
        case .select: return .select
        case .bulldoze: return .bulldoze
        default: return nil
        }
    }

    var help: String {
        switch self {
        case .select: return "Select things on the map (Esc)"
        case .bulldoze: return "Bulldoze objects and paths (B)"
        case .terrain: return "Paint ground: drag a rectangle"
        case .paths: return "Paths, benches and trash cans"
        case .fences: return "Fences: drag along tile edges"
        case .scenery: return "Trees, rocks and plants"
        case .animalCare: return "Food, water, shelters and toys"
        case .guestBuildings: return "Food, drinks, gifts and restrooms"
        case .animals: return "Adopt animals into an enclosure"
        case .staff: return "Hire keepers and maintenance workers"
        }
    }

    static func of(_ tool: Tool) -> BuildCategory {
        switch tool {
        case .select: return .select
        case .terrain: return .terrain
        case .path: return .paths
        case .fence, .removeFence, .gate: return .fences
        case .animal: return .animals
        case .staff: return .staff
        case .bulldoze: return .bulldoze
        case .object(let id):
            guard let c = ObjectCatalog.def(id)?.category else { return .scenery }
            switch c {
            case .scenery: return .scenery
            case .shelter, .enrichment, .feeder, .waterTrough: return .animalCare
            case .bench, .trashCan: return .paths
            default: return .guestBuildings
            }
        }
    }
}

// MARK: - Palette items

struct PaletteItem: Identifiable {
    var id: String
    var name: String
    var sprite: SpriteKey
    var tool: Tool
    var cost: Double
    var priceText: String
    var detail: String? = nil
    var blurb: String? = nil

    static func items(for category: BuildCategory, world: GameWorld) -> [PaletteItem] {
        switch category {
        case .select, .bulldoze:
            return []
        case .terrain:
            return Terrain.paintable.map {
                PaletteItem(id: "t-\($0.rawValue)", name: $0.displayName, sprite: .terrain($0, variant: 0),
                            tool: .terrain($0), cost: $0.cost, priceText: "\(Fmt.money($0.cost)) / tile")
            }
        case .paths:
            var out = [PaletteItem(id: "path", name: "Path", sprite: .terrain(.path, variant: 0), tool: .path,
                                   cost: Terrain.path.cost, priceText: "\(Fmt.money(Terrain.path.cost)) / tile")]
            out += objects(world) { $0.isPathFurniture }
            return out
        case .fences:
            var out = FenceType.allCases.map { f in
                PaletteItem(id: "f-\(f.rawValue)", name: f.displayName, sprite: .fence(f, side: .north, damaged: false),
                            tool: .fence(f), cost: f.cost, priceText: "\(Fmt.money(f.cost)) / edge",
                            detail: "Strength \(f.strength)\(f.guestsCanSeeThrough ? "" : " · blocks view")")
            }
            out.append(PaletteItem(id: "f-remove", name: "Remove fence", sprite: .fence(.wood, side: .north, damaged: true),
                                   tool: .removeFence, cost: 0, priceText: "25% refund"))
            out.append(PaletteItem(id: "f-gate", name: "Keeper gate", sprite: .gate(.wood, side: .north),
                                   tool: .gate, cost: 0, priceText: "Free",
                                   detail: "Click an enclosure fence to move its gate there"))
            return out
        case .scenery:
            return objects(world) { $0 == .scenery }
        case .animalCare:
            return objects(world) { [.feeder, .waterTrough, .shelter, .enrichment].contains($0) }
        case .guestBuildings:
            return objects(world) { $0.isGuestBuilding }
        case .animals:
            return WorldQuery.allowedSpecies(world).map { s in
                PaletteItem(id: "a-\(s.id)", name: s.name, sprite: .animal(species: s.id, pose: .stand, frame: 0, baby: false),
                            tool: .animal(s.id), cost: s.cost, priceText: Fmt.money(s.cost),
                            detail: "Groups of \(s.groupMin)–\(s.groupMax) · \(s.tilesPerAnimal) tiles each"
                                + (s.minFenceStrength >= 3 ? " · stone wall" : s.minFenceStrength == 2 ? " · strong fence" : ""),
                            blurb: s.blurb)
            }
        case .staff:
            return StaffRole.allCases.map { r in
                PaletteItem(id: "s-\(r.rawValue)", name: r.displayName, sprite: .person(.staff(r), pose: .stand, frame: 0),
                            tool: .staff(r), cost: 0, priceText: "\(Fmt.money(r.salaryPerMonth)) / month", blurb: r.blurb)
            }
        }
    }

    private static func objects(_ world: GameWorld, _ filter: (ObjectCategory) -> Bool) -> [PaletteItem] {
        ObjectCatalog.buildable.filter { filter($0.category) }.map { d in
            var detail: String? = nil
            if d.salePrice > 0 {
                var what = "Sells at \(Fmt.money(d.salePrice))"
                if d.energyBoost > 0 { what += " · perks guests up" }
                else if d.fill < 0.6 { what += " · a treat" }
                detail = what
            }
            if d.category == .bench {
                detail = d.isTable ? "Guests love to eat here" : d.restRate > 1.2 ? "Shady: guests rest faster" : d.restRate < 1 ? "Basic seat" : "A seat for tired guests"
            }
            if d.category == .feeder {
                let eaters = SpeciesCatalog.all.filter { $0.feederId == d.id }.map { $0.name.lowercased() + "s" }
                detail = "Food for " + ListFormatter.localizedString(byJoining: eaters)
            } else if d.category == .waterTrough {
                detail = "Drinking water for any animal"
            } else if d.category == .enrichment {
                let fans = ToyFit.fans(d.id).map { $0.name.lowercased() + "s" }
                detail = "Beats boredom"
                    + (fans.isEmpty ? "" : " · " + ListFormatter.localizedString(byJoining: fans) + " love it")
            }
            if d.upkeepPerMonth > 0 {
                let up = "\(Fmt.money(d.upkeepPerMonth))/mo upkeep"
                detail = detail.map { "\($0) · \(up)" } ?? up
            }
            return PaletteItem(id: "o-\(d.id)", name: d.name, sprite: .object(d.id), tool: .object(d.id),
                               cost: d.cost, priceText: Fmt.money(d.cost), detail: detail)
        }
    }

    /// Human name for the active tool.
    static func toolName(_ tool: Tool) -> String {
        switch tool {
        case .select: return "Select"
        case .terrain(let t): return "Paint \(t.displayName.lowercased())"
        case .path: return "Build path"
        case .fence(let f): return "Build \(f.displayName.lowercased())"
        case .removeFence: return "Remove fences"
        case .gate: return "Move keeper gate"
        case .object(let id): return "Place \(ObjectCatalog.def(id)?.name.lowercased() ?? id)"
        case .animal(let id): return "Adopt \(SpeciesCatalog.def(id)?.name.lowercased() ?? id)"
        case .staff(let r): return "Hire \(r.displayName.lowercased())"
        case .bulldoze: return "Bulldoze"
        }
    }
}

// MARK: - Dock (palette + toolbar + placement pill)

struct BuildDock: View {
    let env: HUDEnv

    var body: some View {
        VStack(spacing: 8) {
            if let cat = env.ui.category, cat.directTool == nil {
                Palette(env: env, category: cat)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            Toolbar(env: env)
                .overlay(alignment: .trailing) {
                    PlacementPill(env: env)
                        .fixedSize()
                        .alignmentGuide(.trailing) { d in d[.leading] - 12 }
                }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct Toolbar: View {
    let env: HUDEnv

    var body: some View {
        let activeCat = BuildCategory.of(env.session.tool)
        HStack(spacing: 2) {
            ForEach(BuildCategory.allCases) { cat in
                if cat == .bulldoze || cat == .terrain {
                    Capsule().fill(Theme.outline.opacity(0.12)).frame(width: 1, height: 30).padding(.horizontal, 3)
                }
                CategoryButton(cat: cat,
                               active: cat == activeCat && (cat.directTool != nil || env.session.tool != .select),
                               open: env.ui.category == cat) {
                    tap(cat)
                }
                .lessonPulse(Lesson.target(env) == .category(cat))
            }
        }
        .padding(6)
        .paintedPanel(radius: 18)
    }

    private func tap(_ cat: BuildCategory) {
        if let t = cat.directTool {
            env.session.tool = t
            env.ui.category = nil
            return
        }
        env.ui.category = env.ui.category == cat ? nil : cat
    }
}

private struct CategoryButton: View {
    let cat: BuildCategory
    let active: Bool
    let open: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Group {
                    if let icon = cat.icon {
                        HUDIcon(icon: icon, size: 19, tint: tint)
                    } else {
                        Image(systemName: cat.symbol).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(tint)
                            .frame(width: 19, height: 19)
                    }
                }
                Text(cat.shortTitle).font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(active || open ? Theme.leafDark : Theme.ink)
                    .lineLimit(1)
            }
            .frame(width: 62, height: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? Theme.leafLight : (open ? Theme.creamLit : (hovered ? Theme.well.opacity(0.7) : .clear)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(active ? Theme.leafDark.opacity(0.8) : (open ? Theme.outline.opacity(0.3) : .clear),
                                  lineWidth: active ? 1.2 : 0.8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help("\(cat.title): \(cat.help)")
    }

    private var tint: Color {
        if cat == .bulldoze { return active ? Theme.clay : Theme.ink }
        return active || open ? Theme.leafDark : Theme.ink
    }
}

private struct Palette: View {
    let env: HUDEnv
    let category: BuildCategory

    var body: some View {
        let items = PaletteItem.items(for: category, world: env.world)
        let wide = category == .animals || category == .staff
        // Cards have fixed widths, so the strip's width is known up front; it scrolls past ~900pt.
        let cardWidth: CGFloat = wide ? 226 : 96
        let stripWidth = CGFloat(items.count) * cardWidth + CGFloat(max(0, items.count - 1)) * 6 + 4
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(category.title).hudText(12.5, weight: .bold)
                Text(category.help).hudText(11).foregroundStyle(Theme.inkSoft)
                Spacer()
                Button { env.ui.category = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold))
                }
                .buttonStyle(.hud(.ghost))
                .help("Close (Esc)")
            }
            SideScroller(session: env.session, contentWidth: stripWidth, width: min(stripWidth, 900)) {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(items) { item in
                        PaletteCard(item: item, wide: wide, active: env.session.tool == item.tool,
                                    affordable: item.cost <= env.world.finance.cash,
                                    highlighted: Lesson.target(env) == .paletteItem(item.id)) {
                            let picking = env.session.tool != item.tool
                            env.session.tool = picking ? item.tool : .select
                            // Tuck the palette away once something is picked so it never covers the map;
                            // the placement pill shows what's in hand, and the category button reopens it.
                            if picking { withAnimation(.easeOut(duration: 0.15)) { env.ui.category = nil } }
                        }
                    }
                }
                .padding(2)
            }
            .id(category)
            if category == .animals && items.isEmpty {
                Text("No animals can be adopted in this scenario.").hudText(11.5).foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .fixedSize(horizontal: true, vertical: true)
        .paintedPanel(radius: 16)
    }
}

/// A sideways strip that scrolls with a mouse wheel (up/down moves it left/right), trackpad swipes, or the
/// arrow buttons that appear at whichever end has more to show. SwiftUI's horizontal ScrollView ignores a
/// plain mouse wheel on macOS, so the palettes do their own scrolling.
struct SideScroller<Content: View>: View {
    let session: SessionState
    let contentWidth: CGFloat
    let width: CGFloat
    @ViewBuilder var content: Content
    @State private var offset: CGFloat = 0
    @State private var monitor: Any?
    /// The strip's frame in window coordinates (top-left origin), to tell whether the wheel is over it.
    @State private var frame: CGRect = .zero

    private var maxOffset: CGFloat { max(0, contentWidth - width) }

    var body: some View {
        let o = min(max(offset, 0), maxOffset)
        content
            .fixedSize()
            .offset(x: -o)
            .frame(width: width, alignment: .leading)
            .clipped()
            .overlay(alignment: .leading) { if o > 0.5 { arrow(-1) } }
            .overlay(alignment: .trailing) { if o < maxOffset - 0.5 { arrow(1) } }
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { setFrame(g.frame(in: .global)) }
                    .onChange(of: g.frame(in: .global)) { _, f in setFrame(f) }
            })
            .onAppear { install() }
            .onDisappear { remove() }
            .animation(.easeOut(duration: 0.18), value: offset)
    }

    private func arrow(_ dir: CGFloat) -> some View {
        // The cards fade out under the arrow so it never sits on top of their text.
        let fade = [Theme.cream.opacity(0), Theme.cream.opacity(0.92), Theme.cream]
        return ZStack(alignment: dir < 0 ? .leading : .trailing) {
            LinearGradient(colors: dir < 0 ? fade.reversed() : fade, startPoint: .leading, endPoint: .trailing)
                .frame(width: 52)
                .allowsHitTesting(false)
            Button { scroll(by: dir * width * 0.75) } label: {
                Image(systemName: dir < 0 ? "chevron.left" : "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 24, height: 44)
            }
            .buttonStyle(.hud(.chip))
            .padding(.horizontal, 2)
            .help(dir < 0 ? "Show earlier items" : "Show more items")
        }
        .frame(maxHeight: .infinity)
    }

    private func scroll(by dx: CGFloat) {
        offset = min(max(min(max(offset, 0), maxOffset) + dx, 0), maxOffset)
    }

    private func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            guard maxOffset > 0, let content = e.window?.contentView else { return e }
            let p = e.locationInWindow
            let point = CGPoint(x: p.x, y: content.bounds.height - p.y)
            guard frame.insetBy(dx: -4, dy: -8).contains(point) else { return e }
            // Sideways swipes scroll directly; a plain wheel's up/down turns into left/right.
            let dx = abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) ? -e.scrollingDeltaX : -e.scrollingDeltaY
            let step = e.hasPreciseScrollingDeltas ? dx : dx * 12
            guard step != 0 else { return nil }
            var t = Transaction(); t.disablesAnimations = e.hasPreciseScrollingDeltas
            withTransaction(t) { scroll(by: step) }
            return nil   // don't also zoom or pan the map underneath
        }
    }

    private func setFrame(_ f: CGRect) {
        frame = f
        session.hudScrollAreas["palette"] = f.insetBy(dx: -4, dy: -8)
    }

    private func remove() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        session.hudScrollAreas["palette"] = nil
    }
}

private struct PaletteCard: View {
    let item: PaletteItem
    let wide: Bool
    let active: Bool
    let affordable: Bool
    var highlighted = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Group {
                if wide { wideBody } else { compactBody }
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(active ? Theme.leafLight : (hovered ? Theme.creamLit : Theme.well.opacity(0.45)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(active ? Theme.leafDark : Theme.outline.opacity(hovered ? 0.35 : 0.14),
                                  lineWidth: active ? 1.4 : 0.75)
            )
            .offset(y: hovered && !active ? -1.5 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .lessonPulse(highlighted, radius: 11, arrow: false)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .help(item.blurb ?? item.detail ?? item.name)
    }

    private var price: some View {
        Text(item.priceText).hudText(11, weight: .bold)
            .foregroundStyle(affordable ? Theme.leafDark : Theme.clay)
            .monospacedDigit()
    }

    private var compactBody: some View {
        VStack(spacing: 3) {
            SpriteThumb(key: item.sprite, size: 46)
                .frame(width: 80, height: 48)
            Text(item.name).hudText(11, weight: .semibold).lineLimit(1).minimumScaleFactor(0.85)
            price
        }
        .frame(width: 84)
    }

    private var wideBody: some View {
        HStack(alignment: .top, spacing: 8) {
            SpriteThumb(key: item.sprite, size: 52)
                .frame(width: 56, height: 64)
                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.creamLit.opacity(0.6)))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).hudText(12.5, weight: .bold)
                price
                if let b = item.blurb {
                    Text(b).hudText(10.5).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineLimit(3)
                }
                if let d = item.detail {
                    Text(d).hudText(10).foregroundStyle(Theme.inkFaint)
                }
            }
            .frame(width: 150, alignment: .leading)
        }
        .frame(height: 100, alignment: .top)
    }
}

/// Shows what the active tool is and what it will cost.
private struct PlacementPill: View {
    let env: HUDEnv

    var body: some View {
        let tool = env.session.tool
        if tool != .select {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(PaletteItem.toolName(tool)).hudText(11.5, weight: .bold)
                    Text("Esc or ⌃-click to stop").hudText(10).foregroundStyle(Theme.inkFaint)
                }
                if case .object(let id) = tool, ObjectCatalog.def(id)?.isRotatable == true {
                    Capsule().fill(Theme.outline.opacity(0.14)).frame(width: 1, height: 24)
                    Button {
                        env.session.placementRotation = (env.session.placementRotation + 1) % 4
                    } label: {
                        Label("Rotate", systemImage: "arrow.clockwise").hudText(11.5, weight: .semibold)
                    }
                    .buttonStyle(.plain)
                    .help("Rotate (R)")
                }
                if let cost = env.session.previewCost {
                    Capsule().fill(Theme.outline.opacity(0.14)).frame(width: 1, height: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tool == .bulldoze || tool == .removeFence ? "Refund" : "Cost").hudText(10).foregroundStyle(Theme.inkFaint)
                        Text(Fmt.money(abs(cost))).hudText(13, weight: .bold).monospacedDigit()
                            .foregroundStyle(cost > env.world.finance.cash ? Theme.clay : Theme.ink)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .paintedPanel(radius: 14)
        }
    }
}
