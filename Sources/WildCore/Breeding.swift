import Foundation

/// The breeding rules, shared by the animal simulation and the info panel so they always agree.
public enum Breeding {
    /// A female must be happier than this to conceive.
    public static let minHappiness = 0.75
    /// Chance per daily check once everything is in place.
    public static let dailyChance = 0.06

    /// Age (in days) at which an animal can breed: 8% of its lifespan, between 1 and 3 years.
    public static func maturityDays(_ sp: SpeciesDef) -> Double { min(3, max(1, sp.lifespanYears * 0.08)) * 360 }

    public struct Condition: Sendable, Hashable {
        public var met: Bool
        public var text: String
        public var detail: String
    }

    public struct Report: Sendable {
        /// One line: "Expecting a baby", "Ready: a baby could come any day", "Not yet: needs a mate".
        public var headline: String
        public var ready: Bool
        public var expecting: Bool
        public var conditions: [Condition]
    }

    /// Whether `a` can have (or father) a baby where it lives now, and what's in the way.
    public static func report(_ a: Animal, in w: GameWorld) -> Report? {
        guard let sp = a.species else { return nil }
        if let p = a.pregnancyDays {
            return Report(headline: "Expecting a baby in \(days(p))", ready: false, expecting: true, conditions: [])
        }
        let mature = maturityDays(sp)
        let enc = a.enclosureId.flatMap { w.enclosures[$0] }
        let group = enc.map { e in w.animals.values.filter { $0.speciesId == sp.id && $0.enclosureId == e.id } } ?? []
        let partnerSex: Sex = a.sex == .female ? .male : .female
        let partner = group.first { $0.id != a.id && $0.sex == partnerSex && $0.ageDays >= mature && $0.state != .escaped }

        var c: [Condition] = []
        c.append(a.ageDays >= mature
                 ? Condition(met: true, text: "Grown up", detail: years(mature) + "+")
                 : Condition(met: false, text: "Too young", detail: "grown up in \(days(mature - a.ageDays))"))
        if a.state == .escaped {
            c.append(Condition(met: false, text: "Escaped", detail: "catch it first"))
        }
        if let p = partner {
            c.append(Condition(met: true, text: a.sex == .female ? "Has a mate" : "Has a grown female", detail: p.name))
        } else {
            let young = group.contains { $0.id != a.id && $0.sex == partnerSex }
            c.append(Condition(met: false, text: a.sex == .female ? "Needs a grown male" : "Needs a grown female",
                               detail: young ? "not grown up yet" : enc == nil ? "no enclosure" : "none here"))
        }
        if a.sex == .female {
            let h = Int((a.happiness * 100).rounded(.down))
            c.append(a.happiness > minHappiness
                     ? Condition(met: true, text: "Happy enough", detail: "\(h)%")
                     : Condition(met: false, text: "Needs over \(Int(minHappiness * 100))% happiness", detail: "now \(h)%"))
            if let rest = a.breedRestDays, rest > 0 {
                c.append(Condition(met: false, text: "Resting after a birth", detail: days(rest) + " left"))
            }
        }
        if let e = enc {
            let n = max(1, group.count)
            let need = sp.tilesPerAnimal * (n + 1)
            if n >= sp.groupMax {
                c.append(Condition(met: false, text: "Group is full", detail: "max \(sp.groupMax)"))
            } else if e.tiles.count < need {
                c.append(Condition(met: false, text: "Needs room for a baby", detail: "\(need - e.tiles.count) more tiles"))
            } else {
                c.append(Condition(met: true, text: "Room for a baby", detail: "\(e.tiles.count) of \(need) tiles"))
            }
        }

        let ready = c.allSatisfy(\.met)
        let headline: String
        if ready {
            headline = a.sex == .female ? "Ready: a baby could come any day" : "Ready to father a baby"
        } else {
            headline = "Not yet: " + (c.first { !$0.met }?.text.lowercased() ?? "")
        }
        return Report(headline: headline, ready: ready, expecting: false, conditions: c)
    }

    private static func days(_ d: Double) -> String {
        let n = max(1, Int(d.rounded(.up)))
        return n == 1 ? "1 day" : "\(n) days"
    }

    private static func years(_ d: Double) -> String {
        let y = d / 360
        return y == y.rounded() ? "\(Int(y)) yr\(y == 1 ? "" : "s")" : String(format: "%.1f yrs", y)
    }
}
