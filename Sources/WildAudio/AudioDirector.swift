import Foundation
import WildCore

/// The game's sound: one-shot effects, ambience that follows the attached world, and generative music.
/// Main thread only (like the rest of the game). Safe without an audio device: everything becomes a no-op.
public final class AudioDirector {
    /// Uses the real audio engine, except under XCTest or with WILDHAVEN_SILENT=1 set, where it is silent.
    public static let shared = AudioDirector()

    public static let mutedKey = "audio.muted"
    public static let musicVolumeKey = "audio.musicVolume"
    public static let effectsVolumeKey = "audio.effectsVolume"

    public var isMuted: Bool {
        didSet {
            defaults.set(isMuted, forKey: Self.mutedKey)
            outputIfCreated?.setMuted(isMuted)
        }
    }

    /// 0...1, persisted.
    public var musicVolume: Double {
        didSet {
            musicVolume = max(0, min(1, musicVolume))
            defaults.set(musicVolume, forKey: Self.musicVolumeKey)
            pushBeds()
        }
    }

    /// 0...1, persisted. Also scales the ambience.
    public var effectsVolume: Double {
        didSet {
            effectsVolume = max(0, min(1, effectsVolume))
            defaults.set(effectsVolume, forKey: Self.effectsVolumeKey)
            outputIfCreated?.setEffectsVolume(Float(effectsVolume))
            pushBeds()
        }
    }

    /// Optional: limit animal calls to animals the player can see (e.g. tiles on screen).
    public var isVisible: ((Vec2) -> Bool)? {
        get { observer.isVisible }
        set { observer.isVisible = newValue }
    }

    public private(set) weak var engine: GameEngine?

    /// Music level before the user's music volume (music is kept low by default).
    static let musicBaseLevel: Float = 0.55

    private let defaults: UserDefaults
    private let makeOutput: () -> AudioOutput
    private var outputIfCreated: AudioOutput?
    private let observer = WorldObserver()
    private var limiter = RateLimiter()
    private var cache: [EffectKey: [Float]] = [:]
    private var variantCounter = 0
    private var timer: Timer?
    private var ambience = BedLevels()
    private var started = false
    private let clock: () -> TimeInterval

    struct EffectKey: Hashable {
        var cue: SoundCue
        var variant: Int
    }

    /// - Parameters:
    ///   - output: nil for the default (the real engine, or silent under tests). Pass `SilentAudioOutput()`
    ///     for a renderer that never makes sound.
    ///   - defaults: where volumes and mute persist.
    ///   - clock: time source (seconds); injectable for tests.
    public init(output: AudioOutput? = nil, defaults: UserDefaults = .standard,
                clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.defaults = defaults
        self.clock = clock
        if let output {
            makeOutput = { output }
        } else if Self.shouldBeSilent {
            makeOutput = { SilentAudioOutput() }
        } else {
            makeOutput = { EngineAudioOutput() }
        }
        isMuted = defaults.bool(forKey: Self.mutedKey)
        musicVolume = defaults.object(forKey: Self.musicVolumeKey) as? Double ?? 0.5
        effectsVolume = defaults.object(forKey: Self.effectsVolumeKey) as? Double ?? 0.8
    }

    /// A director that renders nothing audible (for tests and headless tools).
    public static func silent(defaults: UserDefaults = UserDefaults(suiteName: "wildhaven.audio.silent") ?? .standard)
        -> AudioDirector {
        AudioDirector(output: SilentAudioOutput(), defaults: defaults)
    }

    static var shouldBeSilent: Bool {
        NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["WILDHAVEN_SILENT"] == "1"
    }

    /// The output, created lazily so merely referencing `shared` never touches CoreAudio.
    public var output: AudioOutput {
        if let o = outputIfCreated { return o }
        let o = makeOutput()
        outputIfCreated = o
        o.setMuted(isMuted)
        o.setEffectsVolume(Float(effectsVolume))
        return o
    }

    // MARK: Lifecycle

    /// Starts the audio engine and the music (e.g. on the main menu). `attach` calls this too.
    public func start() {
        let o = output
        o.start()
        pushBeds()
        if !started {
            started = true
            prewarm(sampleRate: o.sampleRate)
        }
    }

    /// Follow a running game: message pings, income chimes, animal calls, birds/crickets and crowd murmur.
    public func attach(engine: GameEngine) {
        self.engine = engine
        start()
        observer.reset(world: engine.world, now: clock())
        timer?.invalidate()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        poll()
    }

    /// Stop following the world; ambience fades out, music keeps playing.
    public func detach() {
        timer?.invalidate()
        timer = nil
        engine = nil
        ambience = BedLevels(music: 1)
        pushBeds()
    }

    /// One observation step (the timer calls this four times per second).
    public func poll() {
        guard let engine else { return }
        let paused = engine.session?.speed == .paused
        let now = clock()
        let (cues, beds) = observer.poll(world: engine.world, paused: paused, now: now)
        ambience = beds
        pushBeds()
        for c in cues { play(c) }
    }

    private func pushBeds() {
        guard let o = outputIfCreated else { return }
        let fx = Float(effectsVolume)
        o.setBeds(BedLevels(
            music: Float(musicVolume) * Self.musicBaseLevel,
            night: ambience.night,
            birds: ambience.birds * fx,
            crickets: ambience.crickets * fx,
            crowd: ambience.crowd * fx))
    }

    // MARK: Effects

    /// Play a one-shot cue (rate-limited, so calling it every frame is harmless).
    public func play(_ cue: SoundCue) {
        play(cue, pan: cue.isAnimalCall ? Float.random(in: -0.6...0.6) : 0)
    }

    public func play(_ cue: SoundCue, pan: Float) {
        guard !isMuted, effectsVolume > 0 else { return }
        guard limiter.allow(cue.rateKey, minInterval: cue.minInterval, now: clock()) else { return }
        let o = output
        variantCounter &+= 1
        let key = EffectKey(cue: cue, variant: variantCounter % cue.variantCount)
        let samples: [Float]
        if let s = cache[key] {
            samples = s
        } else {
            samples = EffectSynth.render(cue, variant: key.variant, sampleRate: o.sampleRate)
            cache[key] = samples
        }
        o.playEffect(key: key, samples: samples, gain: cue.gain, pan: pan)
    }

    /// Renders the fixed cues and designed animal calls off the main thread so the first play doesn't hitch.
    private func prewarm(sampleRate: Double) {
        let cues = SoundCue.fixed + SoundCue.designedSpecies.map { SoundCue.animalCall(species: $0) }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var out: [EffectKey: [Float]] = [:]
            for c in cues {
                for v in 0..<c.variantCount {
                    out[EffectKey(cue: c, variant: v)] = EffectSynth.render(c, variant: v, sampleRate: sampleRate)
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.cache.merge(out) { existing, _ in existing }
            }
        }
    }
}

extension SoundCue {
    var isAnimalCall: Bool {
        if case .animalCall = self { return true }
        return false
    }
}
