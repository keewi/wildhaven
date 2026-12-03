import XCTest
import WildCore
@testable import WildAudio

final class WildAudioTests: XCTestCase {
    private func assertHealthy(_ buf: [Float], _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(buf.isEmpty, "\(label) empty", file: file, line: line)
        XCTAssertTrue(buf.allSatisfy { $0.isFinite }, "\(label) has non-finite samples", file: file, line: line)
        let peak = DSP.peak(buf)
        XCTAssertLessThan(peak, 1.0, "\(label) clips", file: file, line: line)
        XCTAssertGreaterThan(DSP.rms(buf), 0.005, "\(label) is silent", file: file, line: line)
        XCTAssertLessThan(Double(buf.count) / 44_100, 3, "\(label) too long", file: file, line: line)
    }

    func testEveryFixedCueRendersCleanly() {
        for cue in SoundCue.fixed {
            for v in 0..<cue.variantCount {
                assertHealthy(EffectSynth.render(cue, variant: v), "\(cue) v\(v)")
            }
        }
    }

    func testAnimalCallsIncludingUnknownSpecies() {
        for s in SoundCue.designedSpecies + ["kangaroo", "redPanda", "", "x"] {
            assertHealthy(EffectSynth.render(.animalCall(species: s)), "call \(s)")
        }
        // Fallback calls differ by species and are deterministic.
        let a = EffectSynth.render(.animalCall(species: "kangaroo"))
        XCTAssertEqual(a, EffectSynth.render(.animalCall(species: "kangaroo")))
        XCTAssertNotEqual(a, EffectSynth.render(.animalCall(species: "redPanda")))
    }

    func testOtherSampleRate() {
        assertHealthy(EffectSynth.render(.cash, sampleRate: 48_000), "cash@48k")
    }

    func testBedRendererMusicAndAmbience() {
        let params = BedParams()
        params.set(BedLevels(music: 0.5, night: 0, birds: 0.5, crickets: 0, crowd: 0.5))
        let r = BedRenderer(sampleRate: 44_100, params: params)
        let n = 44_100 * 8
        var l = [Float](repeating: 0, count: n), rr = [Float](repeating: 0, count: n)
        l.withUnsafeMutableBufferPointer { lp in
            rr.withUnsafeMutableBufferPointer { rp in
                var done = 0
                while done < n {
                    let k = min(470, n - done)   // odd block sizes like CoreAudio may use
                    r.render(left: lp.baseAddress! + done, right: rp.baseAddress! + done, frames: k)
                    done += k
                }
            }
        }
        XCTAssertTrue(l.allSatisfy { $0.isFinite } && rr.allSatisfy { $0.isFinite })
        XCTAssertLessThan(max(DSP.peak(l), DSP.peak(rr)), 1.0)
        XCTAssertGreaterThan(DSP.rms(Array(l[(n / 2)...])), 0.003)

        // Switch to night: crickets and the night variant take over without blowing up.
        params.set(BedLevels(music: 0.5, night: 1, birds: 0, crickets: 0.6, crowd: 0))
        var m = [Float](repeating: 0, count: 44_100 * 10)
        m.withUnsafeMutableBufferPointer { r.render(left: $0.baseAddress!, right: nil, frames: $0.count) }
        XCTAssertTrue(m.allSatisfy { $0.isFinite })
        XCTAssertGreaterThan(DSP.rms(Array(m[(m.count / 2)...])), 0.002)
    }

    func testMusicChangesChordsAndStaysInScale() {
        var g = MusicGenerator(style: .day, sampleRate: 22_050, seed: 7)
        let n = 22_050 * 60
        let l = UnsafeMutablePointer<Float>.allocate(capacity: 1024); defer { l.deallocate() }
        let r = UnsafeMutablePointer<Float>.allocate(capacity: 1024); defer { r.deallocate() }
        let sl = UnsafeMutablePointer<Float>.allocate(capacity: 1024); defer { sl.deallocate() }
        let sr = UnsafeMutablePointer<Float>.allocate(capacity: 1024); defer { sr.deallocate() }
        var done = 0
        while done < n {
            l.update(repeating: 0, count: 1024); r.update(repeating: 0, count: 1024)
            g.render(l, r, frames: 1024, gain: 1, scratchL: sl, scratchR: sr)
            for i in 0..<1024 { XCTAssertTrue(l[i].isFinite && abs(l[i]) < 4) }
            done += 1024
        }
        // 70 bpm, 2 bars per chord: about 6.9 s per chord.
        XCTAssertGreaterThanOrEqual(g.chordsPlayed, 8)
        // Day and night share one pitch set so the crossfade never clashes.
        let dayPCs = Set(MusicStyle.day.scale.map { ($0 + MusicStyle.day.tonicMidi) % 12 })
        let nightPCs = Set(MusicStyle.night.scale.map { ($0 + MusicStyle.night.tonicMidi) % 12 })
        XCTAssertEqual(dayPCs, nightPCs)
    }

