import Foundation

/// Parameters for one variant of the generative score.
///
/// The music is an original composition defined by rules rather than notes: chords walk a weighted
/// Markov chain over diatonic degrees, every chord lasts two bars, a short melodic motif is invented per
/// section and varied when it repeats, and sections occasionally drop the melody to let the pads breathe.
/// Day and night share one pitch set (F major / D natural minor) so the crossfade never clashes.
public struct MusicStyle: Sendable {
    public var tonicMidi: Int
    /// Seven semitone offsets from the tonic.
    public var scale: [Int]
    public var bpm: Double
    /// degree -> [(next degree, weight)]
    public var transitions: [Int: [(Int, Double)]]
    /// Probability of a melody note on a strong eighth (weaker slots scale down from this).
    public var melodyDensity: Double
    /// Melody range in scale degrees relative to the tonic.
    public var melodyRange: ClosedRange<Int>
    public var pluckDecay: Double
    public var bellMelody: Bool
    public var sparkleChance: Double
    public var padLevel: Double
    public var melodyLevel: Double
    public var bassLevel: Double
    public var padBrightness: Double
    public var cutoff: Double
    public var restSectionChance: Double

    public static let day = MusicStyle(
        tonicMidi: 65, scale: [0, 2, 4, 5, 7, 9, 11], bpm: 70,
        transitions: [
            0: [(3, 3), (5, 2), (1, 2), (4, 1.5), (2, 0.5)],
            1: [(4, 3), (3, 1), (0, 1)],
            2: [(5, 2), (3, 2)],
            3: [(0, 2.5), (4, 2), (1, 1), (5, 1)],
            4: [(0, 3), (5, 2), (3, 1)],
            5: [(3, 3), (1, 2), (2, 1), (4, 1)],
        ],
        melodyDensity: 0.55, melodyRange: 2...11, pluckDecay: 0.42, bellMelody: false,
        sparkleChance: 0.04, padLevel: 0.16, melodyLevel: 0.3, bassLevel: 0.22,
        padBrightness: 0.12, cutoff: 2600, restSectionChance: 0.18)

    public static let night = MusicStyle(
        tonicMidi: 62, scale: [0, 2, 3, 5, 7, 8, 10], bpm: 58,
        transitions: [
            0: [(5, 3), (3, 2), (6, 2), (2, 1)],
            2: [(5, 2), (6, 2), (3, 1)],
            3: [(0, 3), (5, 1), (4, 1)],
            4: [(0, 2), (5, 2)],
            5: [(6, 2), (2, 2), (3, 1), (0, 1)],
            6: [(0, 3), (2, 2)],
        ],
        melodyDensity: 0.32, melodyRange: 4...13, pluckDecay: 0.7, bellMelody: true,
        sparkleChance: 0.1, padLevel: 0.18, melodyLevel: 0.22, bassLevel: 0.2,
        padBrightness: 0.03, cutoff: 1500, restSectionChance: 0.3)
}

/// Streams one variant of the score. Lives on the audio render thread; never allocates after init
/// (the voice pool has a fixed capacity).
struct MusicGenerator {
    private enum Kind { case pad, pluck, bell, bass }

    private struct Voice {
        var kind: Kind
        var freq: Double
        var phase = 0.0
        var phase2 = 0.0
        var t = 0.0
        var amp: Double
        var attack: Double
        var hold: Double
        var decay: Double
        var gl: Float, gr: Float
    }

    let style: MusicStyle
    private let sr: Double
    private var rng: SeededRandom
    private var voices: [Voice] = []
    private let maxVoices = 32

    private let samplesPerSlot: Int
    private var slotCountdown = 0
    private var slot = 0                 // eighth-note index inside the current chord (0..<16)
    private var chordIndex = 0           // chord index inside the current section (0..<4)
    private var degree: Int              // current chord root degree
    private var melodyDegree: Int
    private var motif: [Int?] = Array(repeating: nil, count: 16)
    private var variation: [Int?] = Array(repeating: nil, count: 16)
    private var sectionRests = false
    private var lpL: OnePoleLP, lpR: OnePoleLP
    private(set) var chordsPlayed = 0

    init(style: MusicStyle, sampleRate: Double, seed: UInt64) {
        self.style = style
        sr = sampleRate
        rng = SeededRandom(seed: seed)
        samplesPerSlot = max(1, Int(sampleRate * 60 / style.bpm / 2))
        degree = 0
        melodyDegree = (style.melodyRange.lowerBound + style.melodyRange.upperBound) / 2
        lpL = OnePoleLP(cutoff: style.cutoff, sampleRate: sampleRate)
        lpR = OnePoleLP(cutoff: style.cutoff, sampleRate: sampleRate)
        voices.reserveCapacity(maxVoices)
        newSection()
    }

