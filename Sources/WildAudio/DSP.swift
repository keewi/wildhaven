import Foundation

// Small, allocation-free building blocks shared by the effect synthesizer, the ambience beds and the music.
// Everything is deterministic (seeded) so tests and repeated cues are reproducible.

/// xorshift64 random generator. `String.hashValue` and `SystemRandomNumberGenerator` are not reproducible,
/// so all audio randomness goes through this.
public struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }

    public mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    /// Uniform in 0..<1.
    mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }
    /// Uniform in -1..<1.
    mutating func bipolar() -> Float { Float(unit() * 2 - 1) }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
    mutating func int(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }

    /// Picks an index from positive weights.
    mutating func weighted(_ weights: [Double]) -> Int {
        let total = weights.reduce(0, +)
        guard total > 0 else { return 0 }
        var x = unit() * total
        for (i, w) in weights.enumerated() {
            x -= w
            if x < 0 { return i }
        }
        return weights.count - 1
    }
}

enum DSP {
    static let twoPi = 2 * Double.pi

    static func midiToHz(_ m: Double) -> Double { 440 * pow(2, (m - 69) / 12) }

    /// FNV-1a; stable across launches (unlike `hashValue`).
    static func stableHash(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 {
            h ^= UInt64(b)
            h = h &* 0x100_0000_01b3
        }
        return h
    }

    static func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    static func peak(_ buf: [Float]) -> Float { buf.reduce(0) { max($0, abs($1)) } }

    static func rms(_ buf: [Float]) -> Float {
        guard !buf.isEmpty else { return 0 }
        let sum = buf.reduce(0.0) { $0 + Double($1) * Double($1) }
        return Float((sum / Double(buf.count)).squareRoot())
    }

    /// Scales to the target peak (silence stays silent).
    static func normalize(_ buf: inout [Float], peak target: Float) {
        let p = peak(buf)
        guard p > 1e-9 else { return }
        let g = target / p
        for i in buf.indices { buf[i] *= g }
    }

    /// Short fades on both ends so a buffer never starts or stops with a click.
    static func fadeEdges(_ buf: inout [Float], sampleRate: Double, ms: Double = 3) {
        let n = min(buf.count / 2, Int(sampleRate * ms / 1000))
        guard n > 0 else { return }
        for i in 0..<n {
            let g = Float(i) / Float(n)
            buf[i] *= g
            buf[buf.count - 1 - i] *= g
        }
    }

    /// Equal-power pan: -1 = left, 1 = right.
    static func panGains(_ pan: Double) -> (Float, Float) {
        let a = (max(-1, min(1, pan)) + 1) * Double.pi / 4
        return (Float(cos(a)), Float(sin(a)))
    }
}

struct OnePoleLP {
    private var a: Float
    private var z: Float = 0

    init(cutoff: Double, sampleRate: Double) {
        a = Float(1 - exp(-DSP.twoPi * cutoff / sampleRate))
    }

    mutating func setCutoff(_ cutoff: Double, sampleRate: Double) {
        a = Float(1 - exp(-DSP.twoPi * cutoff / sampleRate))
    }

    mutating func process(_ x: Float) -> Float {
        z += a * (x - z)
        return z
    }
}

struct OnePoleHP {
    private var lp: OnePoleLP
    init(cutoff: Double, sampleRate: Double) { lp = OnePoleLP(cutoff: cutoff, sampleRate: sampleRate) }
    mutating func process(_ x: Float) -> Float { x - lp.process(x) }
}

/// RBJ band-pass (0 dB peak gain).
struct Biquad {
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    private var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

    init(bandpass freq: Double, q: Double, sampleRate: Double) {
        setBandpass(freq, q: q, sampleRate: sampleRate)
    }

    mutating func setBandpass(_ freq: Double, q: Double, sampleRate: Double) {
        let f = min(freq, sampleRate * 0.45)
        let w0 = DSP.twoPi * f / sampleRate
        let alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        b0 = Float(alpha / a0)
        b1 = 0
        b2 = Float(-alpha / a0)
        a1 = Float(-2 * cos(w0) / a0)
        a2 = Float((1 - alpha) / a0)
    }

    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }
}
