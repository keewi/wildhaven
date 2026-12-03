import CoreGraphics
import Foundation
import WildCore

/// Animals: original, cute, side-on (facing right) characters with the character look
/// (thin outline, soft drop shadow, warm rim light, contact shadow).
enum AnimalArt {
    /// Baby animals are drawn at this scale with a bigger head.
    static let babyScale: CGFloat = 0.62
    static let babyHead: CGFloat = 1.28

    struct Spec {
        /// Canvas size and origin (ground contact point) for the adult, in points.
        var size: CGSize
        var origin: CGPoint
        var contact: (x: CGFloat, rx: CGFloat)
    }

    static func spec(_ species: String) -> Spec {
        switch species {
        case "elephant": return Spec(size: CGSize(width: 58, height: 46), origin: P(28, 7), contact: (1, 18))
        case "lion": return Spec(size: CGSize(width: 44, height: 32), origin: P(21, 6), contact: (0, 12))
        case "zebra": return Spec(size: CGSize(width: 42, height: 38), origin: P(20, 6), contact: (0, 11))
        case "giraffe": return Spec(size: CGSize(width: 50, height: 58), origin: P(19, 6), contact: (1, 11))
        case "penguin": return Spec(size: CGSize(width: 22, height: 22), origin: P(10, 5), contact: (0, 4))
        default: return Spec(size: CGSize(width: 40, height: 34), origin: P(20, 6), contact: (0, 10))
        }
    }

    /// Body/size multipliers for swimming and sleeping sprites (they need different canvas extents).
    static func make(_ species: String, pose: AnimalPose, frame: Int, baby: Bool, female: Bool = false) -> SpriteImage {
        let sp = spec(species)
        let k: CGFloat = baby ? babyScale : 1
        // Extra padding keeps the drop shadow and ripples inside the canvas at every scale.
        let padL: CGFloat = 5, padB: CGFloat = 4
        let size = CGSize(width: (sp.size.width * k + padL + 2).rounded(.up), height: (sp.size.height * k + padB + 1).rounded(.up))
        let origin = P((sp.origin.x * k + padL).rounded(), (sp.origin.y * k + padB).rounded())
        let f = max(0, frame) % max(1, SpriteKey.frameCount(pose))
        let swim = pose == .swim
        let waterline = swimLine(species) * k

        let contact: ((Canvas) -> Void)? = swim ? nil : { c in
            let cx = sp.contact.x * k, rx = sp.contact.rx * k * (pose == .sleep ? 1.1 : 1)
            Bake.contactShadow(c, at: P(cx, 0), rx: rx, ry: max(1.1, 2.2 * k), opacity: 0.36)
        }
        let overlay: ((Canvas) -> Void)? = swim ? { c in
            ripple(c, y: waterline, rx: sp.contact.rx * k * 0.8, frame: f, small: species == "penguin" || baby)
        } : nil

        return Bake.character(size: size, origin: origin, shadowScale: swim ? 0.6 : 1, shadowOpacity: swim ? 0.25 : PostFX.dropShadowOpacity,
                              contact: contact, overlay: overlay) { c in
            c.ctx.scaleBy(x: k, y: k)
            if swim {
                // keep only what is above the water
                c.ctx.clip(to: CGRect(x: -200, y: swimLine(species) - 0.2, width: 400, height: 400))
            }
            let g = Gait(pose: pose, frame: f, species: species)
            switch species {
            case "elephant": Elephant.draw(c, g, baby: baby)
            case "lion": Lion.draw(c, g, baby: baby)
            case "zebra": Zebra.draw(c, g, baby: baby)
            case "giraffe": Giraffe.draw(c, g, baby: baby)
            case "penguin": Penguin.draw(c, g, baby: baby)
            default: Zebra.draw(c, g, baby: baby)
            }
        }
    }

    /// Height of the waterline (adult points above the ground anchor) when swimming.
    static func swimLine(_ species: String) -> CGFloat {
        switch species {
        case "elephant": return 11
        case "lion": return 6
        case "zebra": return 9
        case "giraffe": return 16
        case "penguin": return 2.2
        default: return 8
        }
    }

    static func ripple(_ c: Canvas, y: CGFloat, rx: CGFloat, frame: Int, small: Bool) {
        let water = hex(0xA2C9D7)
        // a soft band of water hides the cut edge of the body
        c.blurFill(Shape.ellipse(P(0, y - 0.6), rx * 1.05, small ? 1.2 : 1.9), water.alpha(0.95), blur: 0.5)
        c.blob(P(0, y - 0.8), rx * 1.25, small ? 1.6 : 2.6, hex(0x7397A6, 0.35))
        let grow: CGFloat = frame == 0 ? 0 : 1.6
        for (i, s) in [1.0, 1.32].enumerated() {
            let r = rx * CGFloat(s) + grow * CGFloat(i + 1) * (small ? 0.5 : 1)
            let ring = Shape.ellipse(P(0.5, y - 0.4), r, r * 0.22)
            c.stroke(ring, hex(0xFFFFFF, i == 0 ? 0.75 : 0.45), small ? 0.4 : 0.6)
        }
        c.blob(P(rx * 0.5, y + 0.1), rx * 0.3, 0.5, hex(0xFFFFFF, 0.8))
    }

