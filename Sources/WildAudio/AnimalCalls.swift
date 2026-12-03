import Foundation

/// Stylised, gentle animal voices built from harmonic oscillators, breath noise and formant filters.
/// Unknown species ids get a call generated from a hash of the id, so newly added species are never silent
/// and always sound the same.
enum AnimalCalls {
    static func render(species: String, into c: inout Canvas, detune d: Double) {
        switch species {
        case "elephant": elephant(&c, d)
        case "lion": lion(&c, d)
        case "zebra": zebra(&c, d)
        case "giraffe": giraffe(&c, d)
        case "penguin": penguin(&c, d)
        default: generic(&c, species: species, d)
        }
    }

    private static func harmonics(_ n: Int, rolloff: Double) -> [Double] {
        (1...n).map { 1 / pow(Double($0), rolloff) }
    }

    /// Rising brassy trumpet with a nasal formant, a wobble and a breathy edge.
    static func elephant(_ c: inout Canvas, _ d: Double) {
        let wob = c.rng.range(0.8, 1.2)
        c.voice(at: 0, VoiceSpec(
            dur: 1.05,
            pitch: { u in d * (290 + 330 * DSP.smoothstep(0, 0.22, u) - 90 * u + 18 * wob * sin(u * 19)) },
            harmonics: harmonics(12, rolloff: 0.75), noise: 0.18, attack: 0.06, release: 0.35,
            vibratoRate: 6.5, vibratoDepth: 0.018, formant: (1150, 1.0, 0.7), amp: 1))
        c.lowpass(3200)
    }

    /// Three soft chesty grunts: a low growl rather than a full roar.
    static func lion(_ c: inout Canvas, _ d: Double) {
        let grunts: [(Double, Double, Float)] = [(0, 0.5, 1), (0.62, 0.3, 0.7), (1.0, 0.28, 0.55)]
        for (start, dur, amp) in grunts {
            c.voice(at: start, VoiceSpec(
                dur: dur,
                pitch: { u in d * (105 - 30 * u) },
                harmonics: harmonics(18, rolloff: 1.0), noise: 0.55, attack: 0.05, release: dur * 0.6,
                amRate: 31, amDepth: 0.35, formant: (430, 0.9, 0.8), amp: amp))
        }
        c.lowpass(850)
    }

    /// A run of quick yelping barks, then a wheezy intake.
    static func zebra(_ c: inout Canvas, _ d: Double) {
        let starts = [0.0, 0.15, 0.29, 0.42]
        for (i, t) in starts.enumerated() {
            let top = d * 950 * pow(0.93, Double(i))
            c.voice(at: t, VoiceSpec(
                dur: 0.11,
                pitch: { u in top - top * 0.38 * u },
                harmonics: harmonics(8, rolloff: 1.0), noise: 0.2, attack: 0.008, release: 0.05,
                formant: (1600, 1.2, 0.6), amp: 1 - Float(i) * 0.08))
        }
        c.noise(at: 0.56, dur: 0.3, amp: 0.35, decay: 0.12, bandpass: (2200, 1.5))
        c.lowpass(4000)
    }

    /// Giraffes are mostly quiet; a very low, slow hum.
    static func giraffe(_ c: inout Canvas, _ d: Double) {
        c.voice(at: 0, VoiceSpec(
            dur: 1.7,
            pitch: { u in d * (88 + 5 * sin(u * 9)) },
            harmonics: harmonics(10, rolloff: 1.3), noise: 0.04, attack: 0.35, release: 0.6,
            vibratoRate: 4.5, vibratoDepth: 0.01, amRate: 2.2, amDepth: 0.2,
            formant: (340, 0.7, 0.5), amp: 1))
        c.lowpass(650)
    }

    /// Reedy honks, then a longer braying call.
    static func penguin(_ c: inout Canvas, _ d: Double) {
        let reed: [Double] = [1, 0.3, 0.6, 0.2, 0.4, 0.15, 0.25, 0.1]
        for i in 0..<3 {
            c.voice(at: Double(i) * 0.21, VoiceSpec(
                dur: 0.16,
                pitch: { u in d * (470 + 170 * sin(Double.pi * u)) },
                harmonics: reed, noise: 0.15, attack: 0.01, release: 0.06,
                formant: (1300, 1.5, 0.6), amp: 0.85))
        }
        c.voice(at: 0.66, VoiceSpec(
            dur: 0.5,
            pitch: { u in d * (520 + 110 * sin(3 * Double.pi * u)) },
            harmonics: reed, noise: 0.15, attack: 0.02, release: 0.15,
            vibratoRate: 9, vibratoDepth: 0.03, formant: (1300, 1.5, 0.6), amp: 1))
        c.lowpass(4200)
    }

    /// Fallback: a soft hooting call whose pitch, syllables, contour and timbre come from the species id.
    static func generic(_ c: inout Canvas, species: String, _ d: Double) {
        var r = SeededRandom(seed: DSP.stableHash(species))
        let base = r.range(180, 820) * d
        let syllables = 1 + r.int(3)
        let rising = r.chance(0.5)
        let nHarm = 2 + r.int(6)
        let rolloff = r.range(0.8, 1.6)
        let sylDur = r.range(0.14, 0.32)
        let gap = r.range(0.06, 0.14)
        let formant = r.range(500, 1800)
        let breath = Float(r.range(0.05, 0.3))
        for i in 0..<syllables {
            let f0 = base * (1 + 0.06 * Double(i) * (rising ? 1 : -1))
            c.voice(at: Double(i) * (sylDur + gap), VoiceSpec(
                dur: sylDur,
                pitch: { u in f0 * (rising ? 1 + 0.18 * u : 1.12 - 0.18 * u) },
                harmonics: harmonics(nHarm, rolloff: rolloff), noise: breath, attack: 0.02, release: sylDur * 0.4,
                vibratoRate: 5.5, vibratoDepth: 0.012, formant: (formant, 1.0, 0.5),
                amp: 1 - Float(i) * 0.12))
        }
        c.lowpass(3500)
    }
}
