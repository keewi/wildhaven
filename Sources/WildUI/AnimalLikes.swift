import SwiftUI
import WildCore

/// The "Likes" tab of an animal's panel: what its species wants, each ticked off against its enclosure.
struct AnimalLikes: View {
    let env: HUDEnv
    let animal: Animal

    var body: some View {
        let w = env.world
        let a = animal
        if let sp = a.species {
            let enc = a.enclosureId.flatMap { w.enclosures[$0] }
            let mix = enc.map { Dictionary(uniqueKeysWithValues: WorldQuery.terrainMix($0, world: w)) } ?? [:]
            let objs = Set(enc.map { e in e.tiles.compactMap { w.object(at: $0)?.defId } } ?? [])
            let group = enc.map { e in WorldQuery.animals(in: e.id, world: w).filter { $0.speciesId == sp.id }.count } ?? 0
            VStack(alignment: .leading, spacing: 9) {
                if enc == nil {
                    Text("\(a.name) has no enclosure, so nothing is ticked off yet.")
                        .hudText(11).foregroundStyle(Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
                }

                SectionLabel("Ground")
                VStack(spacing: 4) {
                    ForEach(sp.terrainPrefs.sorted { $0.value > $1.value }, id: \.key) { t, want in
                        let have = mix[t] ?? 0
                        LikeRow(state: enc == nil ? .unknown : have >= want * 0.75 ? .yes : have > 0 ? .partly : .no,
                                text: t.displayName,
                                detail: enc == nil ? "\(Int(want * 100))%" : "\(Int((have * 100).rounded()))% of \(Int(want * 100))%")
                    }
                }

                SectionLabel("Favourite things")
                VStack(spacing: 4) {
                    ForEach(sp.likedObjects.filter { ObjectCatalog.def($0)?.category != .enrichment }, id: \.self) { id in
                        LikeRow(state: enc == nil ? .unknown : objs.contains(id) ? .yes : .no,
                                text: ObjectCatalog.def(id)?.name ?? id,
                                detail: objs.contains(id) ? "Has one" : where_(id))
                    }
                }

                SectionLabel("Toys")
                VStack(spacing: 4) {
                    let toysHere = objs.filter { ObjectCatalog.def($0)?.category == .enrichment }
                    ForEach(ToyFit.favorites(sp.id), id: \.id) { toy in
                        LikeRow(state: enc == nil ? .unknown : toysHere.contains(toy.id) ? .yes : .no,
                                text: toy.name, detail: toysHere.contains(toy.id) ? "Loves it · has one" : "Loves it · Care")
                    }
                    let meh = ToyFit.toys.filter { ToyFit.level($0.id, sp.id) == .meh }
                    if !meh.isEmpty {
                        Text("Not interested in: " + meh.map(\.name).joined(separator: ", "))
                            .hudText(10.5).foregroundStyle(Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
                    }
                }

                SectionLabel("Home")
                VStack(spacing: 4) {
                    let feeder = ObjectCatalog.def(sp.feederId)?.name ?? "Feeder"
                    LikeRow(state: enc == nil ? .unknown : objs.contains(sp.feederId) ? .yes : .no,
                            text: "Eats from a \(feeder.lowercased())", detail: objs.contains(sp.feederId) ? "Has one" : "Care")
                    if sp.swims {
                        let pond = (mix[.water] ?? 0) > 0
                        LikeRow(state: enc == nil ? .unknown : pond ? .yes : .no,
                                text: "Loves to swim", detail: pond ? "Has a pond" : "Paint water")
                    }
                    LikeRow(state: enc == nil ? .unknown : (sp.groupMin...sp.groupMax).contains(group) ? .yes : group > sp.groupMax ? .partly : .no,
                            text: "Groups of \(sp.groupMin)–\(sp.groupMax)",
                            detail: enc == nil ? "" : "\(group) here")
                    if let e = enc {
                        let need = sp.tilesPerAnimal * max(1, group)
                        LikeRow(state: e.tiles.count >= need ? .yes : e.tiles.count * 10 >= need * 8 ? .partly : .no,
                                text: "\(sp.tilesPerAnimal) tiles each", detail: "\(e.tiles.count) of \(need)")
                    } else {
                        LikeRow(state: .unknown, text: "\(sp.tilesPerAnimal) tiles each", detail: "")
                    }
                    let fence = enc.flatMap { w.weakestFence(of: $0) }
                    LikeRow(state: enc == nil || fence == nil ? .unknown : fence!.strength >= sp.minFenceStrength ? .yes : .no,
                            text: "Needs " + FenceType.needed(sp.minFenceStrength),
                            detail: fence.map { $0.displayName } ?? "")
                }
            }
        }
    }

    private func where_(_ id: String) -> String {
        switch ObjectCatalog.def(id)?.category {
        case .scenery: return "Scenery"
        case .shelter: return "Care"
        default: return "Care"
        }
    }
}

struct LikeRow: View {
    enum State { case yes, partly, no, unknown }
    let state: State
    let text: String
    let detail: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(color)
            Text(text).hudText(11.5).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Text(detail).hudText(10.5, weight: .semibold).foregroundStyle(state == .no ? Theme.clay : Theme.inkSoft)
                .multilineTextAlignment(.trailing)
        }
    }