    // MARK: Composition rules

    func midi(ofDegree d: Int) -> Int {
        let oct = Int((Double(d) / 7).rounded(.down))
        let idx = ((d % 7) + 7) % 7
        return style.tonicMidi + 12 * oct + style.scale[idx]
    }

    private mutating func nextDegree() -> Int {
        guard let options = style.transitions[degree], !options.isEmpty else { return 0 }
        return options[rng.weighted(options.map(\.1))].0
    }

    private mutating func makeMotif() -> [Int?] {
        let steps = [-3, -2, -1, -1, 0, 1, 1, 2, 3]
        let stepWeights = [0.4, 1, 2, 2, 0.8, 2, 2, 1, 0.4]
        var m: [Int?] = []
        for i in 0..<16 {
            let strength = i % 4 == 0 ? 1.35 : (i % 2 == 0 ? 0.9 : 0.4)
            let tail = i >= 13 ? 0.35 : 1   // leave space at the end of each phrase
            if rng.chance(style.melodyDensity * strength * tail) {
                m.append(steps[rng.weighted(stepWeights)])
            } else {
                m.append(nil)
            }
        }
        if m[0] == nil { m[0] = 0 }
        return m
    }

    private mutating func mutate(_ m: [Int?]) -> [Int?] {
        var out = m
        for i in out.indices where rng.chance(0.25) {
            if out[i] == nil { out[i] = rng.chance(0.4) ? [-1, 1, 2][rng.int(3)] : nil }
            else { out[i] = rng.chance(0.3) ? nil : out[i]! + [-1, 1][rng.int(2)] }
        }
        return out
    }

    private mutating func newSection() {
        motif = rng.chance(0.65) ? makeMotif() : mutate(motif.contains { $0 != nil } ? motif : makeMotif())
        variation = mutate(motif)
        sectionRests = rng.chance(style.restSectionChance)
    }

    private mutating func startChord() {
        chordsPlayed += 1
        let chordDur = Double(samplesPerSlot * 16) / sr
        // Pad: triad plus an optional colour tone, voiced into a narrow middle range for smooth leading.
        var tones = [degree, degree + 2, degree + 4]
        if rng.chance(0.5) { tones.append(degree + (rng.chance(0.5) ? 6 : 8)) }
        for (i, d) in tones.enumerated() {
            var m = midi(ofDegree: d) - 12
            while m < 53 { m += 12 }
            while m > 67 { m -= 12 }
            let (gl, gr) = DSP.panGains(Double(i) * 0.5 - 0.6)
            addVoice(Voice(kind: .pad, freq: DSP.midiToHz(Double(m)), amp: style.padLevel / Double(tones.count) * 2.2,
                           attack: 1.6, hold: chordDur, decay: 1.4, gl: gl, gr: gr))
        }
        var b = midi(ofDegree: degree) - 24
        while b < 38 { b += 12 }
        while b > 50 { b -= 12 }
        addVoice(Voice(kind: .bass, freq: DSP.midiToHz(Double(b)), amp: style.bassLevel, attack: 0.12,
                       hold: chordDur * 0.8, decay: 1.2, gl: 0.75, gr: 0.75))
    }

    private func isChordTone(_ d: Int) -> Bool {
        let rel = (((d - degree) % 7) + 7) % 7
        return rel == 0 || rel == 2 || rel == 4
    }

