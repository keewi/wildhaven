import CoreGraphics
import Foundation

// MARK: - Colour helpers

/// A simple RGBA colour used while painting (sRGB, 0...1).
struct RGBA {
    var r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat

    init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(hex: UInt32, _ a: CGFloat = 1) {
        r = CGFloat((hex >> 16) & 0xFF) / 255
        g = CGFloat((hex >> 8) & 0xFF) / 255
        b = CGFloat(hex & 0xFF) / 255
        self.a = a
    }

    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    var cg: CGColor { CGColor(colorSpace: RGBA.sRGB, components: [r, g, b, a])! }

    func alpha(_ v: CGFloat) -> RGBA { RGBA(r, g, b, v) }

    /// Linear mix toward `o` by `t`.
    func mix(_ o: RGBA, _ t: CGFloat) -> RGBA {
        RGBA(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t, a + (o.a - a) * t)
    }

    func darker(_ t: CGFloat) -> RGBA { mix(RGBA(0.08, 0.07, 0.10, a), t) }
    func lighter(_ t: CGFloat) -> RGBA { mix(RGBA(1, 0.98, 0.94, a), t) }

    /// Desaturate toward grey-brown (used for damaged fences).
    func weathered(_ t: CGFloat) -> RGBA {
        let l = r * 0.3 + g * 0.59 + b * 0.11
        return mix(RGBA(l * 0.95 + 0.03, l * 0.9 + 0.02, l * 0.82, a), t)
    }
}

func hex(_ v: UInt32, _ a: CGFloat = 1) -> RGBA { RGBA(hex: v, a) }

/// Three-tone palette: light (sun side), mid, dark (shadow side).
struct Pal {
    var light: RGBA, mid: RGBA, dark: RGBA

    init(_ light: RGBA, _ mid: RGBA, _ dark: RGBA) {
        self.light = light; self.mid = mid; self.dark = dark
    }

    init(_ l: UInt32, _ m: UInt32, _ d: UInt32) {
        light = hex(l); mid = hex(m); dark = hex(d)
    }

    /// Build a palette from one mid colour.
    static func from(_ m: RGBA, spread: CGFloat = 1) -> Pal {
        Pal(m.lighter(0.38 * spread), m, m.darker(0.38 * spread))
    }

    func darker(_ t: CGFloat) -> Pal { Pal(light.darker(t), mid.darker(t), dark.darker(t)) }
    func lighter(_ t: CGFloat) -> Pal { Pal(light.lighter(t), mid.lighter(t), dark.lighter(t)) }
    func weathered(_ t: CGFloat) -> Pal { Pal(light.weathered(t), mid.weathered(t), dark.weathered(t)) }
}

// MARK: - Deterministic random numbers

/// SplitMix64: tiny deterministic RNG so every sprite bakes identically on every run.
struct RNG {
    private var state: UInt64

    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    init(_ text: String) {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for b in text.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01B3 }
        self.init(h)
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in 0..<1.
    mutating func unit() -> CGFloat { CGFloat(next() >> 11) / CGFloat(1 << 53) }

    mutating func range(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat { lo + (hi - lo) * unit() }

    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(n, 1))) }
}

// MARK: - Geometry helpers

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, s: CGFloat) -> CGPoint { CGPoint(x: a.x * s, y: a.y * s) }

    func lerp(_ o: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: x + (o.x - x) * t, y: y + (o.y - y) * t) }

    /// Rotate around `c` by `angle` radians (counter-clockwise, y up).
    func rotated(around c: CGPoint, _ angle: CGFloat) -> CGPoint {
        let s = sin(angle), co = cos(angle)
        let dx = x - c.x, dy = y - c.y
        return CGPoint(x: c.x + dx * co - dy * s, y: c.y + dx * s + dy * co)
    }
}

func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

