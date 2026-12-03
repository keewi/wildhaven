import Foundation
import WildCore

// MARK: - Clock and monthly accounts

/// Advances the calendar and closes the books at every month rollover.
final class ClockSystem: GameSystem {
    func update(world: GameWorld, ctx: TickContext) {
        let before = world.clock.monthIndex
        world.clock.day += ctx.dtDays
        let after = world.clock.monthIndex
        if after > before {
            for m in before..<after { MonthEnd.close(world, monthIndex: m) }
        }
    }
}

enum MonthEnd {
    /// Mirror of `MonthSummary`'s stored properties. WildCore's `MonthSummary` has no public initializer,
    /// so we build one by round-tripping through Codable (same keys, same value types).
    private struct SummaryFields: Codable {
        var monthIndex: Int
        var ledger: [LedgerCategory: Double]
        var endingCash: Double
        var rating: Double
        var guests: Int
    }

    static func makeSummary(monthIndex: Int, ledger: [LedgerCategory: Double], endingCash: Double,
                            rating: Double, guests: Int) -> MonthSummary? {
        let fields = SummaryFields(monthIndex: monthIndex, ledger: ledger, endingCash: endingCash, rating: rating, guests: guests)
        guard let data = try? JSONEncoder().encode(fields) else { return nil }
        return try? JSONDecoder().decode(MonthSummary.self, from: data)
    }

    static func monthlySalaries(_ w: GameWorld) -> Double { w.staff.values.reduce(0) { $0 + $1.role.salaryPerMonth } }
    static func monthlyUpkeep(_ w: GameWorld) -> Double { w.objects.values.reduce(0) { $0 + ($1.def?.upkeepPerMonth ?? 0) } }
    static func monthlyFood(_ w: GameWorld) -> Double { w.animals.values.reduce(0) { $0 + ($1.species?.foodCostPerMonth ?? 0) } }

    /// Charges running costs for the month that just ended, archives the ledger and posts a summary.
    static func close(_ w: GameWorld, monthIndex: Int) {
        let f = w.finance
        let salaries = monthlySalaries(w), upkeep = monthlyUpkeep(w), food = monthlyFood(w)
        if salaries > 0 { f.record(.salaries, salaries) }
        if upkeep > 0 { f.record(.upkeep, upkeep) }
        if food > 0 { f.record(.animalFood, food) }

        let previousVisitors = f.history.reduce(0) { $0 + $1.guests }
        let visitors = max(0, w.totalVisitors - previousVisitors)
        let income = f.monthIncome, expenses = f.monthExpenses
        if let summary = makeSummary(monthIndex: monthIndex, ledger: f.thisMonth, endingCash: f.cash,
                                     rating: w.zooRating, guests: visitors) {
            f.history.append(summary)
        }
        f.thisMonth = [:]
        for o in w.objects.values {
            o.salesThisMonth = 0
            o.revenueThisMonth = 0
        }

        let name = ZooClock.monthNames[monthIndex % 12]
        let profit = income - expenses
        var text = "\(name) report: income \(money(income)), expenses \(money(expenses)), "
            + (profit >= 0 ? "profit \(money(profit))." : "loss \(money(-profit)).")
            + " \(visitors) visitor\(visitors == 1 ? "" : "s")."
        var kind: GameMessage.Kind = profit >= 0 ? .good : .warning
        if f.cash < 0 {
            text += " The zoo is in debt!"
            kind = .bad
        }
        w.post(text, kind: kind)
    }
}

// MARK: - Fences

/// Fences wear out over time. Posts a warning when sections break.
final class FenceDecaySystem: GameSystem {
    private var pendingDays = 0.0
    /// Apply decay in small batches rather than touching every fence every frame.
    static let batchDays = 0.05

    func update(world: GameWorld, ctx: TickContext) {
        pendingDays += ctx.dtDays
        guard pendingDays >= Self.batchDays else { return }
        let days = pendingDays
        pendingDays = 0
        Self.decay(world, days: days)
    }

