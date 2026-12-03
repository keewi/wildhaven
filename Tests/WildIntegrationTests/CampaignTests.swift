import XCTest
import WildAnimals
import WildCore
import WildPeople
@testable import WildSim

/// Goals stay done once met, held goals must hold, rewards pay out, bonus goals and par time set the medal,
/// and the campaign unlocks in order.
final class CampaignTests: XCTestCase {
    private func world(_ goals: [ScenarioGoal], bonus: [ScenarioGoal] = [], gold: [ScenarioGoal] = []) -> GameWorld {
        var def = ScenarioCatalog.def("firstSteps")!
        def.goals = goals
        def.bonusGoals = bonus
        def.goldGoals = gold
        def.deadlineDays = 360
        return ScenarioFactory.make(def, seed: 4)
    }

    private func day(_ w: GameWorld, _ d: Double) { w.clock.day = d; GoalsSystem.check(w) }

    func testGoalsStayDoneAndPayRewards() {
        let w = world([ScenarioGoal(.cash, 30_000, reward: 2_000), ScenarioGoal(.totalVisitors, 10)])
        w.finance.cash = 31_000
        day(w, 1)
        XCTAssertNotNil(w.progress.done[0])
        XCTAssertEqual(w.finance.cash, 33_000, accuracy: 0.01, "the donor reward arrives")
        XCTAssertTrue(w.messages.contains { $0.text.contains("Goal complete") && $0.text.contains("$2,000") })
        w.finance.cash = 5_000          // dropping below later doesn't undo it
        w.totalVisitors = 12
        day(w, 2)
        XCTAssertTrue(w.goalsMet)
        XCTAssertEqual(w.progress.medal, .bronze)
    }

    /// Between days, plain goals (main and bonus) tick off at once; held goals only count on the daily check.
    func testQuickCheckBetweenDays() {
        let w = world([ScenarioGoal(.totalVisitors, 10), ScenarioGoal(.cash, 1, hold: 2)],
                      bonus: [ScenarioGoal(.totalVisitors, 20)])
        w.totalVisitors = 25
        w.clock.day = 1.4
        GoalsSystem.check(w, newDay: false)
        XCTAssertNotNil(w.progress.done[0])
        XCTAssertNotNil(w.progress.bonusDone[0])
        XCTAssertNil(w.progress.held[1], "held goals wait for the daily check")
        XCTAssertFalse(w.goalsMet)
        day(w, 2); day(w, 3)
        XCTAssertTrue(w.goalsMet)
        XCTAssertEqual(w.progress.medal, .silver)
    }

    func testHeldGoalRestartsWhenItSlips() {
        let w = world([ScenarioGoal(.totalVisitors, 10, hold: 3)])
        w.totalVisitors = 10
        day(w, 1); day(w, 2)
        XCTAssertEqual(w.progress.held[0], 2)
        w.totalVisitors = 5
        day(w, 3)
        XCTAssertEqual(w.progress.held[0], 0, "slipping restarts the count")
        w.totalVisitors = 10
        day(w, 4); day(w, 5)
        XCTAssertFalse(w.goalsMet)
        day(w, 6)
        XCTAssertTrue(w.goalsMet)
    }

    func testMedals() {
        // Every tier done at once: gold straight away.
        let g = world([ScenarioGoal(.totalVisitors, 10)], bonus: [ScenarioGoal(.babiesBorn, 1)], gold: [ScenarioGoal(.cash, 1)])
        g.progress.babiesBorn = 1; g.totalVisitors = 10
        day(g, 50)
        XCTAssertEqual(g.progress.medal, .gold)
        XCTAssertTrue(g.messages.contains { $0.text.hasPrefix("Gold goal complete") })
        // Bronze at the win, then silver, then gold as each tier lands (no date involved).
        let s = world([ScenarioGoal(.totalVisitors, 10)], bonus: [ScenarioGoal(.babiesBorn, 1)],
                      gold: [ScenarioGoal(.totalVisitors, 50)])
        s.totalVisitors = 10
        day(s, 50)
        XCTAssertEqual(s.progress.medal, .bronze)
        s.progress.babiesBorn = 1
        day(s, 150)
        XCTAssertEqual(s.progress.medal, .silver)
        XCTAssertTrue(s.messages.contains { $0.text.contains("medal is now silver") })
        s.totalVisitors = 60
        day(s, 300)
        XCTAssertEqual(s.progress.medal, .gold, "gold comes from its own goals, however late")
        // Gold goals done before silver: still silver-gated.
        let x = world([ScenarioGoal(.totalVisitors, 10)], bonus: [ScenarioGoal(.babiesBorn, 1)],
                      gold: [ScenarioGoal(.totalVisitors, 20)])
        x.totalVisitors = 30
        day(x, 10)
        XCTAssertNotNil(x.progress.goldDone[0])
        XCTAssertEqual(x.progress.medal, .bronze)
        x.progress.babiesBorn = 1
        day(x, 11)
        XCTAssertEqual(x.progress.medal, .gold)
    }

