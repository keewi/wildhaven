import Foundation

/// Lets the app plug sound into the HUD without WildUI depending on the audio module.
public enum UISound {
    /// Played when any HUD button is released.
    public static var click: (() -> Void)?
    /// Read and write sound settings for the pause menu. Nil = no sound controls shown.
    public static var settings: UISoundSettings?
}

public struct UISoundSettings {
    public var isMuted: () -> Bool
    public var setMuted: (Bool) -> Void
    public var music: () -> Double
    public var setMusic: (Double) -> Void
    public var effects: () -> Double
    public var setEffects: (Double) -> Void

    public init(isMuted: @escaping () -> Bool, setMuted: @escaping (Bool) -> Void,
                music: @escaping () -> Double, setMusic: @escaping (Double) -> Void,
                effects: @escaping () -> Double, setEffects: @escaping (Double) -> Void) {
        self.isMuted = isMuted; self.setMuted = setMuted
        self.music = music; self.setMusic = setMusic
        self.effects = effects; self.setEffects = setEffects
    }
}
