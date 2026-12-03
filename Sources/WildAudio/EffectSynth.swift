import Foundation

/// Renders every `SoundCue` as a mono Float buffer, entirely from code. Pure and deterministic:
/// the same cue, variant and sample rate always produce the same samples.
///
/// The palette aims for the game's soft painted look: wooden taps, marimba and kalimba tones,
/// felted bells and gently filtered animal voices. Nothing is harsh; every buffer peaks well below 1.
public enum EffectSynth {
    public static func render(_ cue: SoundCue, variant: Int = 0, sampleRate: Double = 44_100) -> [Float] {
        var c = Canvas(sampleRate: sampleRate, seed: DSP.stableHash(String(describing: cue)) &+ UInt64(variant) &* 7919)
        let detune = 1 + Double(variant) * 0.035 * (variant % 2 == 0 ? 1 : -1)
        switch cue {
        case .uiClick:
            c.ensure(0.09)
            c.tone(at: 0, freq: 1250 * detune, decay: 0.014, partials: Partials.wood, amp: 1)
            c.noise(at: 0, dur: 0.006, amp: 0.25, decay: 0.002, lowpass: 5000)
            return c.finish(peak: 0.42)

        case .place:
            c.ensure(0.45)
            c.sweep(at: 0, dur: 0.32, from: 130, to: 52, amp: 1, decay: 0.09)
            c.noise(at: 0, dur: 0.12, amp: 0.35, decay: 0.03, lowpass: 900)
            c.tone(at: 0.004, freq: 330, decay: 0.05, partials: Partials.wood, amp: 0.35)
            c.lowpass(2500)
            return c.finish(peak: 0.62)

        case .fenceTick:
            c.ensure(0.1)
            c.tone(at: 0, freq: 760 * detune, decay: 0.022, partials: Partials.wood, amp: 1)
            c.noise(at: 0, dur: 0.01, amp: 0.2, decay: 0.003, lowpass: 3000)
            return c.finish(peak: 0.4)

        case .pathTick:
            c.ensure(0.12)
            for i in 0..<4 {
                let t = Double(i) * 0.017 + c.rng.range(0, 0.006)
                c.noise(at: t, dur: 0.03, amp: Float(c.rng.range(0.5, 1)), decay: 0.008,
                        bandpass: (2000 * detune, 1.1))
            }
            c.lowpass(4500)
            return c.finish(peak: 0.36)

        case .bulldoze:
            c.ensure(0.55)
            var t = 0.0
            while t < 0.38 {
                let fall = Float(exp(-t / 0.18))
                c.noise(at: t, dur: 0.03, amp: fall * Float(c.rng.range(0.4, 1)), decay: 0.007,
                        bandpass: (c.rng.range(500, 1600) * detune, 1.4))
                t += c.rng.range(0.012, 0.03)
            }
            c.sweep(at: 0, dur: 0.3, from: 95, to: 50, amp: 0.7, decay: 0.08)
            c.lowpass(2200)
            return c.finish(peak: 0.58)

        case .cash:
            c.ensure(0.75)
            c.noise(at: 0, dur: 0.012, amp: 0.3, decay: 0.004, bandpass: (3800, 2))
            c.tone(at: 0.03, freq: 1318.5, decay: 0.28, partials: Partials.bell, amp: 0.8)
            c.tone(at: 0.11, freq: 1975.5, decay: 0.32, partials: Partials.bell, amp: 0.7)
            c.lowpass(6000)
            return c.finish(peak: 0.45)

        case .error:
            c.ensure(0.32)
            c.buzz(at: 0, dur: 0.09, freq: 175, amp: 1)
            c.buzz(at: 0.13, dur: 0.11, freq: 155, amp: 0.9)
            c.lowpass(1100)
            return c.finish(peak: 0.42)

        case let .message(kind):
            switch kind {
            case .info:
                c.ensure(0.6)
                c.tone(at: 0, freq: 783.99, decay: 0.22, partials: Partials.kalimba, amp: 1)
            case .good:
                c.ensure(0.7)
                c.tone(at: 0, freq: 1046.5, decay: 0.2, partials: Partials.marimba, amp: 0.85)
                c.tone(at: 0.09, freq: 1318.5, decay: 0.28, partials: Partials.marimba, amp: 1)
            case .warning:
                c.ensure(0.6)
                c.tone(at: 0, freq: 880, decay: 0.13, partials: Partials.kalimba, amp: 1)
                c.tone(at: 0.14, freq: 880, decay: 0.2, partials: Partials.kalimba, amp: 0.85)
            case .bad:
                c.ensure(0.8)
                c.tone(at: 0, freq: 587.33, decay: 0.2, partials: Partials.felt, amp: 1)
                c.tone(at: 0.16, freq: 440, decay: 0.32, partials: Partials.felt, amp: 0.95)
            }
            c.lowpass(5500)
            return c.finish(peak: 0.42)

        case .animalAdopted:
            c.ensure(1.0)
            for (i, m) in [72.0, 76, 79, 84].enumerated() {
                c.tone(at: Double(i) * 0.075, freq: DSP.midiToHz(m), decay: 0.25, partials: Partials.marimba, amp: 0.8)
            }
            c.tone(at: 0.32, freq: DSP.midiToHz(91), decay: 0.4, partials: Partials.bell, amp: 0.25)
            c.lowpass(6000)
            return c.finish(peak: 0.48)

        case .babyBorn:
            c.ensure(1.5)
            for (i, m) in [79.0, 83, 86, 91, 88].enumerated() {
                c.tone(at: Double(i) * 0.13, freq: DSP.midiToHz(m), decay: 0.45, partials: Partials.musicBox,
                       amp: i == 4 ? 0.7 : 0.9, tremolo: 6)
            }
            c.lowpass(7000)
            return c.finish(peak: 0.42)

        case .escapeAlert:
            c.ensure(0.95)
            for i in 0..<4 {
                c.tone(at: Double(i) * 0.17, freq: i % 2 == 0 ? 659.25 : 523.25, decay: 0.12,
                       partials: Partials.felt, amp: 1)
            }
            c.lowpass(3500)
            return c.finish(peak: 0.48)

        case .goalComplete:
            c.ensure(2.0)
            for (i, m) in [67.0, 72, 76, 79].enumerated() {
                c.tone(at: Double(i) * 0.1, freq: DSP.midiToHz(m), decay: 0.3, partials: Partials.marimba, amp: 0.8)
            }
            for m in [72.0, 76, 79, 84] {
                c.tone(at: 0.45, freq: DSP.midiToHz(m), decay: 0.4, partials: Partials.bell, amp: 0.35)
            }
            c.lowpass(6000)
            return c.finish(peak: 0.5)

        case let .animalCall(species):
            AnimalCalls.render(species: species, into: &c, detune: detune)
            return c.finish(peak: 0.5)
        }
    }
}