    private var symbol: String {
        switch state {
        case .yes: return "checkmark.circle.fill"
        case .partly: return "circle.lefthalf.filled"
        case .no: return "xmark.circle"
        case .unknown: return "circle"
        }
    }

    private var color: Color {
        switch state {
        case .yes: return Theme.leaf
        case .partly: return Theme.sun
        case .no: return Theme.clay
        case .unknown: return Theme.inkFaint
        }
    }
}

/// Two-or-more tab switcher drawn in the HUD style.
struct HUDTabs: View {
    let tabs: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { i, t in
                Button { selection = i } label: {
                    Text(t).hudText(11.5, weight: .bold)
                        .foregroundStyle(selection == i ? Theme.ink : Theme.inkSoft)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selection == i ? Theme.creamLit : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(selection == i ? Theme.outline.opacity(0.5) : .clear, lineWidth: 0.8))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.well.opacity(0.6)))
    }
}

/// Breeding status on the animal's Status tab: a one-line verdict that expands to the checklist.
struct BreedingSection: View {
    let env: HUDEnv
    let animal: Animal
    @AppStorage("animalPanel.breedingOpen") private var open = false

    var body: some View {
        if let r = Breeding.report(animal, in: env.world) {
            VStack(alignment: .leading, spacing: 4) {
                Button { if !r.expecting { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text("Breeding").hudText(11.5, weight: .bold).foregroundStyle(Theme.inkSoft)
                        Spacer(minLength: 6)
                        Image(systemName: r.expecting ? "heart.fill" : r.ready ? "checkmark.circle.fill" : "hourglass")
                            .font(.system(size: 10.5))
                            .foregroundStyle(r.expecting ? Theme.clay : r.ready ? Theme.leaf : Theme.sun)
                        Text(r.headline).hudText(11, weight: .semibold)
                            .foregroundStyle(r.expecting || r.ready ? Theme.leafDark : Theme.ink)
                            .lineLimit(1)
                        if !r.expecting {
                            Image(systemName: open ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8.5, weight: .bold)).foregroundStyle(Theme.inkFaint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(r.expecting ? "" : open ? "Hide the checklist" : "Show what a baby needs")
                if open && !r.expecting {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(r.conditions, id: \.self) { c in
                            LikeRow(state: c.met ? .yes : .no, text: c.text, detail: c.detail)
                        }
                        if r.ready, animal.sex == .female {
                            Text("About a \(Int(Breeding.dailyChance * 100))% chance each day.")
                                .hudText(10).foregroundStyle(Theme.inkFaint)
                        }
                    }
                    .padding(.leading, 2)
                }
            }
        }
    }
}