    // MARK: - Gait

    struct Gait {
        let pose: AnimalPose
        let frame: Int
        /// Swing angle per leg: [backFar, backNear, frontFar, frontNear] (radians, + = forward).
        var swing: [CGFloat] = [0, 0, 0, 0]
        var lift: [CGFloat] = [0, 0, 0, 0]
        var bob: CGFloat = 0
        /// Small head motion for walk cycles.
        var nod: CGFloat = 0
        var phase: CGFloat = 0

        init(pose: AnimalPose, frame: Int, species: String) {
            self.pose = pose
            self.frame = frame
            if pose == .walk {
                let p = CGFloat(frame) / CGFloat(SpriteKey.walkFrames) * .pi * 2 + .pi / 4
                phase = p
                let amp: CGFloat = species == "elephant" ? 0.24 : (species == "giraffe" ? 0.3 : 0.38)
                let off: [CGFloat] = [0, .pi, .pi, 0]   // diagonal pairs move together
                for i in 0..<4 {
                    swing[i] = amp * sin(p + off[i] + (i >= 2 ? 0.3 : 0))
                    lift[i] = max(0, cos(p + off[i])) * (species == "elephant" ? 1.4 : 1.6)
                }
                bob = 0.55 * abs(cos(p))
                nod = 0.05 * sin(p * 2)
            } else if pose == .swim {
                bob = frame == 0 ? 0 : 0.45
                phase = CGFloat(frame) * .pi
            }
        }

        var standing: Bool { pose == .stand || pose == .walk || pose == .eat }
    }

    // MARK: - Shared painting

    static func eye(_ c: Canvas, _ p: CGPoint, _ r: CGFloat, closed: Bool) {
        if closed {
            let arc = CGMutablePath()
            arc.move(to: p + P(-r * 1.1, r * 0.1))
            arc.addQuadCurve(to: p + P(r * 1.1, r * 0.1), control: p + P(0, -r * 0.9))
            c.stroke(arc, hex(0x1A1418, 0.9), max(0.35, r * 0.45))
        } else {
            c.fill(Shape.ellipse(p, r * 0.92, r), hex(0x17121A))
            c.fill(Shape.circle(p + P(r * 0.32, r * 0.38), r * 0.36), hex(0xFFFFFF, 0.95))
        }
    }

    /// A leg from `hip` swinging by `angle`; `knee` bends the middle (+ = forward).
    static func leg(_ c: Canvas, hip: CGPoint, length: CGFloat, angle: CGFloat, lift: CGFloat, w0: CGFloat, w1: CGFloat,
                    pal: Pal, hoof: RGBA?, knee: CGFloat = 0, hairline: Bool = true) -> CGPoint {
        let L = length - lift - w1 * 0.45
        let foot = hip + P(sin(angle) * L, -cos(angle) * L)
        let mid = hip.lerp(foot, 0.5)
        let dir = foot - hip
        let len = max(hypot(dir.x, dir.y), 0.01)
        let n = P(-dir.y / len, dir.x / len)
        let kneeP = mid + n * (-(knee + lift * 0.35))
        let path = Shape.tube([hip, kneeP, foot], w0, w1)
        c.shade(path, pal, highlight: 0.35, shadow: 0.35, lightDir: P(1, 0.3))
        if let hoof {
            c.clipped(path) {
                // toenails along the front of the foot
                for dx in [-0.05, 0.3] as [CGFloat] {
                    c.fill(Shape.ellipse(foot + P(w1 * dx, -w1 * 0.32), w1 * 0.17, w1 * 0.2), hoof)
                }
                c.blob(foot + P(0, -w1 * 0.4), w1 * 0.7, w1 * 0.3, pal.dark.alpha(0.35))
            }
        }
        if hairline { c.hairline(path, alpha: 0.55) }
        return foot
    }

    /// Apply a rotation/scale around a pivot for the duration of `body`.
    static func pivot(_ c: Canvas, _ p: CGPoint, rotate: CGFloat = 0, scale: CGFloat = 1, _ body: () -> Void) {
        c.group {
            c.ctx.translateBy(x: p.x, y: p.y)
            c.ctx.rotate(by: rotate)
            c.ctx.scaleBy(x: scale, y: scale)
            c.ctx.translateBy(x: -p.x, y: -p.y)
            body()
        }
    }

    static func blush(_ c: Canvas, _ p: CGPoint, _ r: CGFloat) {
        c.blob(p, r, r * 0.65, hex(0xF29A9A, 0.45))
    }
}