    private mutating func playSlot() {
        if slot == 0 {
            if chordIndex == 0 && chordsPlayed > 0 { newSection() }
            startChord()
        }
        if !sectionRests, let step = (chordIndex % 2 == 0 ? motif : variation)[slot] {
            var d = melodyDegree + step
            let range = style.melodyRange
            if d > range.upperBound { d = range.upperBound - (d - range.upperBound) }
            if d < range.lowerBound { d = range.lowerBound + (range.lowerBound - d) }
            if slot % 4 == 0 && !isChordTone(d) {
                // Strong beats land on a chord tone (nearest, preferring downward).
                d = isChordTone(d - 1) ? d - 1 : (isChordTone(d + 1) ? d + 1 : d)
            }
            melodyDegree = max(range.lowerBound, min(range.upperBound, d))
            let accent = slot % 4 == 0 ? 1.0 : 0.75
            let amp = style.melodyLevel * accent * rng.range(0.75, 1)
            let (gl, gr) = DSP.panGains(rng.range(-0.25, 0.25))
            addVoice(Voice(kind: style.bellMelody ? .bell : .pluck, freq: DSP.midiToHz(Double(midi(ofDegree: melodyDegree))),
                           amp: amp, attack: 0.004, hold: 0, decay: style.pluckDecay, gl: gl, gr: gr))
        }
        if slot % 2 == 0 && rng.chance(style.sparkleChance) {
            let d = degree + [0, 2, 4][rng.int(3)] + 14
            let (gl, gr) = DSP.panGains(rng.range(-0.7, 0.7))
            addVoice(Voice(kind: .bell, freq: DSP.midiToHz(Double(midi(ofDegree: d))), amp: style.melodyLevel * 0.3,
                           attack: 0.004, hold: 0, decay: 0.9, gl: gl, gr: gr))
        }
        slot += 1
        if slot == 16 {
            slot = 0
            chordIndex = (chordIndex + 1) % 4
            degree = nextDegree()
        }
    }

    private mutating func addVoice(_ v: Voice) {
        if voices.count >= maxVoices {
            // Steal the oldest voice.
            if let i = voices.indices.max(by: { voices[$0].t < voices[$1].t }) { voices.remove(at: i) }
        }
        voices.append(v)
    }

    // MARK: Rendering

    /// Adds `frames` stereo samples (scaled by `gain`) into the buffers.
    mutating func render(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, frames: Int, gain: Float,
                         scratchL: UnsafeMutablePointer<Float>, scratchR: UnsafeMutablePointer<Float>) {
        scratchL.update(repeating: 0, count: frames)
        scratchR.update(repeating: 0, count: frames)
        var done = 0
        while done < frames {
            if slotCountdown <= 0 {
                playSlot()
                slotCountdown = samplesPerSlot
            }
            let n = min(frames - done, slotCountdown)
            renderVoices(scratchL + done, scratchR + done, n)
            slotCountdown -= n
            done += n
        }
        for i in 0..<frames {
            l[i] += lpL.process(scratchL[i]) * gain
            r[i] += lpR.process(scratchR[i]) * gain
        }
    }

    private mutating func renderVoices(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, _ n: Int) {
        let dt = 1 / sr
        let bright = style.padBrightness
        var k = 0
        while k < voices.count {
            var v = voices[k]
            let inc = v.freq * dt
            let inc2 = v.freq * (v.kind == .bell ? 2.76 : 1.0035) * dt
            for i in 0..<n {
                let t = v.t
                let s: Double
                let e: Double
                switch v.kind {
                case .pad, .bass:
                    if t < v.attack { e = 0.5 - 0.5 * cos(Double.pi * t / v.attack) }
                    else if t < v.hold { e = 1 }
                    else { e = exp(-(t - v.hold) / v.decay) }
                    if v.kind == .pad {
                        s = 0.5 * sin(DSP.twoPi * v.phase) + 0.5 * sin(DSP.twoPi * v.phase2)
                            + bright * sin(2 * DSP.twoPi * v.phase)
                    } else {
                        s = sin(DSP.twoPi * v.phase) + 0.15 * sin(2 * DSP.twoPi * v.phase)
                    }
                case .pluck:
                    e = min(1, t / v.attack) * exp(-t / v.decay)
                    s = sin(DSP.twoPi * v.phase) + 0.2 * sin(4 * DSP.twoPi * v.phase) * exp(-t / (v.decay * 0.12))
                case .bell:
                    e = min(1, t / v.attack) * exp(-t / v.decay)
                    s = sin(DSP.twoPi * v.phase) + 0.25 * sin(DSP.twoPi * v.phase2) * exp(-t / (v.decay * 0.4))
                }
                let x = Float(s * e * v.amp)
                l[i] += x * v.gl
                r[i] += x * v.gr
                v.t += dt
                v.phase += inc
                if v.phase >= 1 { v.phase -= 1 }
                v.phase2 += inc2
                if v.phase2 >= 1 { v.phase2 -= 1 }
            }
            let finished: Bool
            switch v.kind {
            case .pad, .bass: finished = v.t > v.hold + v.decay * 6
            case .pluck, .bell: finished = v.t > v.decay * 7
            }
            if finished { voices.remove(at: k) } else { voices[k] = v; k += 1 }
        }
    }
}
