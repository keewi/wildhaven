import AppKit
import CoreGraphics
import CoreText
import WildArt
import WildCore

// Bridges the painted sprites and art made elsewhere (for example on the Gemini site).
//
//   swift run ArtTool refs <out-dir>
//       Big PNGs of the painted sprites, to upload as style references.
//   swift run ArtTool import <image> <name> [--frames N] [--look character|scenery] [--out Assets/Art]
//       Removes the flat background, trims, sizes the art to match the painted sprite it replaces and writes
//       <name>-<i>.png/json (animals) or <name>.png/json (objects). Names: object-acacia, animal-elephant-stand,
//       animal-elephant-walk (with --frames 4 for a strip of 4 frames, left to right).
//   swift run ArtTool compare <art-dir> <out.png> <name>...
//       Painted vs supplied, side by side on a grass tile.

ArtOverrides.enabled = false
let args = Array(CommandLine.arguments.dropFirst())
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }

func writePNG(_ img: CGImage, _ url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: url)
}

func loadImage(_ path: String) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fail("Can't read \(path)") }
    return img
}

/// RGBA8 pixels, top row first, not premultiplied.
struct Pixels {
    var w: Int, h: Int, d: [UInt8]
    init(_ img: CGImage) {
        w = img.width; h = img.height; d = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &d, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: sRGB,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        for i in stride(from: 0, to: d.count, by: 4) where d[i + 3] > 0 && d[i + 3] < 255 {
            let a = Double(d[i + 3]) / 255
            for k in 0..<3 { d[i + k] = UInt8(min(255, Double(d[i + k]) / a)) }
        }
    }
    init(w: Int, h: Int) { self.w = w; self.h = h; d = [UInt8](repeating: 0, count: w * h * 4) }
    func px(_ x: Int, _ y: Int) -> (Double, Double, Double, Double) {
        let i = (y * w + x) * 4
        return (Double(d[i]), Double(d[i + 1]), Double(d[i + 2]), Double(d[i + 3]))
    }
    func image() -> CGImage {
        var p = d
        for i in stride(from: 0, to: p.count, by: 4) {
            let a = Double(p[i + 3]) / 255
            for k in 0..<3 { p[i + k] = UInt8(Double(p[i + k]) * a) }
        }
        let c = CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: sRGB,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return c.makeImage()!
    }
    /// Opaque bounds (alpha above `t`) as (minX, minY, maxX, maxY), top-down rows.
    func bounds(alpha t: Double) -> (Int, Int, Int, Int)? {
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h { for x in 0..<w where px(x, y).3 > t {
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        } }
        return x1 < 0 ? nil : (x0, y0, x1, y1)
    }
    func crop(_ b: (Int, Int, Int, Int)) -> Pixels {
        var o = Pixels(w: b.2 - b.0 + 1, h: b.3 - b.1 + 1)
        for y in 0..<o.h { for x in 0..<o.w {
            let s = ((y + b.1) * w + x + b.0) * 4, t = (y * o.w + x) * 4
            for k in 0..<4 { o.d[t + k] = d[s + k] }
        } }
        return o
    }
}