    func testRateLimiter() {
        var rl = RateLimiter(globalPerSecond: 3)
        XCTAssertTrue(rl.allow("a", minInterval: 1, now: 0))
        XCTAssertFalse(rl.allow("a", minInterval: 1, now: 0.5))
        XCTAssertTrue(rl.allow("a", minInterval: 1, now: 1.0))
        XCTAssertTrue(rl.allow("b", minInterval: 0, now: 1.0))
        XCTAssertTrue(rl.allow("c", minInterval: 0, now: 1.0))
        XCTAssertFalse(rl.allow("d", minInterval: 0, now: 1.1), "global cap")
        XCTAssertTrue(rl.allow("d", minInterval: 0, now: 2.05))
    }

    private func makeWorld() -> GameWorld {
        var sc = ScenarioCatalog.def("sandbox")!
        sc.mapWidth = 12
        sc.mapHeight = 12
        return GameWorld(scenario: sc)
    }

    func testDirectorIsSilentAndRateLimited() {
        let defaults = UserDefaults(suiteName: "wildaudio.test.\(UUID().uuidString)")!
        let out = SilentAudioOutput()
        var now = 100.0
        let d = AudioDirector(output: out, defaults: defaults, clock: { now })
        for _ in 0..<50 { d.play(.uiClick) }
        XCTAssertEqual(out.played.count, 1)
        now += 1
        d.play(.uiClick)
        d.play(.error)
        XCTAssertEqual(out.played.count, 3)
        d.isMuted = true
        now += 1
        d.play(.place)
        XCTAssertEqual(out.played.count, 3)
        XCTAssertTrue(out.isMuted)
    }

    func testVolumesPersist() {
        let name = "wildaudio.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        let d = AudioDirector(output: SilentAudioOutput(), defaults: defaults)
        XCTAssertEqual(d.musicVolume, 0.5)
        d.musicVolume = 1.7
        d.effectsVolume = 0.25
        d.isMuted = true
        XCTAssertEqual(d.musicVolume, 1)
        let d2 = AudioDirector(output: SilentAudioOutput(), defaults: defaults)
        XCTAssertEqual(d2.musicVolume, 1)
        XCTAssertEqual(d2.effectsVolume, 0.25)
        XCTAssertTrue(d2.isMuted)
        XCTAssertEqual(defaults.double(forKey: "audio.effectsVolume"), 0.25)
        UserDefaults().removePersistentDomain(forName: name)
    }

    func testSharedIsSilentUnderTests() {
        XCTAssertTrue(AudioDirector.shared.output is SilentAudioOutput)
    }

    func testMessageMapping() {
        let w = makeWorld()
        func msg(_ text: String, _ kind: GameMessage.Kind) -> GameMessage {
            w.post(text, kind: kind)
            return w.messages.last!
        }
        XCTAssertEqual(WorldObserver.cue(for: msg("Zuri the zebra had a baby! Say hello to little Pip.", .good)), .babyBorn)
        XCTAssertEqual(WorldObserver.cue(for: msg("Tembo the elephant has arrived at Enclosure 1.", .good)), .animalAdopted)
        XCTAssertEqual(WorldObserver.cue(for: msg("Leo the lion has escaped! Send a keeper.", .bad)), .escapeAlert)
        XCTAssertEqual(WorldObserver.cue(for: msg("Fence broke", .bad)), .message(.bad))
        XCTAssertEqual(WorldObserver.cue(for: msg("Hello", .warning)), .message(.warning))
    }

