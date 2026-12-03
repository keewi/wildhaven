import SwiftUI
import WildArt
import WildCore
import AppKit

/// Right-side panel describing `session.selection`.
struct InfoPanel: View {
    let env: HUDEnv
    let ref: EntityRef

    var body: some View {
        let world = env.world
        let exists = WorldQuery.exists(ref, world: world)
        VStack(alignment: .leading, spacing: 0) {
            header(exists: exists)
            Rectangle().fill(Theme.outline.opacity(0.1)).frame(height: 1).padding(.horizontal, 12)
            if exists {
                HUDScroll { content.padding(12) }
            } else {
                Text("This is no longer in the zoo.").hudText(12).foregroundStyle(Theme.inkSoft).padding(12)
            }
        }
        .frame(width: 304)
        .paintedPanel(radius: 16)
    }

    // MARK: Header

    private func header(exists: Bool) -> some View {
        let (title, subtitle) = titles
        return HStack(spacing: 10) {
            if exists, let key = ref.sprite(world: env.world) {
                SpriteThumb(key: key, size: 40)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Theme.creamLit.opacity(0.8)))
                    .overlay(Circle().strokeBorder(Theme.outline.opacity(0.2), lineWidth: 0.75))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).hudText(15, weight: .bold).lineLimit(1)
                if let subtitle { Text(subtitle).hudText(11.5).foregroundStyle(Theme.inkSoft).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if exists {
                Button { env.locate(ref) } label: {
                    Image(systemName: "scope").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.hud(.ghost))
                .help("Locate on the map")
            }
            Button { env.session.selection = nil } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
            }
            .buttonStyle(.hud(.ghost))
            .help("Close (Esc)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var titles: (String, String?) {
        let w = env.world
        switch ref {
        case .animal(let id):
            guard let a = w.animals[id] else { return ("Animal", nil) }
            let species = a.species?.name ?? a.speciesId.capitalized
            return (a.name, "\(a.isBaby ? "Baby " + species.lowercased() : species) · \(a.sex == .female ? "female" : "male")")
        case .guest(let id):
            guard let g = w.guests[id] else { return ("Guest", nil) }
            return (g.name, "Guest · \(g.state.displayName.lowercased())")
        case .staff(let id):
            guard let s = w.staff[id] else { return ("Staff", nil) }
            return (s.name, s.role.displayName)
        case .object(let id):
            guard let o = w.objects[id] else { return ("Object", nil) }
            return (o.def?.name ?? o.defId, o.def?.category.displayName)
        case .enclosure(let id):
            guard let e = w.enclosures[id] else { return ("Enclosure", nil) }
            return (e.name, "Enclosure")
        case .tile(let p):
            return (w.terrain(at: p)?.displayName ?? "Tile", "Tile \(p.x), \(p.y)")
        case .fence(let e):
            return (w.fence(at: e)?.type.displayName ?? "Fence", "Fence")
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        let w = env.world
        switch ref {
        case .animal(let id): if let a = w.animals[id] { AnimalInfo(env: env, animal: a) }
        case .guest(let id): if let g = w.guests[id] { GuestInfo(env: env, guest: g) }
        case .staff(let id): if let s = w.staff[id] { StaffInfo(env: env, staff: s) }
        case .object(let id): if let o = w.objects[id] { ObjectInfo(env: env, object: o) }
        case .enclosure(let id): if let e = w.enclosures[id] { EnclosureInfo(env: env, enclosure: e) }
        case .tile(let p): TileInfo(env: env, tile: p)
        case .fence(let e): if let f = w.fence(at: e) { FenceInfo(env: env, edge: e, fence: f) }
        }
    }
}

/// Bulleted thoughts in quotes.
private struct Thoughts: View {
    let thoughts: [String]
    var body: some View {
        if !thoughts.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel("Thoughts")
                Well(padding: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(thoughts.suffix(4).reversed().enumerated()), id: \.offset) { _, t in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "bubble.left.fill").font(.system(size: 8)).foregroundStyle(Theme.inkFaint)
                                Text("“\(t)”").hudText(11.5).italic().fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

private struct HappinessHeadline: View {
    let value: Double
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: value >= 0.6 ? "face.smiling.inverse" : (value >= 0.3 ? "face.dashed" : "cloud.rain.fill"))
                .font(.system(size: 15)).foregroundStyle(Theme.meter(value))
            Text("Happiness").hudText(12, weight: .semibold)
            MeterBar(value: value, height: 9)
            Text(Fmt.percent(value)).hudText(12, weight: .bold).monospacedDigit().frame(width: 36, alignment: .trailing)
        }
    }
}