    /// A gold medal won under the old "finish by a date" rule keeps its gold goals ticked.
    func testOldGoldKeepsGoldGoals() throws {
        var old = ScenarioCatalog.def("firstSteps")!
        old.goldGoals = nil
        let w = ScenarioFactory.make(old, seed: 2)
        w.goalsMet = true
        w.progress.medal = .gold
        let back = try JSONDecoder().decode(GameWorld.self, from: JSONEncoder().encode(w))
        XCTAssertEqual(back.scenario.gold.count, ScenarioCatalog.def("firstSteps")!.gold.count)
        XCTAssertTrue(back.tierComplete(.gold))
        XCTAssertEqual(back.progress.medal, .gold)
    }

    func testNewGoalKindsMeasure() {
        let w = world([ScenarioGoal(.standSales, 100)])
        w.finance.record(.concessions, 120)
        XCTAssertEqual(w.goalValue(.standSales), 120, accuracy: 0.01)
        w.finance.history.append(MonthSummary(monthIndex: 0, ledger: [.admissions: 900, .salaries: 400], endingCash: 1, rating: 50, guests: 1))
        XCTAssertEqual(w.goalValue(.monthlyProfit), 500, accuracy: 0.01)
        XCTAssertEqual(ScenarioGoal(.babiesBorn, 1).description, "Welcome a baby animal")
        XCTAssertEqual(ScenarioGoal(.animalHappiness, 80, hold: 10).description, "Keep average animal happiness at 80% for 10 days")
    }

    func testOldSavesPickUpCampaignInfo() throws {
        var old = ScenarioCatalog.def("savannaDreams")!
        old.campaignStep = nil; old.bonusGoals = nil; old.goldGoals = nil
        let w = ScenarioFactory.make(old, seed: 2)
        w.goalsMet = true
        let data = try JSONEncoder().encode(w)
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        json.removeValue(forKey: "progress")
        let back = try JSONDecoder().decode(GameWorld.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(back.scenario.campaignStep, 2)
        XCTAssertFalse(back.scenario.bonus.isEmpty)
        XCTAssertEqual(back.progress.medal, .bronze, "an old win counts as bronze")
    }

    func testCampaignUnlocksInOrder() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("campaign-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = CampaignStore(url: url)
        let c = ScenarioCatalog.campaign
        XCTAssertTrue(store.isUnlocked(c[0]))
        XCTAssertFalse(store.isUnlocked(c[1]))
        XCTAssertTrue(store.isUnlocked(ScenarioCatalog.def("sandbox")!))
        let w = ScenarioFactory.make(c[0], seed: 1)
        w.progress.medal = .bronze
        XCTAssertTrue(store.record(w))
        XCTAssertTrue(store.isUnlocked(c[1]))
        XCTAssertFalse(store.isUnlocked(c[2]))
        XCTAssertEqual(store.nextUp?.id, c[1].id)
        w.progress.medal = .gold
        XCTAssertTrue(store.record(w), "a better medal replaces the old one")
        XCTAssertFalse(store.record(w))
        store.markStarted(c[4].id)
        XCTAssertTrue(store.isUnlocked(c[4]), "a scenario you've started stays open")
        let reread = CampaignStore(url: url)
        XCTAssertEqual(reread.medal(c[0].id), .gold)
        reread.setUnlockAll(true)
        XCTAssertTrue(reread.isUnlocked(c[6]))
    }

    func testEveryCampaignScenarioBuilds() {
        for s in ScenarioCatalog.campaign {
            let w = ScenarioFactory.make(s, seed: 9)
            XCTAssertEqual(w.width, s.mapWidth, s.id)
            XCTAssertFalse(s.silver.isEmpty, s.id)
            XCTAssertFalse(s.gold.isEmpty, s.id)
        }
    }
}
