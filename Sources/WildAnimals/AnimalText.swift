import Foundation
import WildCore

/// Plain-language wording shared by suitability issues, thoughts and messages.
enum AnimalText {
    /// "Zebra" -> "Zebras".
    static func plural(_ name: String) -> String {
        let lower = name.lowercased()
        if lower.hasSuffix("s") || lower.hasSuffix("x") || lower.hasSuffix("ch") || lower.hasSuffix("sh") {
            return name + "es"
        }
        return name + "s"
    }

    /// Lower-case singular or plural for mid-sentence use: "3 lions", "a lion".
    static func count(_ n: Int, _ sp: SpeciesDef) -> String {
        n == 1 ? "a \(sp.name.lowercased())" : "\(n) \(plural(sp.name).lowercased())"
    }

    static func groupNoun(_ sp: SpeciesDef) -> String {
        switch sp.id {
        case "lion": return "pride"
        case "penguin": return "colony"
        case "elephant", "zebra", "giraffe": return "herd"
        case "hippo": return "pod"
        case "kangaroo": return "mob"
        case "flamingo": return "flock"
        default: return "family"
        }
    }

    static func terrainNoun(_ t: Terrain) -> String {
        switch t {
        case .grass: return "grass"
        case .savanna: return "savanna grass"
        case .dirt: return "open dirt"
        case .sand: return "sand"
        case .rock: return "rocky ground"
        case .snow: return "snow"
        case .water: return "water"
        case .path: return "paths"
        }
    }

    /// "an acacia tree", "a boulder", "some tall grass".
    /// The toy this species likes best (any toy works; this is the one to suggest).
    static func favoriteToy(_ sp: SpeciesDef) -> ObjectDef {
        ToyFit.favorites(sp.id).first ?? ToyFit.toys[0]
    }

    static func withArticle(_ objectName: String) -> String {
        let n = objectName.lowercased()
        if n.hasSuffix("grass") { return "some \(n)" }
        if let c = n.first, "aeiou".contains(c) { return "an \(n)" }
        return "a \(n)"
    }

    static func label(_ a: Animal, _ sp: SpeciesDef) -> String { "\(a.name) the \(sp.name.lowercased())" }
}