// MARK: - Animal

private struct AnimalInfo: View {
    let env: HUDEnv
    let animal: Animal
    @State private var confirmSell = false
    @State private var tab = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HappinessHeadline(value: animal.happiness)
            HUDTabs(tabs: ["Status", "Likes"], selection: $tab)
            if tab == 0 { status } else { AnimalLikes(env: env, animal: animal) }
        }
    }

    @ViewBuilder private var status: some View {
        let a = animal
        VStack(alignment: .leading, spacing: 9) {
            VStack(spacing: 3) {
                FactRow(label: "Age", value: Fmt.age(days: a.ageDays))
                FactRow(label: "Doing", value: a.state.displayName, valueColor: a.state == .escaped ? Theme.clay : Theme.ink)
                FactRow(label: "Loves", value: ToyFit.favorites(a.speciesId).map(\.name).joined(separator: ", "))
                if let p = a.pregnancyDays {
                    FactRow(label: "Expecting", value: "in \(Fmt.countdown(days: p))", valueColor: Theme.leafDark)
                }
                HStack {
                    Text("Home").hudText(11.5).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    if let eid = a.enclosureId, let e = env.world.enclosures[eid] {
                        Button(e.name) { env.select(.enclosure(eid)) }
                            .buttonStyle(.hud(.ghost))
                            .padding(.trailing, -6)
                            .help("Show enclosure")
                    } else {
                        Text("No enclosure").hudText(11.5, weight: .semibold).foregroundStyle(Theme.clay)
                    }
                }
            }
            SectionLabel("Needs")
            VStack(spacing: 4) {
                NeedRow(label: "Food", value: a.hunger)
                NeedRow(label: "Water", value: a.thirst)
                NeedRow(label: "Energy", value: a.energy)
                NeedRow(label: "Company", value: a.social)
                NeedRow(label: "Habitat", value: a.environment)
                NeedRow(label: "Fun", value: a.fun)
                NeedRow(label: "Health", value: a.health)
            }
            Thoughts(thoughts: a.thoughts)
            HStack {
                if let s = a.species {
                    Text("Eats \(Fmt.money(s.foodCostPerMonth))/mo").hudText(10.5).foregroundStyle(Theme.inkFaint)
                }
                Spacer()
                Button(role: .destructive) { confirmSell = true } label: {
                    Label("Sell", systemImage: "arrow.uturn.left")
                }
                .buttonStyle(.hud(.danger))
                .confirmationDialog("Sell \(a.name)?", isPresented: $confirmSell) {
                    Button("Sell \(a.name)", role: .destructive) {
                        if env.send(.sellAnimal(id: a.id)) { env.session.selection = nil }
                    }
                } message: {
                    Text("\(a.name) will go to another zoo. This can't be undone.")
                }
            }
            .padding(.top, 2)
        }
    }
}

// MARK: - Guest

private struct GuestInfo: View {
    let env: HUDEnv
    let guest: Guest

