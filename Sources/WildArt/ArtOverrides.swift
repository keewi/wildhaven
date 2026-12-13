import CoreGraphics
import Foundation
import ImageIO
import WildCore

/// Supplied art (for example made with an image model) that replaces a painted sprite.
///
/// Each override is `Art/<name>.png`, the bare subject on transparency with no outline or shadow, plus
/// `Art/<name>.json` (see `Meta`). `swift run ArtTool import` writes both. The game adds its own finishing
/// on load (outline, drop shadow and rim light for characters; soft edges and a cast shadow for scenery),
/// so supplied art matches the painted art. A sprite with no override keeps its painted version.
///
/// Launch with `-generatedArt NO` to see the painted art instead.
public enum ArtOverrides {
    public struct Meta: Codable {
        /// "character" or "scenery".
        public var look: String
        /// Body size in points at zoom 1.
        public var width: Double
        public var height: Double
        /// The ground point, in points from the body's bottom-left corner.
        public var anchorX: Double
        public var anchorY: Double

        public init(look: String, width: Double, height: Double, anchorX: Double, anchorY: Double) {
            self.look = look; self.width = width; self.height = height; self.anchorX = anchorX; self.anchorY = anchorY
        }
    }

    public static var enabled: Bool = UserDefaults.standard.object(forKey: "generatedArt") as? Bool ?? true

    /// `WILDHAVEN_ART_DIR` if set (handy with `swift run`), else the app bundle's `Resources/Art`.
    public static var directory: URL? = {
        if let env = ProcessInfo.processInfo.environment["WILDHAVEN_ART_DIR"] { return URL(fileURLWithPath: env) }
        return Bundle.main.resourceURL?.appendingPathComponent("Art")
    }()

    /// File names to try for a key, most specific first.
    public static func names(for key: SpriteKey) -> [String] {
        switch key {
        case .object(let id):
            return ["object-\(id)"]
        case let .animal(species, pose, frame, baby, female):
            let base = "animal-\(species)\(baby ? "-baby" : "")"
            let tail = "\(pose.rawValue)-\(frame)"
            return female ? ["\(base)-female-\(tail)", "\(base)-\(tail)"] : ["\(base)-\(tail)"]
        default:
            return []
        }
    }

    static func load(_ key: SpriteKey) -> SpriteImage? {
        guard enabled, let dir = directory else { return nil }
        for name in names(for: key) {
            guard let data = try? Data(contentsOf: dir.appendingPathComponent(name + ".json")),
                  let meta = try? JSONDecoder().decode(Meta.self, from: data),
                  let src = CGImageSourceCreateWithURL(dir.appendingPathComponent(name + ".png") as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            return finish(img, meta)
        }
        return nil
    }

    /// Bake supplied art with the same finishing passes as the painted sprites.
    public static func finish(_ img: CGImage, _ m: Meta) -> SpriteImage {
        let pad: CGFloat = 6   // room for the outline and the down-left drop shadow
        let w = CGFloat(m.width), h = CGFloat(m.height), ax = CGFloat(m.anchorX), ay = CGFloat(m.anchorY)
        let size = CGSize(width: w + pad * 2, height: h + pad * 2 + w * 0.15)
        let origin = P(pad + ax, pad + ay + w * 0.15)   // extra room below for the cast shadow
        let body = CGRect(x: -ax, y: -ay, width: w, height: h)
        if m.look == "character" {
            return Bake.character(size: size, origin: origin, grain: 0.04, rim: 0.5,
                                  contact: { c in Bake.contactShadow(c, at: P(body.midX, 0), rx: w * 0.3, ry: 1.6) },
                                  body: { c in c.ctx.draw(img, in: body) })
        }
        return Bake.scenery(size: size, origin: origin, soften: 0.25, grain: 0.04,
                            shadow: { c in Bake.castShadow(c, Shape.ellipse(P(body.midX - 3, -1.5), w * 0.36, w * 0.13)) },
                            body: { c in c.ctx.draw(img, in: body) })
    }
}