/// Partial recipes: (frequency ratio, amplitude, decay multiplier).
enum Partials {
    typealias Recipe = [(Double, Double, Double)]
    static let wood: Recipe = [(1, 1, 1), (2.42, 0.45, 0.55), (4.1, 0.12, 0.3)]
    static let marimba: Recipe = [(1, 1, 1), (3.99, 0.22, 0.22), (9.9, 0.05, 0.08)]
    static let kalimba: Recipe = [(1, 1, 1), (5.9, 0.16, 0.15), (2, 0.08, 0.5)]
    static let bell: Recipe = [(1, 1, 1), (2.76, 0.35, 0.6), (5.4, 0.12, 0.35), (8.93, 0.04, 0.2)]
    static let musicBox: Recipe = [(1, 1, 1), (3, 0.2, 0.3), (6.1, 0.06, 0.15)]
    static let felt: Recipe = [(1, 1, 1), (2, 0.3, 0.7), (3, 0.12, 0.5)]
}

/// Generic voice parameters for animal-like sounds.
struct VoiceSpec {
    var dur: Double
    /// Pitch in Hz as a function of progress 0...1.
    var pitch: (Double) -> Double
    var harmonics: [Double]
    var noise: Float = 0
    var attack: Double = 0.02
    var release: Double = 0.08
    var vibratoRate: Double = 0
    var vibratoDepth: Double = 0
    /// Amplitude modulation (roughness or slow swell).
    var amRate: Double = 0
    var amDepth: Double = 0
    /// Formant band-pass: centre, Q and wet mix.
    var formant: (Double, Double, Float)?
    var amp: Float = 1
}

/// A scratch buffer with simple instruments that add into it.
struct Canvas {
    let sr: Double
    var s: [Float] = []
    var rng: SeededRandom

    init(sampleRate: Double, seed: UInt64) {
        sr = sampleRate
        rng = SeededRandom(seed: seed)
    }

    mutating func ensure(_ seconds: Double) {
        let n = Int(seconds * sr)
        if s.count < n { s.append(contentsOf: repeatElement(0, count: n - s.count)) }
    }

    private func range(_ start: Double, _ dur: Double) -> Range<Int> {
        let a = max(0, Int(start * sr))
        let b = min(s.count, Int((start + dur) * sr))
        return a < b ? a..<b : 0..<0
    }

    /// Struck tone: sum of partials, each decaying exponentially.
    mutating func tone(at start: Double, freq: Double, decay: Double, partials: Partials.Recipe, amp: Float,
                       tremolo: Double = 0) {
        let dur = decay * 5
        ensure(start + dur)
        let r = range(start, dur)
        let a0 = r.lowerBound
        for i in r {
            let t = Double(i - a0) / sr
            let attack = min(1, t / 0.003)
            var v = 0.0
            for (ratio, pa, dm) in partials where freq * ratio < sr * 0.45 {
                v += pa * sin(DSP.twoPi * freq * ratio * t) * exp(-t / (decay * dm))
            }
            if tremolo > 0 { v *= 1 - 0.25 * (0.5 + 0.5 * sin(DSP.twoPi * tremolo * t)) }
            s[i] += amp * Float(v * attack)
        }
    }