    var body: some View {
        let g = guest
        VStack(alignment: .leading, spacing: 9) {
            HappinessHeadline(value: g.happiness)
            VStack(spacing: 3) {
                FactRow(label: "Cash", value: Fmt.money(g.cash))
                FactRow(label: "Time in zoo", value: Self.visitLength(g.minutesInZoo))
                if g.carryingTrash { FactRow(label: "Holding", value: "Some trash", valueColor: Theme.sun) }
            }
            SectionLabel("Needs")
            VStack(spacing: 4) {
                NeedRow(label: "Food", value: g.hunger)
                NeedRow(label: "Drink", value: g.thirst)
                NeedRow(label: "Energy", value: g.energy)
                NeedRow(label: "Restroom", value: g.bladder)
            }
            Thoughts(thoughts: g.thoughts)
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel("Animals seen")
                if g.seenSpecies.isEmpty {
                    Text("Nothing yet").hudText(11.5).foregroundStyle(Theme.inkFaint)
                } else {
                    FlowChips(items: g.seenSpecies.sorted().map { SpeciesCatalog.def($0)?.name ?? $0 })
                }
            }
        }
    }
}

/// Simple wrapping row of small chips.
private struct FlowChips: View {
    let items: [String]
    var body: some View {
        // Chips are short; a 3-column grid wraps well enough at panel width.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 4, alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(items, id: \.self) { s in
                Text(s).hudText(11, weight: .semibold)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Theme.leafLight.opacity(0.8)))
                    .overlay(Capsule().strokeBorder(Theme.leafDark.opacity(0.35), lineWidth: 0.6))
            }
        }
    }
}

// MARK: - Staff

private struct StaffInfo: View {
    let env: HUDEnv
    let staff: Staff
    @State private var confirmFire = false

    var body: some View {
        let s = staff
        VStack(alignment: .leading, spacing: 9) {
            VStack(spacing: 3) {
                FactRow(label: "Doing", value: WorldQuery.taskDescription(s.task, world: env.world))
                FactRow(label: "Salary", value: "\(Fmt.money(s.role.salaryPerMonth)) / month")
            }
            Text(s.role.blurb).hudText(11).foregroundStyle(Theme.inkSoft)
            if s.role == .keeper { KeeperAssignment(env: env, staff: s) }
            HStack {
                Spacer()
                Button(role: .destructive) { confirmFire = true } label: {
                    Label("Fire", systemImage: "person.fill.xmark")
                }
                .buttonStyle(.hud(.danger))
                .confirmationDialog("Let \(s.name) go?", isPresented: $confirmFire) {
                    Button("Fire \(s.name)", role: .destructive) {
                        if env.send(.fireStaff(id: s.id)) { env.session.selection = nil }
                    }
                }
            }
        }
    }
}

private struct KeeperAssignment: View {
    let env: HUDEnv
    let staff: Staff

    var body: some View {
        let enclosures = env.world.enclosures.values.sorted { $0.name < $1.name }
        let assigned = Set(staff.assignedEnclosures)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SectionLabel("Looks after")
                Spacer()
                Text(assigned.isEmpty ? "All enclosures" : "\(assigned.count) of \(enclosures.count)")
                    .hudText(10.5).foregroundStyle(Theme.inkFaint)
            }
            if enclosures.isEmpty {
                Text("Build an enclosure first.").hudText(11.5).foregroundStyle(Theme.inkFaint)
            } else {
                Well(padding: 4) {
                    VStack(spacing: 0) {
                        ForEach(enclosures) { e in
                            let on = assigned.contains(e.id)
                            Button {
                                var next = assigned
                                if on { next.remove(e.id) } else { next.insert(e.id) }
                                env.send(.assignKeeper(staffId: staff.id, enclosureIds: next.sorted()))
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: on ? "checkmark.square.fill" : "square")
                                        .foregroundStyle(on ? Theme.leafDark : Theme.inkFaint)
                                    Text(e.name).hudText(11.5)
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.hud(.ghost))
                        }
                    }
                }
                Text("Leave all unticked to cover every enclosure.").hudText(10).foregroundStyle(Theme.inkFaint)
            }
        }
    }
}

