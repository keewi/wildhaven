import AVFoundation
import Foundation

/// Where the director sends sound. `EngineAudioOutput` plays through AVAudioEngine; `SilentAudioOutput`
/// only records what would have played (tests, headless runs, machines without an output device).
public protocol AudioOutput: AnyObject {
    /// False when no audio device could be opened (everything becomes a no-op).
    var isAvailable: Bool { get }
    var sampleRate: Double { get }
    func start()
    func stop()
    func setMuted(_ muted: Bool)
    func setEffectsVolume(_ volume: Float)
    func setBeds(_ levels: BedLevels)
    /// `samples` is mono at `sampleRate`; `key` identifies it for buffer caching.
    func playEffect(key: AnyHashable, samples: [Float], gain: Float, pan: Float)
}

/// Records instead of playing. Never touches CoreAudio.
public final class SilentAudioOutput: AudioOutput {
    public struct Played: Equatable {
        public var key: AnyHashable
        public var gain: Float
        public var pan: Float
    }

    public private(set) var played: [Played] = []
    public private(set) var beds = BedLevels()
    public private(set) var isMuted = false
    public private(set) var effectsVolume: Float = 1
    public private(set) var isRunning = false
    public let isAvailable = true
    public let sampleRate: Double

    public init(sampleRate: Double = 44_100) { self.sampleRate = sampleRate }

    public func start() { isRunning = true }
    public func stop() { isRunning = false }
    public func setMuted(_ muted: Bool) { isMuted = muted }
    public func setEffectsVolume(_ volume: Float) { effectsVolume = volume }
    public func setBeds(_ levels: BedLevels) { beds = levels }
    public func playEffect(key: AnyHashable, samples: [Float], gain: Float, pan: Float) {
        played.append(Played(key: key, gain: gain, pan: pan))
    }
    public func clear() { played.removeAll() }
}

/// AVAudioEngine graph: one source node streaming music + ambience, and a small pool of player nodes for
/// one-shot effects feeding an effects submixer. If no output device exists the output reports
/// `isAvailable == false` and does nothing.
final class EngineAudioOutput: AudioOutput {
    private let engine = AVAudioEngine()
    private let fxMixer = AVAudioMixerNode()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var source: AVAudioSourceNode?
    private let params = BedParams()
    private var format: AVAudioFormat?
    private var buffers: [AnyHashable: AVAudioPCMBuffer] = [:]
    private var muted = false
    private var wantsRunning = false
    private var configObserver: NSObjectProtocol?

    private(set) var isAvailable = false
    let sampleRate: Double

    init() {
        let hw = engine.outputNode.outputFormat(forBus: 0)
        sampleRate = hw.sampleRate > 0 ? hw.sampleRate : 44_100
        guard hw.sampleRate > 0, hw.channelCount > 0,
              let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        format = fmt

        let renderer = BedRenderer(sampleRate: sampleRate, params: params)
        let src = AVAudioSourceNode(format: fmt) { _, _, frameCount, abl -> OSStatus in
            let list = UnsafeMutableAudioBufferListPointer(abl)
            guard list.count > 0, let l = list[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let r = list.count > 1 ? list[1].mData?.assumingMemoryBound(to: Float.self) : nil
            renderer.render(left: l, right: r, frames: Int(frameCount))
            return noErr
        }
        source = src
        engine.attach(src)
        engine.connect(src, to: engine.mainMixerNode, format: fmt)
        engine.attach(fxMixer)
        engine.connect(fxMixer, to: engine.mainMixerNode, format: fmt)
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: fxMixer, format: fmt)
            players.append(p)
        }
        engine.prepare()
        isAvailable = true

        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.restartIfNeeded()
        }
    }

    deinit {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        engine.stop()
    }

    private func restartIfNeeded() {
        guard isAvailable, wantsRunning, !muted, !engine.isRunning else { return }
        do { try engine.start() } catch { /* device went away; stay quiet */ }
    }

    func start() {
        wantsRunning = true
        guard isAvailable, !muted, !engine.isRunning else { return }
        do {
            try engine.start()
        } catch {
            isAvailable = false
        }
    }

    func stop() {
        wantsRunning = false
        for p in players { p.stop() }
        engine.stop()
    }

    func setMuted(_ m: Bool) {
        muted = m
        guard isAvailable else { return }
        if m {
            for p in players { p.stop() }
            engine.pause()           // no CPU spent while muted
        } else if wantsRunning {
            start()
        }
    }

    func setEffectsVolume(_ volume: Float) { fxMixer.outputVolume = max(0, min(1, volume)) }

    func setBeds(_ levels: BedLevels) { params.set(levels) }

    func playEffect(key: AnyHashable, samples: [Float], gain: Float, pan: Float) {
        guard isAvailable, !muted, engine.isRunning, let format, !samples.isEmpty, !players.isEmpty else { return }
        let buffer: AVAudioPCMBuffer
        if let b = buffers[key] {
            buffer = b
        } else {
            guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
                  let ch = b.floatChannelData else { return }
            b.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { src in
                for c in 0..<Int(format.channelCount) {
                    ch[c].update(from: src.baseAddress!, count: samples.count)
                }
            }
            buffers[key] = b
            buffer = b
        }
        let p = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        p.volume = max(0, min(1, gain))
        p.pan = max(-1, min(1, pan))
        p.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !p.isPlaying { p.play() }
    }
}