enum Shape {
    static func ellipse(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, rotation: CGFloat = 0) -> CGPath {
        var t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: rotation)
        return CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &t)
    }

    static func circle(_ c: CGPoint, _ r: CGFloat) -> CGPath { ellipse(c, r, r) }

    static func poly(_ pts: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: pts)
        p.closeSubpath()
        return p
    }

    static func roundRect(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        let rr = min(radius, min(r.width, r.height) / 2)
        return CGPath(roundedRect: r, cornerWidth: rr, cornerHeight: rr, transform: nil)
    }

    /// Smooth closed blob through points (Catmull-Rom converted to cubic Béziers).
    static func blob(_ pts: [CGPoint], tension: CGFloat = 1) -> CGPath {
        let p = CGMutablePath()
        let n = pts.count
        guard n > 2 else { return p }
        p.move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n]
            let c1 = p1 + (p2 - p0) * (tension / 6)
            let c2 = p2 - (p3 - p1) * (tension / 6)
            p.addCurve(to: p2, control1: c1, control2: c2)
        }
        p.closeSubpath()
        return p
    }

    /// Open smooth curve through points.
    static func curve(_ pts: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        let n = pts.count
        guard n > 1 else { return p }
        p.move(to: pts[0])
        for i in 0..<(n - 1) {
            let p0 = pts[max(i - 1, 0)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[min(i + 2, n - 1)]
            p.addCurve(to: p2, control1: p1 + (p2 - p0) * (1.0 / 6), control2: p2 - (p3 - p1) * (1.0 / 6))
        }
        return p
    }

    /// A tapered limb/tube from `a` to `b`, width `wa` at a and `wb` at b, rounded ends.
    static func limb(_ a: CGPoint, _ b: CGPoint, _ wa: CGFloat, _ wb: CGFloat) -> CGPath {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = max(sqrt(dx * dx + dy * dy), 0.001)
        let nx = -dy / len, ny = dx / len
        let p = CGMutablePath()
        let ang = atan2(dy, dx)
        p.move(to: P(a.x + nx * wa / 2, a.y + ny * wa / 2))
        p.addLine(to: P(b.x + nx * wb / 2, b.y + ny * wb / 2))
        p.addArc(center: b, radius: wb / 2, startAngle: ang + .pi / 2, endAngle: ang - .pi / 2, clockwise: true)
        p.addLine(to: P(a.x - nx * wa / 2, a.y - ny * wa / 2))
        p.addArc(center: a, radius: wa / 2, startAngle: ang - .pi / 2, endAngle: ang + .pi / 2, clockwise: true)
        p.closeSubpath()
        return p
    }

    /// A tube following a smooth curve with width interpolated from w0 to w1.
    static func tube(_ pts: [CGPoint], _ w0: CGFloat, _ w1: CGFloat, samples: Int = 18) -> CGPath {
        let spine = sampleCurve(pts, samples)
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0..<spine.count {
            let t = CGFloat(i) / CGFloat(spine.count - 1)
            let w = (w0 + (w1 - w0) * t) / 2
            let a = spine[max(i - 1, 0)], b = spine[min(i + 1, spine.count - 1)]
            let dx = b.x - a.x, dy = b.y - a.y
            let l = max(sqrt(dx * dx + dy * dy), 0.0001)
            let n = P(-dy / l, dx / l)
            left.append(spine[i] + n * w)
            right.append(spine[i] - n * w)
        }
        let p = CGMutablePath()
        p.addLines(between: left)
        // rounded tip
        let end = spine.last!, start = spine.first!
        let tipAng = atan2(left.last!.y - end.y, left.last!.x - end.x)
        p.addArc(center: end, radius: w1 / 2, startAngle: tipAng, endAngle: tipAng - .pi, clockwise: true)
        for q in right.reversed() { p.addLine(to: q) }
        let baseAng = atan2(right.first!.y - start.y, right.first!.x - start.x)
        p.addArc(center: start, radius: w0 / 2, startAngle: baseAng, endAngle: baseAng - .pi, clockwise: true)
        p.closeSubpath()
        return p
    }

    static func sampleCurve(_ pts: [CGPoint], _ samplesPerSeg: Int) -> [CGPoint] {
        guard pts.count > 1 else { return pts }
        var out: [CGPoint] = []
        let n = pts.count
        for i in 0..<(n - 1) {
            let p0 = pts[max(i - 1, 0)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[min(i + 2, n - 1)]
            let steps = max(samplesPerSeg / max(n - 1, 1), 4)
            for s in 0..<steps {
                let t = CGFloat(s) / CGFloat(steps)
                let t2 = t * t, t3 = t2 * t
                let x = 0.5 * ((2 * p1.x) + (-p0.x + p2.x) * t + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2 + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3)
                let y = 0.5 * ((2 * p1.y) + (-p0.y + p2.y) * t + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2 + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3)
                out.append(P(x, y))
            }
        }
        out.append(pts.last!)
        return out
    }

    /// Union of several paths (just appended; fine for non-zero fills of convex-ish parts).
    static func union(_ paths: [CGPath]) -> CGPath {
        let p = CGMutablePath()
        for q in paths { p.addPath(q) }
        return p
    }

    /// Iso diamond centred at c with half-width a and half-height b.
    static func diamond(_ c: CGPoint, _ a: CGFloat, _ b: CGFloat) -> CGPath {
        poly([P(c.x, c.y + b), P(c.x + a, c.y), P(c.x, c.y - b), P(c.x - a, c.y)])
    }

    static func transformed(_ path: CGPath, _ t: CGAffineTransform) -> CGPath {
        var tt = t
        return path.copy(using: &tt) ?? path
    }
}
