import Foundation
import WildCore

/// Formats a dollar amount for player messages: "$1,200".
func money(_ v: Double) -> String {
    let sign = v < 0 ? "-" : ""
    return sign + "$" + (moneyFormatter.string(from: NSNumber(value: abs(v).rounded())) ?? "\(Int(abs(v).rounded()))")
}

private let moneyFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.maximumFractionDigits = 0
    f.locale = Locale(identifier: "en_US")
    return f
}()

/// Fraction of the purchase price refunded when bulldozing an object or selling an animal.
let objectRefundRate = 0.5
let animalRefundRate = 0.5
let fenceRefundRate = 0.25

extension ZooController {
    func run(_ cmd: ZooCommand, commit: Bool) -> CommandResult {
        switch cmd {
        case .paintTerrain(let t, let tiles): return paint(t, tiles, commit)
        case .buildFence(let type, let edges): return buildFences(type, edges, commit)
        case .removeFences(let edges): return removeFences(edges, commit)
        case .setGate(let edge): return setGate(edge, commit)
        case .placeObject(let defId, let at, let rotation): return placeObject(defId, at, rotation, commit)
        case .bulldoze(let at): return bulldoze(at, commit)
        case .adoptAnimal(let speciesId, let at): return adopt(speciesId, at, commit)
        case .sellAnimal(let id): return sellAnimal(id, commit)
        case .hireStaff(let role, let at): return hire(role, at, commit)
        case .fireStaff(let id): return fire(id, commit)
        case .assignKeeper(let staffId, let ids): return assignKeeper(staffId, ids, commit)
        case .setAdmissionPrice(let p): return setAdmission(p, commit)
        case .setObjectPrice(let id, let p): return setObjectPrice(id, p, commit)
        case .renameEnclosure(let id, let name): return rename(id, name, commit)
        }
    }

    // MARK: Placement rules

    /// Why an object of this category can't sit on this terrain (nil = fine).
    static func terrainProblem(_ cat: ObjectCategory, on t: Terrain) -> String? {
        if t == .water { return "Can't build on water" }
        switch cat {
        case .entrance: return t == .path ? nil : "The entrance must stay on a path"
        case .bench, .trashCan: return t == .path ? nil : "Benches and trash cans go on paths"
        case .foodStand, .drinkStand, .giftShop, .restroom:
            return t == .path ? "Guest buildings go beside a path, not on it" : nil
        case .scenery, .shelter, .enrichment:
            return t == .path ? "Scenery, shelters and toys can't go on a path" : nil
        case .feeder, .waterTrough:
            return t == .path ? "Feeders and troughs go inside an enclosure" : nil
        }
    }

    private func notEnough(_ cost: Double) -> Bool { cost > 0 && cost > world.finance.cash + 1e-9 }

    private static let notEnoughMoney = "Not enough money"

    // MARK: Terrain

    private func paint(_ t: Terrain, _ tiles: [TilePos], _ commit: Bool) -> CommandResult {
        var seen = Set<TilePos>()
        var todo: [TilePos] = []
        var skip: String?
        var animalTiles = Set<TilePos>()
        if t == .water {
            for a in world.animals.values where !(a.species?.swims ?? false) { animalTiles.insert(a.pos.tile) }
        }
        for p in tiles where seen.insert(p).inserted {
            guard let cur = world.terrain(at: p), cur != t else { continue }
            if p == world.entranceTile {
                skip = skip ?? "The entrance must stay on a path"
                continue
            }
            if t == .path, world.enclosureAt[p] != nil {
                skip = skip ?? "Paths can't go inside an enclosure"
                continue
            }
            if let o = world.object(at: p), let d = o.def, Self.terrainProblem(d.category, on: t) != nil {
                skip = skip ?? (t == .water ? "Can't put water under the \(d.name.lowercased())"
                                            : "Can't paint \(t.displayName.lowercased()) under the \(d.name.lowercased())")
                continue
            }
            if animalTiles.contains(p) {
                skip = skip ?? "An animal is standing there"
                continue
            }
            todo.append(p)
        }
        if todo.isEmpty { return .fail(skip ?? "Already \(t.displayName.lowercased())") }
        let cost = Double(todo.count) * t.cost
        if notEnough(cost) { return .fail(Self.notEnoughMoney) }
        if commit {
            for p in todo { world.setTerrain(t, at: p) }
            world.finance.record(.construction, cost)
            EnclosureDetector.refresh(world)
        }
        return CommandResult(success: true, message: skip.map { "Some tiles were skipped: \($0)" }, cost: cost)
    }