/// Clear the flat background (it should be a vivid colour the subject doesn't use, like magenta).
/// A pixel counts as background when its colour points the same way as the background colour at any
/// brightness, so pockets between branches and shadows cast on the backdrop go too. Then feather and
/// de-tint the fringe so no coloured halo is left around the subject.
func removeBackground(_ p: inout Pixels) {
    let corners = [p.px(2, 2), p.px(p.w - 3, 2), p.px(2, p.h - 3), p.px(p.w - 3, p.h - 3)]
    let bg = (corners.map(\.0).sorted()[1], corners.map(\.1).sorted()[1], corners.map(\.2).sorted()[1])
    let len = (bg.0 * bg.0 + bg.1 * bg.1 + bg.2 * bg.2).squareRoot()
    let dir = (bg.0 / len, bg.1 / len, bg.2 / len)
    /// Distance from the line through black and the background colour, and how far along it the pixel is.
    func off(_ x: Int, _ y: Int) -> (Double, Double) {
        let c = p.px(x, y)
        let t = c.0 * dir.0 + c.1 * dir.1 + c.2 * dir.2
        let r = (c.0 - t * dir.0, c.1 - t * dir.1, c.2 - t * dir.2)
        return ((r.0 * r.0 + r.1 * r.1 + r.2 * r.2).squareRoot(), t)
    }
    let near = 40.0, far = 100.0, minBright = 70.0
    var isBG = [Bool](repeating: false, count: p.w * p.h)
    for y in 0..<p.h { for x in 0..<p.w {
        let (r, t) = off(x, y)
        isBG[y * p.w + x] = r < near && t > minBright
    } }
    var out = p
    for y in 0..<p.h { for x in 0..<p.w {
        let i = y * p.w + x
        if isBG[i] { out.d[i * 4 + 3] = 0; continue }
        // Fringe: a subject pixel touching the background and still tinted by it.
        let touches = (x > 0 && isBG[i - 1]) || (x < p.w - 1 && isBG[i + 1]) || (y > 0 && isBG[i - p.w]) || (y < p.h - 1 && isBG[i + p.w])
        let (r, t) = off(x, y)
        guard touches, r < far, t > minBright else { continue }
        let a = max(0.05, (r - near) / (far - near))
        let c = p.px(x, y)
        let un = [(c.0 - (1 - a) * bg.0) / a, (c.1 - (1 - a) * bg.1) / a, (c.2 - (1 - a) * bg.2) / a]
        for k in 0..<3 { out.d[i * 4 + k] = UInt8(max(0, min(255, un[k]))) }
        out.d[i * 4 + 3] = UInt8(a * 255)
    }}
    dropSpecks(&out)
    p = out
}

