import Foundation

// Streaming ambience beds. Each one adds `frames` samples into stereo buffers and keeps its own state,
// so nothing loops: birds and crickets are scheduled from seeded randomness forever.

/// Daytime birdsong: phrases from three made-up bird "types" at random pans and distances,
/// over a faint leaf rustle.
struct BirdsBed {
    private struct Chirp {
        var start: Int          // samples to wait before sounding
        var t = 0.0
        var dur: Double
        var f0: Double, f1: Double
        var trillRate: Double, trillDepth: Double
        var phase = 0.0
        var amp: Float
        var gl: Float, gr: Float
    }

    private let sr: Double
    private var rng: SeededRandom
    private var chirps: [Chirp] = []
    private var countdown: Int
    private var rustleLP: OnePoleLP
    private var rustleT = 0.0
    /// Sample index inside the current block where new phrases begin.
    private var blockPos = 0

    init(sampleRate: Double, seed: UInt64) {
        sr = sampleRate
        rng = SeededRandom(seed: seed)
        countdown = Int(sampleRate * 0.5)
        rustleLP = OnePoleLP(cutoff: 700, sampleRate: sampleRate)
        chirps.reserveCapacity(16)
    }

    private mutating func schedulePhrase() {
        let (gl, gr) = DSP.panGains(rng.range(-0.85, 0.85))
        let amp = Float(rng.range(0.05, 0.14))
        var offset = 0.0
        switch rng.weighted([3, 2, 2]) {
        case 0: // warbler: quick tumbling notes
            for _ in 0..<(4 + rng.int(5)) {
                let f = rng.range(2800, 5000)
                let dur = rng.range(0.045, 0.09)
                add(offset, dur, f, f + rng.range(-900, 700), 38, 0.04, amp, gl, gr)
                offset += dur + rng.range(0.02, 0.05)
            }
        case 1: // two-note whistle
            let f = rng.range(2200, 2900)
            add(0, 0.24, f + 300, f, 0, 0, amp, gl, gr)
            add(0.36, 0.22, f + 600, f + 800, 0, 0, amp * 0.9, gl, gr)
        default: // soft chips
            for i in 0..<(3 + rng.int(3)) {
                let f = rng.range(3800, 4800)
                add(Double(i) * rng.range(0.1, 0.16), 0.035, f, f - 900, 0, 0, amp * 0.8, gl, gr)
            }
        }
        countdown = Int(sr * (offset + rng.range(0.9, 4.0)))
    }

    private mutating func add(_ at: Double, _ dur: Double, _ f0: Double, _ f1: Double, _ trillRate: Double,
                              _ trillDepth: Double, _ amp: Float, _ gl: Float, _ gr: Float) {
        guard chirps.count < 16 else { return }
        chirps.append(Chirp(start: blockPos + Int(at * sr), dur: dur, f0: f0, f1: f1, trillRate: trillRate,
                            trillDepth: trillDepth, amp: amp, gl: gl, gr: gr))
    }

    mutating func render(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, frames: Int, gain: Float) {
        let dt = 1 / sr
        for i in 0..<frames {
            countdown -= 1
            if countdown <= 0 { blockPos = i; schedulePhrase() }
            // Leaf rustle: lowpassed noise with a slow breeze swell.
            rustleT += dt
            let breeze = Float(0.5 + 0.5 * sin(DSP.twoPi * 0.07 * rustleT))
            let rustle = rustleLP.process(rng.bipolar()) * 0.05 * breeze
            l[i] += rustle * gain
            r[i] += rustle * gain
        }
        var k = 0
        while k < chirps.count {
            var c = chirps[k]
            var i = 0
            if c.start >= frames { c.start -= frames; chirps[k] = c; k += 1; continue }
            i = c.start
            c.start = 0
            while i < frames && c.t < c.dur {
                let u = c.t / c.dur
                var f = c.f0 + (c.f1 - c.f0) * u
                if c.trillDepth > 0 { f *= 1 + c.trillDepth * sin(DSP.twoPi * c.trillRate * c.t) }
                c.phase += f * dt
                if c.phase >= 1 { c.phase -= 1 }
                let e = sin(Double.pi * u)
                let v = Float(sin(DSP.twoPi * c.phase) * e * e) * c.amp * gain
                l[i] += v * c.gl
                r[i] += v * c.gr
                c.t += dt
                i += 1
            }
            if c.t >= c.dur { chirps.remove(at: k) } else { chirps[k] = c; k += 1 }
        }
    }
}

/// Night crickets: a few pulsed high tones at different rates and pans, plus a soft low wind.
struct CricketsBed {
    private struct Cricket {
        var freq: Double
        var period: Double
        var pulses: Int
        var t: Double
        var phase = 0.0
        var amp: Float
        var gl: Float, gr: Float
        var swellRate: Double
    }

    private let sr: Double
    private var rng: SeededRandom
    private var crickets: [Cricket] = []
    private var windLP: OnePoleLP
    private var clock = 0.0

    init(sampleRate: Double, seed: UInt64) {
        sr = sampleRate
        rng = SeededRandom(seed: seed)
        windLP = OnePoleLP(cutoff: 260, sampleRate: sampleRate)
        for _ in 0..<3 {
            let (gl, gr) = DSP.panGains(rng.range(-0.8, 0.8))
            crickets.append(Cricket(freq: rng.range(4100, 5200), period: rng.range(0.55, 1.05),
                                    pulses: 3 + rng.int(2), t: rng.range(0, 1), amp: Float(rng.range(0.025, 0.05)),
                                    gl: gl, gr: gr, swellRate: rng.range(0.03, 0.09)))
        }
    }

    mutating func render(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, frames: Int, gain: Float) {
        let dt = 1 / sr
        let pulseLen = 0.018, pulseStep = 0.03
        for k in crickets.indices {
            var c = crickets[k]
            for i in 0..<frames {
                c.t += dt
                if c.t >= c.period { c.t -= c.period; c.period = max(0.45, min(1.2, c.period + rng.range(-0.03, 0.03))) }
                c.phase += c.freq * dt
                if c.phase >= 1 { c.phase -= 1 }
                let idx = Int(c.t / pulseStep)
                guard idx < c.pulses else { continue }
                let x = c.t - Double(idx) * pulseStep
                guard x < pulseLen else { continue }
                let env = sin(Double.pi * x / pulseLen)
                let swell = 0.55 + 0.45 * sin(DSP.twoPi * c.swellRate * (clock + Double(i) * dt) + Double(k) * 2)
                let v = Float(sin(DSP.twoPi * c.phase) * env * swell) * c.amp * gain
                l[i] += v * c.gl
                r[i] += v * c.gr
            }
            crickets[k] = c
        }
        for i in 0..<frames {
            let w = windLP.process(rng.bipolar()) * 0.06 * gain
            l[i] += w
            r[i] += w
        }
        clock += Double(frames) * dt
    }
}