    static func decay(_ world: GameWorld, days: Double) {
        var broke: [EdgeKey] = []
        var worn: [EdgeKey] = []
        for (e, f) in world.fences where !f.isBroken {
            let h = f.health - f.type.decayPerDay * days
            world.setFenceHealth(h, at: e)
            if h <= 0 { broke.append(e) }
            else if h <= wornLevel { worn.append(e) }
        }
        warnWorn(world, worn)
        guard !broke.isEmpty else { return }
        broke.sort { ($0.y, $0.x, $0.side.rawValue) < ($1.y, $1.x, $1.side.rawValue) }
        let names = Set(broke.compactMap { e -> String? in
            let (a, b) = e.tiles
            return (world.enclosure(at: a) ?? world.enclosure(at: b))?.name
        }).sorted()
        let what = broke.count == 1 ? "A fence section has broken" : "\(broke.count) fence sections have broken"
        let place = names.isEmpty ? "" : " at " + names.joined(separator: ", ")
        let hint = world.staff.values.contains { $0.role == .maintenance } ? "" : " Hire a maintenance worker to repair fences."
        world.post("\(what)\(place)! Animals could escape.\(hint)", kind: .bad, subject: .fence(broke[0]))
    }

    /// Health at which an enclosure fence counts as worn (well before it breaks).
    static let wornLevel = 0.35

    /// An early heads-up, once per enclosure, when its fence is wearing thin and nobody can repair it.
    static func warnWorn(_ world: GameWorld, _ worn: [EdgeKey]) {
        guard !worn.isEmpty, !world.staff.values.contains(where: { $0.role == .maintenance }) else { return }
        var seen = Set<Int>()
        for e in worn.sorted(by: { ($0.y, $0.x, $0.side.rawValue) < ($1.y, $1.x, $1.side.rawValue) }) {
            let (a, b) = e.tiles
            guard let enc = world.enclosure(at: a) ?? world.enclosure(at: b), seen.insert(enc.id).inserted else { continue }
            let text = "The fence around \(enc.name) is wearing out. Hire a maintenance worker before it breaks."
            if world.messages.suffix(30).contains(where: { $0.text == text }) { continue }
            world.post(text, kind: .warning, subject: .fence(e))
        }
    }
}

// MARK: - Zoo rating

/// Zoo rating: 40% animal happiness, 30% guest happiness, 15% cleanliness, 15% variety and amenities.
/// The displayed rating eases toward the target so it never jumps.
final class RatingSystem: GameSystem {
    private var target: Double?
    private var sinceTarget = 0.0
    /// Days for the rating to close ~63% of the gap to its target.
    static let easeDays = 2.0

    func update(world: GameWorld, ctx: TickContext) {
        sinceTarget += ctx.dtDays
        if target == nil || sinceTarget >= 0.1 {
            target = Self.target(world)
            sinceTarget = 0
        }
        let k = 1 - exp(-ctx.dtDays / Self.easeDays)
        world.zooRating = max(0, min(100, world.zooRating + (target! - world.zooRating) * k))
    }

    static func target(_ w: GameWorld) -> Double {
        let animalCount = w.animals.count
        let animalScore = w.averageAnimalHappiness

        let guests = w.activeGuests
        let guestScore = guests.isEmpty ? 0.6 : guests.reduce(0) { $0 + $1.happiness } / Double(guests.count)

        var trash = 0, dung = 0
        for l in w.litter.values {
            if l.kind == .trash { trash += 1 } else { dung += 1 }
        }
        let dirt = Double(trash) / Double(guests.count + 10) * 1.5 + Double(dung) / Double(animalCount + 2) * 0.4
        let cleanliness = max(0, 1 - dirt)

        let species = min(1, Double(w.exhibitedSpecies.count) / 5)
        var amenities = 0.0
        if !w.objects(in: .foodStand).isEmpty { amenities += 1.0 / 3 }
        if !w.objects(in: .drinkStand).isEmpty { amenities += 1.0 / 3 }
        if !w.objects(in: .restroom).isEmpty { amenities += 1.0 / 3 }
        let variety = 0.6 * species + 0.4 * amenities

        let score = 0.40 * animalScore + 0.30 * guestScore + 0.15 * cleanliness + 0.15 * variety
        return max(0, min(100, score * 100))
    }
}

// MARK: - Goals

/// Checks scenario goals once per game day.
final class GoalsSystem: GameSystem {
    private var lastCheckedDay = -1
    private var lastQuickCheck = -1.0
    /// Consecutive months ending with negative cash that fail a scenario.
    static let debtMonthsToFail = 3
    /// How often (in game days) plain goals are checked between the daily checks, so they tick off promptly.
    static let quickCheckDays = 0.02

    func update(world: GameWorld, ctx: TickContext) {
        let today = Int(world.clock.day)
        if today != lastCheckedDay {
            lastCheckedDay = today
            lastQuickCheck = world.clock.day
            Self.check(world)
        } else if world.clock.day - lastQuickCheck >= Self.quickCheckDays {
            lastQuickCheck = world.clock.day
            Self.check(world, newDay: false)
        }
    }