    func testObserverPingsCallsChimesAndAmbience() {
        let w = makeWorld()
        w.post("Old message", kind: .info)
        let obs = WorldObserver(seed: 1)
        obs.reset(world: w, now: 0)

        // Old messages are ignored; several new ones produce a single, most important ping.
        var r = obs.poll(world: w, paused: false, now: 0.25)
        XCTAssertTrue(r.cues.isEmpty)
        w.post("Something nice", kind: .good)
        w.post("Leo the lion has escaped!", kind: .bad)
        r = obs.poll(world: w, paused: false, now: 0.5)
        XCTAssertEqual(r.cues, [.escapeAlert])

        // Income chimes, but not more often than every 12 s.
        var chimes = 0
        for i in 0..<240 {
            w.finance.record(.admissions, 15)
            chimes += obs.poll(world: w, paused: false, now: 4 + Double(i) * 0.25).cues.filter { $0 == .cash }.count
        }
        XCTAssertGreaterThanOrEqual(chimes, 2)
        XCTAssertLessThanOrEqual(chimes, 6)   // 60 s window

        // Animal calls from awake animals, spaced 8-20 s apart.
        let a = Animal(id: w.makeId(), speciesId: "okapi", name: "Oki", sex: .female, ageDays: 900, pos: Vec2(3, 3))
        w.animals[a.id] = a
        w.clock.day = 0.5   // noon
        var calls: [Double] = []
        for i in 0..<1200 {
            let t = 100 + Double(i) * 0.25
            if obs.poll(world: w, paused: false, now: t).cues.contains(.animalCall(species: "okapi")) { calls.append(t) }
        }
        XCTAssertGreaterThanOrEqual(calls.count, 10)
        for (x, y) in zip(calls, calls.dropFirst()) { XCTAssertGreaterThanOrEqual(y - x, 8 - 0.01) }

        // Paused: no calls; ambience lower but present.
        var pausedCues: [SoundCue] = []
        var pausedBeds = BedLevels()
        for i in 0..<200 {
            let p = obs.poll(world: w, paused: true, now: 500 + Double(i) * 0.25)
            pausedCues += p.cues
            pausedBeds = p.beds
        }
        XCTAssertFalse(pausedCues.contains { if case .animalCall = $0 { return true }; return false })
        let day = obs.poll(world: w, paused: false, now: 600).beds
        XCTAssertGreaterThan(day.birds, pausedBeds.birds)
        XCTAssertGreaterThan(pausedBeds.birds, 0)
        XCTAssertEqual(day.night, 0)
        XCTAssertEqual(day.crowd, 0)

        // Night: crickets instead of birds.
        w.clock.day = 1.95
        let night = obs.poll(world: w, paused: false, now: 601).beds
        XCTAssertEqual(night.night, 1)
        XCTAssertEqual(night.birds, 0)
        XCTAssertGreaterThan(night.crickets, 0)
    }

    func testCrowdFollowsGuestCount() {
        let w = makeWorld()
        let obs = WorldObserver()
        obs.reset(world: w, now: 0)
        var last: Float = 0
        for count in [5, 40, 150] {
            while w.guests.count < count {
                let g = Guest(id: w.makeId(), name: "G", look: 0, pos: Vec2(1, 1), cash: 20)
                w.guests[g.id] = g
            }
            let crowd = obs.poll(world: w, paused: false, now: Double(count)).beds.crowd
            XCTAssertGreaterThan(crowd, last)
            XCTAssertLessThanOrEqual(crowd, 1)
            last = crowd
        }
    }

    func testDirectorAttachDrivesBedsAndDetachFades() {
        let out = SilentAudioOutput()
        var now = 0.0
        let defaults = UserDefaults(suiteName: "wildaudio.test.\(UUID().uuidString)")!
        let d = AudioDirector(output: out, defaults: defaults, clock: { now })
        let w = makeWorld()
        w.clock.day = 0.5
        let engine = GameEngine(world: w)
        d.attach(engine: engine)
        XCTAssertTrue(out.isRunning)
        XCTAssertGreaterThan(out.beds.music, 0)
        XCTAssertGreaterThan(out.beds.birds, 0)
        now = 1
        w.post("Pip the penguin had a baby!", kind: .good)
        d.poll()
        XCTAssertTrue(out.played.contains { ($0.key.base as? AudioDirector.EffectKey)?.cue == .babyBorn })
        d.detach()
        XCTAssertEqual(out.beds.birds, 0)
        XCTAssertGreaterThan(out.beds.music, 0)
    }
}