    // MARK: Fences

    private func buildFences(_ type: FenceType, _ edges: [EdgeKey], _ commit: Bool) -> CommandResult {
        var seen = Set<EdgeKey>()
        var todo: [EdgeKey] = []
        var skip: String?
        for e in edges where seen.insert(e).inserted {
            let (a, b) = e.tiles
            guard world.inBounds(a), world.inBounds(b) else {
                skip = skip ?? "Fences can't go on the edge of the map"
                continue
            }
            if world.isPath(a) && world.isPath(b) {
                skip = skip ?? "Fences can't block a path"
                continue
            }
            if let f = world.fence(at: e), f.type == type {
                skip = skip ?? "There's already a \(type.displayName.lowercased()) there"
                continue
            }
            todo.append(e)
        }
        if todo.isEmpty { return .fail(skip ?? "Drag along tile edges to build a fence") }
        let cost = Double(todo.count) * type.cost
        if notEnough(cost) { return .fail(Self.notEnoughMoney) }
        if commit {
            for e in todo { world.setFence(Fence(type: type), at: e) }
            world.finance.record(.construction, cost)
            EnclosureDetector.refresh(world)
        }
        return CommandResult(success: true, message: skip.map { "Some sections were skipped: \($0)" }, cost: cost)
    }

    private func setGate(_ edge: EdgeKey, _ commit: Bool) -> CommandResult {
        guard let f = world.fence(at: edge) else { return .fail("Click a fence to put the gate there") }
        let (a, b) = edge.tiles
        let encA = world.enclosure(at: a), encB = world.enclosure(at: b)
        guard let enc = encA ?? encB else { return .fail("Gates go in an enclosure's fence") }
        if enc.gate == edge { return .fail("The keeper gate is already here") }
        let outside = encA === enc ? b : a
        guard world.inBounds(outside), let t = world.terrain(at: outside), t != .water,
              world.object(at: outside)?.def?.category.isGuestBuilding != true else {
            return .fail("Keepers need dry land outside the gate")
        }
        _ = f
        if commit {
            enc.gate = edge
            world.setEnclosures(Array(world.enclosures.values))   // re-index gates and redraw fences
            world.post("Moved \(enc.name)'s keeper gate.", kind: .info, subject: .enclosure(enc.id))
        }
        return CommandResult(success: true)
    }

    private func removeFences(_ edges: [EdgeKey], _ commit: Bool) -> CommandResult {
        let todo = Array(Set(edges)).filter { world.fence(at: $0) != nil }
        if todo.isEmpty { return .fail("There's no fence here") }
        let refund = todo.reduce(0) { $0 + (world.fence(at: $1)?.type.cost ?? 0) * fenceRefundRate }
        if commit {
            for e in todo { world.setFence(nil, at: e) }
            world.finance.record(.construction, -refund)
            EnclosureDetector.refresh(world)
        }
        return CommandResult(success: true, message: "Refund \(money(refund))", cost: -refund)
    }

    // MARK: Objects

    private func placeObject(_ defId: String, _ p: TilePos, _ rotation: Int, _ commit: Bool) -> CommandResult {
        guard let d = ObjectCatalog.def(defId) else { return .fail("Unknown object") }
        if d.category == .entrance { return .fail("The zoo already has an entrance") }
        guard let t = world.terrain(at: p) else { return .fail("That's outside the zoo") }
        if world.object(at: p) != nil { return .fail("Something is already there") }
        if let problem = Self.terrainProblem(d.category, on: t) { return .fail(problem) }
        if d.category == .feeder || d.category == .waterTrough {
            guard let eid = world.enclosureAt[p] else { return .fail("Feeders and troughs go inside an enclosure") }
            // Animals eat and drink from a neighbouring tile, so one must stay free.
            let reachable = p.neighbors4.contains { n in
                world.enclosureAt[n] == eid && world.terrain(at: n) != .water && world.terrain(at: n) != .path
                    && (world.object(at: n).map { [.scenery, .enrichment, .shelter].contains($0.def?.category) } ?? true)
            }
            if !reachable { return .fail("Leave a free tile beside it so animals can reach it") }
        }
        if d.category.isGuestBuilding {
            if world.enclosureAt[p] != nil { return .fail("Guest buildings can't go inside an enclosure") }
            if !p.neighbors4.contains(where: { world.isPath($0) }) {
                return .fail("Guest buildings must be next to a path")
            }
            if world.animals.values.contains(where: { $0.pos.tile == p }) { return .fail("An animal is standing there") }
        }
        if notEnough(d.cost) { return .fail(Self.notEnoughMoney) }
        if commit {
            world.addObject(PlacedObject(id: world.makeId(), defId: d.id, origin: p, rotation: d.isRotatable ? rotation : 0))
            world.finance.record(.construction, d.cost)
        }
        return CommandResult(success: true, cost: d.cost)
    }

