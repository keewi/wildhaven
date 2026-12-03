import Foundation
import WildCore

/// Animal needs, behaviour, breeding, escapes and enclosure suitability.
public enum AnimalsModule {
    public static func systems() -> [GameSystem] { [AnimalSystem()] }

    /// How well `enclosure` suits `species` right now (0...1) plus plain-language issues
    /// ("Zebras feel lonely — add 2 more"). Counts the animals of that species already living there;
    /// with none, it scores for a starter group of `groupMin`. Cheap enough for UI hover previews.
    public static func suitability(of enclosure: Enclosure, for species: SpeciesDef,
                                   in world: GameWorld) -> (score: Double, issues: [String]) {
        let info = EnclosureInfo.analyze(enclosure, world: world)
        info.dungCount = world.litter.values.filter { $0.kind == .dung && enclosure.tiles.contains($0.pos.tile) }.count
        let count = world.animals.values.filter {
            $0.speciesId == species.id && $0.enclosureId == enclosure.id && $0.state != .escaped
        }.count
        let r = Suitability.evaluate(info, species: species, count: count)
        return (r.score, r.issues)
    }
}