// MARK: - Enclosure

private struct EnclosureInfo: View {
    let env: HUDEnv
    let enclosure: Enclosure
    @State private var name: String = ""
    @State private var editing = false
    @FocusState private var focused: Bool

    var body: some View {
        let e = enclosure
        let w = env.world
        let animals = WorldQuery.animals(in: e.id, world: w)
        let species = Array(Set(animals.map(\.speciesId))).sorted()
        let mix = WorldQuery.terrainMix(e, world: w)
        VStack(alignment: .leading, spacing: 9) {
            // Rename
            HStack(spacing: 6) {
                if editing {
                    TextField("Name", text: $name)
                        .textFieldStyle(.plain)
                        .hudText(12.5, weight: .semibold)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.creamLit))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.leafDark.opacity(0.6), lineWidth: 1))
                        .focused($focused)
                        .onSubmit(commitName)
                        .onExitCommand { editing = false }
                    Button("Save", action: commitName).buttonStyle(.hud(.primary))
                } else {
                    Button {
                        name = e.name
                        editing = true
                        focused = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    .buttonStyle(.hud(.chip))
                    Spacer()
                }
            }

            VStack(spacing: 3) {
                FactRow(label: "Size", value: "\(Fmt.int(e.tiles.count)) tiles")
                FactRow(label: "Animals", value: "\(animals.count)")
            }
            let feeders = w.feederIds(in: e)
            if feeders.isEmpty {
                HStack(spacing: 8) {
                    HUDIcon(icon: .food, size: 13, tint: Theme.clay)
                    Text("No feeder yet: add one from Care").hudText(11.5).foregroundStyle(Theme.inkSoft)
                    Spacer()
                }
            } else {
                ForEach(feeders, id: \.self) { fid in
                    let level = e.food(fid)
                    HStack(spacing: 8) {
                        HUDIcon(icon: .food, size: 13, tint: Theme.meter(level))
                        Text(ObjectCatalog.def(fid)?.name ?? "Food").hudText(11.5).foregroundStyle(Theme.inkSoft)
                            .lineLimit(1).frame(width: 78, alignment: .leading)
                        MeterBar(value: level)
                        Text(Fmt.percent(level)).hudText(10.5, weight: .medium).foregroundStyle(Theme.inkSoft)
                            .monospacedDigit().frame(width: 32, alignment: .trailing)
                    }
                }
            }

            if !mix.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel("Ground")
                    TerrainMixBar(mix: mix)
                }
            }

            if !species.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel("How well it suits")
                    VStack(spacing: 4) {
                        ForEach(species, id: \.self) { sid in
                            NeedRow(label: SpeciesCatalog.def(sid)?.name ?? sid, value: e.suitability[sid] ?? 0)
                        }
                    }
                }
            }

            if !e.issues.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel("Needs attention")
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(e.issues.enumerated()), id: \.offset) { _, issue in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                HUDIcon(icon: .warning, size: 11, tint: Theme.sun)
                                Text(issue).hudText(11.5).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                SectionLabel("Residents")
                if animals.isEmpty {
                    Text("No animals yet. Use Animals in the toolbar to adopt some.").hudText(11.5)
                        .foregroundStyle(Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
                } else {
                    Well(padding: 3) {
                        VStack(spacing: 0) {
                            ForEach(animals.prefix(12)) { a in
                                Button { env.select(.animal(a.id)) } label: {
                                    HStack(spacing: 8) {
                                        SpriteThumb(key: .animal(species: a.speciesId, pose: .stand, frame: 0, baby: a.isBaby), size: 20)
                                        Text(a.name).hudText(11.5, weight: .semibold)
                                        Text(a.species?.name ?? "").hudText(10.5).foregroundStyle(Theme.inkFaint)
                                        Spacer()
                                        MeterBar(value: a.happiness, height: 5).frame(width: 44)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.hud(.ghost))
                            }
                            if animals.count > 12 {
                                Text("and \(animals.count - 12) more").hudText(10.5).foregroundStyle(Theme.inkFaint).padding(4)
                            }
                        }
                    }
                }
            }
        }
    }

    private func commitName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed != enclosure.name {
            env.send(.renameEnclosure(id: enclosure.id, name: trimmed))
        }
        editing = false
    }
}