    private func bulldoze(_ p: TilePos, _ commit: Bool) -> CommandResult {
        guard world.inBounds(p) else { return .fail("That's outside the zoo") }
        if let o = world.object(at: p) {
            guard let d = o.def, d.category != .entrance else { return .fail("The zoo entrance can't be removed") }
            let refund = d.cost * objectRefundRate
            if commit {
                world.removeObject(o.id)
                world.finance.record(.construction, -refund)
            }
            return CommandResult(success: true, message: "Removed \(d.name.lowercased()), refund \(money(refund))", cost: -refund)
        }
        if world.isPath(p) {
            if p == world.entranceTile { return .fail("The entrance must stay on a path") }
            if commit {
                world.setTerrain(.grass, at: p)
                EnclosureDetector.refresh(world)
            }
            return CommandResult(success: true, cost: 0)
        }
        return .fail("Nothing to bulldoze here")
    }

    // MARK: Animals

    private func adopt(_ speciesId: String, _ p: TilePos, _ commit: Bool) -> CommandResult {
        guard let s = SpeciesCatalog.def(speciesId) else { return .fail("Unknown species") }
        let allowed = world.scenario.allowedSpecies
        if !allowed.isEmpty && !allowed.contains(speciesId) {
            return .fail("\(s.name)s aren't available in this scenario")
        }
        guard let t = world.terrain(at: p) else { return .fail("That's outside the zoo") }
        guard let enc = world.enclosure(at: p) else {
            return .fail("Animals can only be placed inside a closed enclosure")
        }
        if t == .water && !s.swims { return .fail("\(s.name)s can't be placed in water") }
        if let o = world.object(at: p), let c = o.def?.category, c != .scenery && c != .enrichment && c != .shelter {
            return .fail("Something is in the way")
        }
        if notEnough(s.cost) { return .fail(Self.notEnoughMoney) }
        if commit {
            let group = world.animals.values.filter { $0.enclosureId == enc.id && $0.speciesId == s.id }
            let males = group.filter { $0.sex == .male }.count
            let females = group.count - males
            let sex: Sex = males < females ? .male : (females < males ? .female : (Bool.random(using: &rng) ? .male : .female))
            let taken = Set(world.animals.values.map(\.name))
            let free = Names.animal.filter { !taken.contains($0) }
            let name = (free.isEmpty ? Names.animal : free).randomElement(using: &rng)!
            let maxYears = max(2.5, min(6, s.lifespanYears * 0.35))
            let ageDays = Double.random(in: 2...maxYears, using: &rng) * 360
            let a = Animal(id: world.makeId(), speciesId: s.id, name: name, sex: sex, ageDays: ageDays, pos: p.center)
            a.enclosureId = enc.id
            world.animals[a.id] = a
            world.finance.record(.animalPurchases, s.cost)
            world.post("\(name) the \(s.name.lowercased()) has arrived at \(enc.name).", kind: .good, subject: .animal(a.id))
            // Point new players at what the animal needs to eat and drink.
            let hasFeeder = enc.tiles.contains { world.object(at: $0)?.defId == s.feederId }
            let hasWater = enc.tiles.contains { t in
                world.terrain(at: t) == .water || world.object(at: t)?.def?.category == .waterTrough
            }
            var needs: [String] = []
            if !hasFeeder, let f = ObjectCatalog.def(s.feederId) { needs.append(f.name.lowercased()) }
            if !hasWater { needs.append("water trough") }
            let tip = "\(enc.name) needs a \(needs.joined(separator: " and a ")) for \(s.name.lowercased())s. Find them under Care."
            if !needs.isEmpty, !world.messages.suffix(4).contains(where: { $0.text == tip }) {
                world.post(tip, kind: .warning, subject: .enclosure(enc.id))
            }
            if let weak = world.weakestFence(of: enc), weak.strength < s.minFenceStrength {
                let warn = "\(s.name)s can break a \(weak.displayName.lowercased()) when unhappy. Rebuild \(enc.name) with \(FenceType.needed(s.minFenceStrength))."
                if !world.messages.suffix(4).contains(where: { $0.text == warn }) {
                    world.post(warn, kind: .warning, subject: .enclosure(enc.id))
                }
            }
        }
        return CommandResult(success: true, cost: s.cost)
    }