    /// Decaying sine with a falling pitch (thuds).
    mutating func sweep(at start: Double, dur: Double, from f0: Double, to f1: Double, amp: Float, decay: Double) {
        ensure(start + dur)
        let r = range(start, dur)
        var phase = 0.0
        for i in r {
            let t = Double(i - r.lowerBound) / sr
            let u = t / dur
            let f = f0 * pow(f1 / f0, u)
            phase += f / sr
            let e = min(1, t / 0.002) * exp(-t / decay)
            s[i] += amp * Float(sin(DSP.twoPi * phase) * e)
        }
    }

    /// Filtered noise burst.
    mutating func noise(at start: Double, dur: Double, amp: Float, decay: Double, lowpass: Double? = nil,
                        bandpass: (Double, Double)? = nil) {
        ensure(start + dur)
        var lp = lowpass.map { OnePoleLP(cutoff: $0, sampleRate: sr) }
        var bp = bandpass.map { Biquad(bandpass: $0.0, q: $0.1, sampleRate: sr) }
        let r = range(start, dur)
        for i in r {
            let t = Double(i - r.lowerBound) / sr
            var x = rng.bipolar()
            if lp != nil { x = lp!.process(x) }
            if bp != nil { x = bp!.process(x) * 2.5 }
            let e = Float(min(1, t / 0.001) * exp(-t / decay))
            s[i] += amp * x * e
        }
    }

    /// Soft band-limited buzz (error sound).
    mutating func buzz(at start: Double, dur: Double, freq: Double, amp: Float) {
        ensure(start + dur + 0.02)
        let r = range(start, dur + 0.02)
        for i in r {
            let t = Double(i - r.lowerBound) / sr
            var v = 0.0
            for n in stride(from: 1, through: 9, by: 2) { v += sin(DSP.twoPi * freq * Double(n) * t) / Double(n) }
            let e = min(1, t / 0.01) * (t > dur ? exp(-(t - dur) / 0.006) : 1)
            s[i] += amp * Float(v * e * 0.8)
        }
    }

    /// Harmonic voice with a pitch contour, breath noise and an optional formant.
    mutating func voice(at start: Double, _ v: VoiceSpec) {
        ensure(start + v.dur)
        let r = range(start, v.dur)
        var bp = v.formant.map { Biquad(bandpass: $0.0, q: $0.1, sampleRate: sr) }
        var phase = 0.0
        let nyquist = sr * 0.45
        for i in r {
            let t = Double(i - r.lowerBound) / sr
            let u = t / v.dur
            var f = v.pitch(u)
            if v.vibratoDepth > 0 { f *= 1 + v.vibratoDepth * sin(DSP.twoPi * v.vibratoRate * t) }
            phase += f / sr
            if phase > 1e6 { phase -= 1e6 }
            var x = 0.0
            for (k, a) in v.harmonics.enumerated() where a > 0 {
                let h = Double(k + 1)
                if f * h > nyquist { break }
                x += a * sin(DSP.twoPi * phase * h)
            }
            var y = Float(x) + v.noise * rng.bipolar()
            if bp != nil, let fm = v.formant {
                let w = bp!.process(y) * 2
                y = y * (1 - fm.2) + w * fm.2
            }
            var e = min(1, t / v.attack)
            let tail = v.dur - t
            if tail < v.release { e *= max(0, tail / v.release) }
            if v.amDepth > 0 { e *= 1 - v.amDepth * (0.5 + 0.5 * sin(DSP.twoPi * v.amRate * t)) }
            s[i] += v.amp * y * Float(e)
        }
    }

    mutating func lowpass(_ cutoff: Double) {
        var a = OnePoleLP(cutoff: cutoff, sampleRate: sr)
        var b = OnePoleLP(cutoff: cutoff, sampleRate: sr)
        for i in s.indices { s[i] = b.process(a.process(s[i])) }
    }

    mutating func highpass(_ cutoff: Double) {
        var h = OnePoleHP(cutoff: cutoff, sampleRate: sr)
        for i in s.indices { s[i] = h.process(s[i]) }
    }

    mutating func finish(peak: Float) -> [Float] {
        if s.isEmpty { ensure(0.05) }
        // Trim trailing near-silence to keep buffers short.
        let floor = DSP.peak(s) * 0.002
        var end = s.count
        while end > 1, abs(s[end - 1]) < floor { end -= 1 }
        s.removeLast(s.count - min(s.count, end + Int(sr * 0.01)))
        DSP.normalize(&s, peak: peak)
        DSP.fadeEdges(&s, sampleRate: sr)
        // Gentle 30 ms release so a trimmed tail never ends abruptly.
        let tail = min(s.count / 4, Int(sr * 0.03))
        for i in 0..<tail { s[s.count - 1 - i] *= Float(i) / Float(max(1, tail)) }
        return s
    }
}