private struct TerrainMixBar: View {
    let mix: [(Terrain, Double)]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(Array(mix.enumerated()), id: \.offset) { _, m in
                        Rectangle().fill(Theme.terrain(m.0)).frame(width: geo.size.width * m.1)
                    }
                }
            }
            .frame(height: 9)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Theme.outline.opacity(0.25), lineWidth: 0.6))
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                      alignment: .leading, spacing: 3) {
                ForEach(Array(mix.prefix(6).enumerated()), id: \.offset) { _, m in
                    HStack(spacing: 4) {
                        Circle().fill(Theme.terrain(m.0)).frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(Theme.outline.opacity(0.3), lineWidth: 0.5))
                        Text("\(m.0.displayName) \(Fmt.percent(m.1))").hudText(10.5).foregroundStyle(Theme.inkSoft)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

// MARK: - Object

/// A stand's price with − / + buttons and how guests feel about it.
private struct PriceRow: View {
    let env: HUDEnv
    let object: PlacedObject
    let def: ObjectDef

    var body: some View {
        let price = object.price
        let fair = def.fairPrice
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("Price").hudText(11.5).foregroundStyle(Theme.inkSoft)
                Spacer()
                Button { set(price - step) } label: { Image(systemName: "minus") }
                    .buttonStyle(.hud(.ghost)).disabled(price <= 0)
                    .help("Lower the price by \(Fmt.money(step)) (hold ⇧ for $5)")
                Text(Fmt.money(price)).hudText(13, weight: .semibold).monospacedDigit().frame(minWidth: 44)
                Button { set(price + step) } label: { Image(systemName: "plus") }
                    .buttonStyle(.hud(.ghost)).disabled(price >= 50)
                    .help("Raise the price by \(Fmt.money(step)) (hold ⇧ for $5)")
            }
            Text(verdict(price, fair)).hudText(10.5).foregroundStyle(color(price, fair))
        }
    }

    private var step: Double { NSEvent.modifierFlags.contains(.shift) ? 5 : 1 }
    private func set(_ p: Double) { _ = env.send(.setObjectPrice(objectId: object.id, price: max(0, p))) }

    private func verdict(_ p: Double, _ fair: Double) -> String {
        if p == 0 { return "Free: guests love it, but you earn nothing" }
        if p > fair * 2 { return "Way too expensive: most guests walk away (fair is \(Fmt.money(fair)))" }
        if p > fair { return "Pricey: guests pay but grumble (fair is \(Fmt.money(fair)))" }
        if p <= fair * 0.7 { return "A bargain: guests buy more often and leave happier" }
        return "Fair price: guests are happy to pay up to \(Fmt.money(fair))"
    }

    private func color(_ p: Double, _ fair: Double) -> Color {
        p > fair * 2 ? Theme.clay : p > fair ? Theme.sun : Theme.leafDark
    }
}

private struct ObjectInfo: View {
    let env: HUDEnv
    let object: PlacedObject