    private func sellAnimal(_ id: Int, _ commit: Bool) -> CommandResult {
        guard let a = world.animals[id] else { return .fail("That animal is no longer here") }
        let refund = (a.species?.cost ?? 0) * animalRefundRate
        if commit {
            world.animals[id] = nil
            world.finance.record(.animalSales, refund)
            world.post("\(a.name) went to a new home for \(money(refund)).", kind: .info)
        }
        return CommandResult(success: true, message: "Sold for \(money(refund))", cost: -refund)
    }

    // MARK: Staff

    private func hire(_ role: StaffRole, _ at: TilePos?, _ commit: Bool) -> CommandResult {
        let tile = at ?? world.entranceTile
        guard let t = world.terrain(at: tile) else { return .fail("That's outside the zoo") }
        if t == .water { return .fail("Staff can't stand in water") }
        if let c = world.object(at: tile)?.def?.category, c.isGuestBuilding { return .fail("Something is in the way") }
        if commit {
            let name = Names.person(&rng)
            let s = Staff(id: world.makeId(), name: name, role: role, pos: tile.center)
            world.staff[s.id] = s
            world.post("Hired \(name), \(role.displayName.lowercased()) (\(money(role.salaryPerMonth))/month).",
                       kind: .info, subject: .staff(s.id))
        }
        return CommandResult(success: true, message: "Salary \(money(role.salaryPerMonth)) per month", cost: 0)
    }

    private func fire(_ id: Int, _ commit: Bool) -> CommandResult {
        guard let s = world.staff[id] else { return .fail("That staff member no longer works here") }
        if commit {
            world.staff[id] = nil
            world.post("\(s.name) has left the zoo.", kind: .info)
        }
        return CommandResult(success: true)
    }

    private func assignKeeper(_ staffId: Int, _ ids: [Int], _ commit: Bool) -> CommandResult {
        guard let s = world.staff[staffId] else { return .fail("That staff member no longer works here") }
        guard s.role == .keeper else { return .fail("Only zookeepers can be assigned to enclosures") }
        var seen = Set<Int>()
        let valid = ids.filter { world.enclosures[$0] != nil && seen.insert($0).inserted }
        if !ids.isEmpty && valid.isEmpty { return .fail("That enclosure no longer exists") }
        if commit { s.assignedEnclosures = valid }
        return CommandResult(success: true)
    }

    // MARK: Zoo settings

    private func setAdmission(_ p: Double, _ commit: Bool) -> CommandResult {
        guard p.isFinite else { return .fail("Invalid price") }
        let price = (min(100, max(0, p)) * 100).rounded() / 100
        if commit { world.finance.admissionPrice = price }
        return CommandResult(success: true, message: "Admission \(money(price))")
    }

    private func setObjectPrice(_ id: Int, _ p: Double, _ commit: Bool) -> CommandResult {
        guard let o = world.objects[id], let d = o.def, d.salePrice > 0 else { return .fail("That doesn't sell anything") }
        guard p.isFinite else { return .fail("Invalid price") }
        let price = min(50, max(0, p)).rounded()
        if commit { o.customPrice = price == d.salePrice ? nil : price }
        return CommandResult(success: true, message: "\(d.name) \(money(price))")
    }

    private func rename(_ id: Int, _ name: String, _ commit: Bool) -> CommandResult {
        guard let e = world.enclosures[id] else { return .fail("That enclosure no longer exists") }
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
        if trimmed.isEmpty { return .fail("Names can't be empty") }
        if commit {
            e.name = trimmed
            world.enclosureRevision += 1
        }
        return CommandResult(success: true)
    }
}