/// Remove small islands left after keying (a watermark sparkle in a corner, stray noise). Keeps every
/// piece at least 4% the size of the biggest one, so a frame of a walk strip or a detached tusk survives.
func dropSpecks(_ p: inout Pixels) {
    var label = [Int](repeating: -1, count: p.w * p.h)
    var sizes: [Int] = []
    for start in 0..<(p.w * p.h) where label[start] < 0 && p.d[start * 4 + 3] > 25 {
        let id = sizes.count
        var n = 0, stack = [start]
        label[start] = id
        while let i = stack.popLast() {
            n += 1
            let x = i % p.w, y = i / p.w
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where nx >= 0 && ny >= 0 && nx < p.w && ny < p.h {
                let j = ny * p.w + nx
                if label[j] < 0 && p.d[j * 4 + 3] > 25 { label[j] = id; stack.append(j) }
            }
        }
        sizes.append(n)
    }
    guard let biggest = sizes.max() else { return }
    for i in 0..<(p.w * p.h) where label[i] >= 0 && sizes[label[i]] < biggest / 25 { p.d[i * 4 + 3] = 0 }
    // Faint fringe pixels never got a label; clear the ones next to nothing solid.
    for i in 0..<(p.w * p.h) where label[i] < 0 && p.d[i * 4 + 3] > 0 {
        let x = i % p.w, y = i / p.w
        let neighbours: [(Int, Int)] = [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
        let solid = neighbours.contains { (nx: Int, ny: Int) -> Bool in
            guard nx >= 0, ny >= 0, nx < p.w, ny < p.h else { return false }
            let l = label[ny * p.w + nx]
            return l >= 0 && sizes[l] >= biggest / 25
        }
        if !solid { p.d[i * 4 + 3] = 0 }
    }
}

/// The painted sprite's solid body in points: its box (y-up, from the sprite's bottom-left) and its anchor.
func paintedBody(_ key: SpriteKey) -> (box: CGRect, anchor: CGPoint) {
    let s = SpriteFactory.shared.sprite(key)
    let px = Pixels(s.cgImage)
    let k = CGFloat(px.w) / s.size.width
    guard let b = px.bounds(alpha: 0.6 * 255) else { fail("Painted sprite is empty") }
    let box = CGRect(x: CGFloat(b.0) / k, y: CGFloat(px.h - 1 - b.3) / k,
                     width: CGFloat(b.2 - b.0 + 1) / k, height: CGFloat(b.3 - b.1 + 1) / k)
    return (box, CGPoint(x: s.anchor.x * s.size.width, y: s.anchor.y * s.size.height))
}

func key(for name: String, frame: Int) -> SpriteKey {
    let parts = name.split(separator: "-").map(String.init)
    if parts.first == "object", parts.count == 2 { return .object(parts[1]) }
    if parts.first == "animal", parts.count >= 3, let pose = AnimalPose(rawValue: parts.last!) {
        return .animal(species: parts[1], pose: pose, frame: frame, baby: parts.contains("baby"), female: parts.contains("female"))
    }
    fail("Unknown name \(name). Use object-<id> or animal-<species>-<pose>.")
}

// MARK: - Commands

func refs(_ out: URL) {
    SpriteFactory.bakeScale = 12
    let f = SpriteFactory.shared
    let picks: [(String, SpriteKey)] = [
        ("elephant", .animal(species: "elephant", pose: .stand, frame: 0, baby: false)),
        ("zebra", .animal(species: "zebra", pose: .stand, frame: 0, baby: false)),
        ("giraffe", .animal(species: "giraffe", pose: .stand, frame: 0, baby: false)),
        ("acacia", .object("acacia")),
        ("oak", .object("oak")),
        ("snack-stand", .object("snackStand")),
        ("drink-stand", .object("drinkStand")),
    ]
    for (n, k) in picks { writePNG(f.sprite(k).cgImage, out.appendingPathComponent("\(n).png")) }

    // One style sheet on the game's cream, all at the same zoom, for "match this style" uploads.
    let k: CGFloat = 4
    let gap: CGFloat = 30
    let sprites = picks.map { f.sprite($0.1) }
    let W = sprites.reduce(gap) { $0 + $1.size.width * k + gap }
    let H = (sprites.map(\.size.height).max() ?? 0) * k + gap * 2
    let c = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setFillColor(CGColor(red: 0.957, green: 0.922, blue: 0.867, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    var x = gap
    for s in sprites {
        let groundY = gap + 20
        c.draw(s.cgImage, in: CGRect(x: x, y: groundY - s.anchor.y * s.size.height * k,
                                    width: s.size.width * k, height: s.size.height * k))
        x += s.size.width * k + gap
    }
    writePNG(c.makeImage()!, out.appendingPathComponent("style-sheet.png"))
    print("Wrote references to \(out.path)")
}

func importArt(_ path: String, _ name: String, frames: Int, look: String?, outDir: URL) {
    var src = Pixels(loadImage(path))
    removeBackground(&src)
    // Split a strip into equal columns; each frame trimmed on its own but scaled together.
    let colW = src.w / frames
    var cells: [Pixels] = []
    for i in 0..<frames {
        let col = src.crop((i * colW, 0, i * colW + colW - 1, src.h - 1))
        guard let b = col.bounds(alpha: 25) else { fail("Frame \(i) is empty after removing the background") }
        cells.append(col.crop(b))
    }
    let ref = paintedBody(key(for: name, frame: 0))
    let tallest = CGFloat(cells.map(\.h).max()!)
    let ptPerPx = ref.box.height / tallest
    let isAnimal = name.hasPrefix("animal-")
    let finalLook = look ?? (isAnimal ? "character" : "scenery")
    for (i, cell) in cells.enumerated() {
        let w = CGFloat(cell.w) * ptPerPx, h = CGFloat(cell.h) * ptPerPx
        // Stand the new body where the painted one stood: same bottom, same horizontal centre.
        let bodyX = ref.box.midX - w / 2, bodyY = ref.box.minY
        let meta = ArtOverrides.Meta(look: finalLook, width: Double(w), height: Double(h),
                                     anchorX: Double(ref.anchor.x - bodyX), anchorY: Double(ref.anchor.y - bodyY))
        // Keep up to 8 pixels per point so zooming in stays sharp; larger sources are scaled down.
        var img = cell.image()
        let maxW = Int((w * 8).rounded())
        if img.width > maxW {
            let s = CGFloat(maxW) / CGFloat(img.width)
            let c = CGContext(data: nil, width: maxW, height: max(1, Int(CGFloat(img.height) * s)), bitsPerComponent: 8,
                              bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.interpolationQuality = .high
            c.draw(img, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
            img = c.makeImage()!
        }
        let file = isAnimal ? "\(name)-\(i)" : name
        writePNG(img, outDir.appendingPathComponent(file + ".png"))
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try! enc.encode(meta).write(to: outDir.appendingPathComponent(file + ".json"))
        print("Wrote \(file) (\(Int(w))×\(Int(h)) pt, \(finalLook))")
    }
}

func compare(_ artDir: URL, _ out: URL, _ names: [String]) {
    SpriteFactory.bakeScale = 8
    ArtOverrides.directory = artDir
    let keys = names.map { key(for: $0, frame: 0) }
    ArtOverrides.enabled = false
    let painted = SpriteFactory()
    let old = keys.map { painted.sprite($0) }
    ArtOverrides.enabled = true
    let supplied = SpriteFactory()
    let new = keys.map { supplied.sprite($0) }
    ArtOverrides.enabled = false

    let k: CGFloat = 4, cell: CGFloat = 130 * k, label: CGFloat = 70
    let W = cell * CGFloat(keys.count) * 2, H = cell + label
    let c = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.setFillColor(CGColor(red: 0.957, green: 0.922, blue: 0.867, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    let tile = SpriteFactory.shared.sprite(.terrain(.grass, variant: 1))
    for (i, pair) in zip(old, new).enumerated() {
        for (j, s) in [pair.0, pair.1].enumerated() {
            let x0 = CGFloat(i * 2 + j) * cell
            let ground = CGPoint(x: x0 + cell / 2, y: cell * 0.22)
            for t in [tile, s] {
                c.draw(t.cgImage, in: CGRect(x: ground.x - t.anchor.x * t.size.width * k, y: ground.y - t.anchor.y * t.size.height * k,
                                            width: t.size.width * k, height: t.size.height * k))
            }
            let text = "\(names[i])  ·  \(j == 0 ? "painted (now)" : "Nano Banana")" as CFString
            let attr = [kCTFontAttributeName: CTFontCreateWithName("Helvetica" as CFString, 26, nil),
                        kCTForegroundColorAttributeName: CGColor(gray: 0.2, alpha: 1)] as CFDictionary
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text, attr))
            let wText = CTLineGetTypographicBounds(line, nil, nil, nil)
            c.textPosition = CGPoint(x: x0 + (cell - CGFloat(wText)) / 2, y: cell + 24)
            CTLineDraw(line, c)
        }
    }
    writePNG(c.makeImage()!, out)
    print("Wrote \(out.path)")
}


/// Rows of characters on savanna, one row per outline choice, for picking a look.
func outlineOptions(_ artDir: URL, _ out: URL) {
    SpriteFactory.bakeScale = 8
    ArtOverrides.directory = artDir
    ArtOverrides.enabled = true
    let options: [(String, UInt32, CGFloat)] = [
        ("A  Old: near-black #111111, 0.45 pt", 0x111111, 0.45),
        ("B  Soft charcoal #3B342E, 0.45 pt", 0x3B342E, 0.45),
        ("C  Warm grey #5E544B, 0.40 pt", 0x5E544B, 0.40),
        ("D  Light taupe #81756A, 0.35 pt", 0x81756A, 0.35),
    ]
    let keys: [SpriteKey] = [
        .animal(species: "elephant", pose: .stand, frame: 0, baby: false),
        .animal(species: "zebra", pose: .stand, frame: 0, baby: false),
        .animal(species: "giraffe", pose: .stand, frame: 0, baby: false),
        .animal(species: "lion", pose: .stand, frame: 0, baby: false),
        .animal(species: "flamingo", pose: .stand, frame: 0, baby: false),
        .animal(species: "penguin", pose: .stand, frame: 0, baby: false),
        .person(.guest(look: 2), pose: .stand, frame: 0),
        .person(.staff(.keeper), pose: .stand, frame: 0),
    ]
    let k: CGFloat = 3, step: CGFloat = 64 * k, rowH: CGFloat = 110 * k, label: CGFloat = 60
    let W = step * CGFloat(keys.count) + step / 2, H = (rowH + label) * CGFloat(options.count)
    let c = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.setFillColor(CGColor(red: 0.957, green: 0.922, blue: 0.867, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    for (r, opt) in options.enumerated() {
        SpriteFactory.setCharacterOutline(hex: opt.1, width: opt.2)
        let f = SpriteFactory()
        let top = H - CGFloat(r) * (rowH + label)
        let groundY = top - label - rowH * 0.78
        // A strip of savanna under the row.
        var x = step / 2
        let tile = f.sprite(.terrain(.savanna, variant: 0))
        while x < W + step {
            for dy in [0.0, -16.0 * k] {
                c.draw(tile.cgImage, in: CGRect(x: x - tile.anchor.x * tile.size.width * k + (dy == 0 ? 0 : 32 * k),
                                               y: groundY + dy - tile.anchor.y * tile.size.height * k,
                                               width: tile.size.width * k, height: tile.size.height * k))
            }
            x += 64 * k
        }
        for (i, key) in keys.enumerated() {
            let s = f.sprite(key)
            let gx = step * (CGFloat(i) + 0.75)
            c.draw(s.cgImage, in: CGRect(x: gx - s.anchor.x * s.size.width * k, y: groundY - s.anchor.y * s.size.height * k,
                                        width: s.size.width * k, height: s.size.height * k))
        }
        let attr = [kCTFontAttributeName: CTFontCreateWithName("Helvetica-Bold" as CFString, 30, nil),
                    kCTForegroundColorAttributeName: CGColor(gray: 0.2, alpha: 1)] as CFDictionary
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, opt.0 as CFString, attr))
        c.textPosition = CGPoint(x: 30, y: top - 42)
        CTLineDraw(line, c)
    }
    SpriteFactory.setCharacterOutline(hex: 0x5E544B, width: 0.40)
    ArtOverrides.enabled = false
    writePNG(c.makeImage()!, out)
    print("Wrote \(out.path)")
}

switch args.first {
case "refs" where args.count == 2:
    refs(URL(fileURLWithPath: args[1]))
case "import" where args.count >= 3:
    var frames = 1, look: String?, out = URL(fileURLWithPath: "Assets/Art")
    var i = 3
    while i < args.count {
        switch args[i] {
        case "--frames": frames = Int(args[i + 1]) ?? 1
        case "--look": look = args[i + 1]
        case "--out": out = URL(fileURLWithPath: args[i + 1])
        default: fail("Unknown option \(args[i])")
        }
        i += 2
    }
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    importArt(args[1], args[2], frames: frames, look: look, outDir: out)
case "outlines" where args.count == 3:
    outlineOptions(URL(fileURLWithPath: args[1]), URL(fileURLWithPath: args[2]))
case "compare" where args.count >= 4:
    compare(URL(fileURLWithPath: args[1]), URL(fileURLWithPath: args[2]), Array(args[3...]))
default:
    fail("Usage: ArtTool refs <out-dir> | import <image> <name> [--frames N] [--look character|scenery] [--out dir] | compare <art-dir> <out.png> <name>...")
}