    static func value(_ kind: ScenarioGoal.Kind, in w: GameWorld) -> Double { w.goalValue(kind) }

    static func isMet(_ g: ScenarioGoal, in w: GameWorld) -> Bool { value(g.kind, in: w) >= g.target }

    /// Number of most recent consecutive months that ended in debt.
    static func debtMonths(_ w: GameWorld) -> Int {
        var n = 0
        for m in w.finance.history.reversed() {
            guard m.endingCash < 0 else { break }
            n += 1
        }
        return n
    }

    /// `newDay` is false for the quick checks between days: plain goals can complete, while goals that must
    /// hold for N days only count (or restart) once a day, and debt and the deadline wait for the daily check.
    static func check(_ w: GameWorld, newDay: Bool = true) {
        let s = w.scenario
        guard !s.goals.isEmpty, !w.scenarioFailed else { return }
        // Nothing counts on opening day, while the starting rating and numbers settle.
        guard w.clock.day >= 1 else { return }
        let deadlinePassed = s.deadlineDays.map { w.clock.day >= $0 } ?? false

        // Silver and gold goals keep counting after the main goals are done, until the deadline, so the medal can improve.
        if !deadlinePassed {
            for tier in [GoalTier.silver, .gold] {
                for (i, g) in s.goals(tier).enumerated() where w.progress.done(tier)[i] == nil {
                    var held = w.progress.held(tier)[i]
                    let complete = advance(g, held: &held, newDay: newDay, in: w)
                    w.progress.setHeld(tier, i, held)
                    if complete {
                        w.progress.setDone(tier, i, w.clock.day)
                        w.post("\(tier.name) goal complete: \(g.description).", kind: .good)
                        if w.goalsMet, let m = w.medalIfWonNow(), m > (w.progress.medal ?? .bronze) {
                            w.progress.medal = m
                            w.post("Your \(s.name) medal is now \(m.name.lowercased())!", kind: .good)
                        }
                    }
                }
            }
        }
        guard !w.goalsMet else { return }

        for (i, g) in s.goals.enumerated() where w.progress.done[i] == nil {
            var held = w.progress.held[i]
            let complete = advance(g, held: &held, newDay: newDay, in: w)
            w.progress.held[i] = held
            if complete {
                w.progress.done[i] = w.clock.day
                var text = "Goal complete: \(g.description)."
                if let r = g.reward, r > 0 {
                    w.finance.record(.donations, r)   // also adds it to the cash
                    text += " A proud donor sent $\(Int(r).formatted()) to celebrate."
                }
                w.post(text, kind: .good)
            }
        }
        if s.goals.indices.allSatisfy({ w.progress.done[$0] != nil }) {
            w.goalsMet = true
            w.progress.wonDay = w.clock.day
            let medal = w.medalIfWonNow() ?? .bronze
            w.progress.medal = medal
            var text = "Congratulations! You completed \(s.name) and earned a \(medal.name.lowercased()) medal."
            if medal == .bronze, !s.silver.isEmpty {
                text += " Finish the silver goals to raise it."
            } else if medal == .silver, !s.gold.isEmpty {
                text += " Finish the gold goals to raise it."
            }
            w.post(text, kind: .good)
            return
        }
        guard newDay else { return }
        let debt = debtMonths(w)
        if debt > 0 && debt < debtMonthsToFail {
            let left = debtMonthsToFail - debt
            let text = "The zoo ended \(debt == 1 ? "a month" : "\(debt) months in a row") in debt. Get back above $0 within \(left == 1 ? "a month" : "\(left) months") or the scenario fails."
            if !w.messages.contains(where: { $0.text == text }) { w.post(text, kind: .bad) }
        }
        if debt >= debtMonthsToFail {
            w.scenarioFailed = true
            w.post("The zoo has been in debt for \(debtMonthsToFail) months. Scenario failed.", kind: .bad)
            return
        }
        if deadlinePassed {
            w.scenarioFailed = true
            w.post("Time's up! Not every goal for \(s.name) was met. Scenario failed.", kind: .bad)
        }
    }

    /// One daily step for a goal. Goals that must hold count up while met and restart when they slip.
    /// Returns true when the goal is complete.
    static func advance(_ g: ScenarioGoal, held: inout Double?, newDay: Bool = true, in w: GameWorld) -> Bool {
        let need = g.holdDays ?? 0
        if need > 0 && !newDay { return false }
        guard isMet(g, in: w) else {
            if (held ?? 0) > 0 { held = 0 }
            return false
        }
        guard need > 0 else { return true }
        held = (held ?? 0) + 1
        return (held ?? 0) >= need
    }
}