    var body: some View {
        let o = object
        let d = o.def
        VStack(alignment: .leading, spacing: 9) {
            VStack(spacing: 3) {
                if let d, d.salePrice > 0 {
                    PriceRow(env: env, object: o, def: d)
                    FactRow(label: "Sold this month", value: Fmt.int(o.salesThisMonth))
                    FactRow(label: "Revenue this month", value: Fmt.money(o.revenueThisMonth), valueColor: Theme.leafDark)
                }
                if let d, d.upkeepPerMonth > 0 {
                    FactRow(label: "Upkeep", value: "\(Fmt.money(d.upkeepPerMonth)) / month")
                }
                if let d, d.appeal > 0 {
                    FactRow(label: "Appeal", value: Fmt.percent(d.appeal))
                }
            }
            if let c = d?.category, c == .trashCan || c == .restroom {
                NeedRow(label: c == .trashCan ? "Fullness" : "Dirtiness", value: o.dirtiness)
                    .tint(Theme.sun)
            }
            if let eid = env.world.enclosureAt[o.origin], let e = env.world.enclosures[eid] {
                HStack {
                    Text("In").hudText(11.5).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Button(e.name) { env.select(.enclosure(eid)) }.buttonStyle(.hud(.ghost)).padding(.trailing, -6)
                }
            }
            if d?.category != .entrance {
                HStack {
                    Spacer()
                    Button(role: .destructive) {
                        if env.send(.bulldoze(o.origin)) { env.session.selection = nil }
                    } label: {
                        Label("Bulldoze", systemImage: "hammer.fill")
                    }
                    .buttonStyle(.hud(.danger))
                    .help("Remove it for a 50% refund")
                }
            }
        }
    }
}

// MARK: - Fence & tile

private struct FenceInfo: View {
    let env: HUDEnv
    let edge: EdgeKey
    let fence: Fence

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            NeedRow(label: "Condition", value: fence.health)
            VStack(spacing: 3) {
                FactRow(label: "State", value: fence.isBroken ? "Broken: animals can escape" : (fence.health < 0.4 ? "Damaged" : "Sturdy"),
                        valueColor: fence.isBroken ? Theme.clay : (fence.health < 0.4 ? Theme.sun : Theme.leafDark))
                FactRow(label: "Strength", value: "\(fence.type.strength)")
                FactRow(label: "Guests can see through", value: fence.type.guestsCanSeeThrough ? "Yes" : "No")
            }
            Text("Maintenance workers repair fences below 60%.").hudText(10.5).foregroundStyle(Theme.inkFaint)
            HStack {
                Spacer()
                Button(role: .destructive) {
                    if env.send(.removeFences([edge])) { env.session.selection = nil }
                } label: {
                    Label("Remove", systemImage: "hammer.fill")
                }
                .buttonStyle(.hud(.danger))
            }
        }
    }
}

private struct TileInfo: View {
    let env: HUDEnv
    let tile: TilePos

    var body: some View {
        let w = env.world
        VStack(alignment: .leading, spacing: 6) {
            if let t = w.terrain(at: tile) {
                FactRow(label: "Ground", value: t.displayName)
            }
            if let eid = w.enclosureAt[tile], let e = w.enclosures[eid] {
                HStack {
                    Text("Enclosure").hudText(11.5).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Button(e.name) { env.select(.enclosure(eid)) }.buttonStyle(.hud(.ghost)).padding(.trailing, -6)
                }
            }
            if let o = w.object(at: tile) {
                HStack {
                    Text("Object").hudText(11.5).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Button(o.def?.name ?? o.defId) { env.select(.object(o.id)) }.buttonStyle(.hud(.ghost)).padding(.trailing, -6)
                }
            }
            if tile == w.entranceTile {
                Text("Guests arrive and leave here.").hudText(11).foregroundStyle(Theme.inkFaint)
            }
        }
    }
}

private extension GuestInfo {
    /// `minutesInZoo` counts game-clock seconds / 60; show it as time on the zoo's clock (a day is 24 hours).
    static func visitLength(_ minutesInZoo: Double) -> String {
        let gameMinutes = Int(minutesInZoo * 60 / ZooClock.secondsPerDay * 24 * 60)
        let h = gameMinutes / 60, m = gameMinutes % 60
        return h > 0 ? "\(h) h \(m) min" : "\(m) min"
    }
}
