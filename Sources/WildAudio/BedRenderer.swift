import Foundation
import os

/// Target levels for the continuous layers (all 0...1). Set from the main thread; the renderer glides to them.
public struct BedLevels: Equatable, Sendable {
    /// Overall music gain (already multiplied by the user's music volume).
    public var music: Float = 0
    /// 0 = day variant, 1 = night variant (crossfaded).
    public var night: Float = 0
    public var birds: Float = 0
    public var crickets: Float = 0
    public var crowd: Float = 0

    public init(music: Float = 0, night: Float = 0, birds: Float = 0, crickets: Float = 0, crowd: Float = 0) {
        self.music = music
        self.night = night
        self.birds = birds
        self.crickets = crickets
        self.crowd = crowd
    }
}

/// Thread-safe mailbox between the main thread and the render thread. The render thread never blocks:
/// if the lock is busy it keeps the previous values for one more block.
final class BedParams: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: BedLevels())
    func set(_ v: BedLevels) { lock.withLock { $0 = v } }
    func tryGet() -> BedLevels? { lock.withLockIfAvailable { $0 } }
}

/// Mixes music (day and night variants with a ping-pong "space" delay) and the ambience beds into stereo.
/// Owned by the render thread once created.
final class BedRenderer {
    static let chunk = 512

    private let sr: Double
    private let params: BedParams
    private var target = BedLevels()
    private var current = BedLevels()

    private var day: MusicGenerator
    private var night: MusicGenerator
    private var birds: BirdsBed
    private var crickets: CricketsBed
    private var crowd: CrowdBed

    private let musicL: UnsafeMutablePointer<Float>
    private let musicR: UnsafeMutablePointer<Float>
    private let mixL: UnsafeMutablePointer<Float>
    private let mixR: UnsafeMutablePointer<Float>
    private let tmpL: UnsafeMutablePointer<Float>
    private let tmpR: UnsafeMutablePointer<Float>

    // Ping-pong delay for the music.
    private let delayL: UnsafeMutablePointer<Float>
    private let delayR: UnsafeMutablePointer<Float>
    private let delayLenL: Int, delayLenR: Int
    private var delayPos = 0
    private var fbLP_L: OnePoleLP, fbLP_R: OnePoleLP

    init(sampleRate: Double, params: BedParams, seed: UInt64 = 0x5EED_2026) {
        sr = sampleRate
        self.params = params
        day = MusicGenerator(style: .day, sampleRate: sampleRate, seed: seed &+ 1)
        night = MusicGenerator(style: .night, sampleRate: sampleRate, seed: seed &+ 2)
        birds = BirdsBed(sampleRate: sampleRate, seed: seed &+ 3)
        crickets = CricketsBed(sampleRate: sampleRate, seed: seed &+ 4)
        crowd = CrowdBed(sampleRate: sampleRate, seed: seed &+ 5)
        func alloc(_ n: Int) -> UnsafeMutablePointer<Float> {
            let p = UnsafeMutablePointer<Float>.allocate(capacity: n)
            p.initialize(repeating: 0, count: n)
            return p
        }
        musicL = alloc(Self.chunk); musicR = alloc(Self.chunk)
        mixL = alloc(Self.chunk); mixR = alloc(Self.chunk)
        tmpL = alloc(Self.chunk); tmpR = alloc(Self.chunk)
        delayLenL = Int(sampleRate * 0.41)
        delayLenR = Int(sampleRate * 0.57)
        delayL = alloc(delayLenL); delayR = alloc(delayLenR)
        fbLP_L = OnePoleLP(cutoff: 1800, sampleRate: sampleRate)
        fbLP_R = OnePoleLP(cutoff: 1800, sampleRate: sampleRate)
    }

    deinit {
        for p in [musicL, musicR, mixL, mixR, tmpL, tmpR] { p.deallocate() }
        delayL.deallocate()
        delayR.deallocate()
    }

    private func glide(_ cur: Float, _ tgt: Float, _ k: Float) -> Float {
        let v = cur + (tgt - cur) * k
        return abs(v - tgt) < 1e-4 ? tgt : v
    }

    /// Writes (not adds) `frames` samples. `right` may be nil for a mono output.
    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>?, frames: Int) {
        if let p = params.tryGet() { target = p }
        var done = 0
        while done < frames {
            let n = min(Self.chunk, frames - done)
            let dur = Float(Double(n) / sr)
            let kFast = 1 - exp(-dur / 0.6)
            let kSlow = 1 - exp(-dur / 5.0)    // day/night crossfade takes several seconds
            current.music = glide(current.music, target.music, kFast)
            current.night = glide(current.night, target.night, kSlow)
            current.birds = glide(current.birds, target.birds, kSlow)
            current.crickets = glide(current.crickets, target.crickets, kSlow)
            current.crowd = glide(current.crowd, target.crowd, kFast)

            mixL.update(repeating: 0, count: n)
            mixR.update(repeating: 0, count: n)
            musicL.update(repeating: 0, count: n)
            musicR.update(repeating: 0, count: n)

            let dayGain = current.music * (1 - current.night)
            let nightGain = current.music * current.night
            if dayGain > 0.0005 { day.render(musicL, musicR, frames: n, gain: dayGain, scratchL: tmpL, scratchR: tmpR) }
            if nightGain > 0.0005 { night.render(musicL, musicR, frames: n, gain: nightGain, scratchL: tmpL, scratchR: tmpR) }

            for i in 0..<n {
                let yl = delayL[delayPos % delayLenL]
                let yr = delayR[delayPos % delayLenR]
                delayL[delayPos % delayLenL] = musicL[i] + 0.42 * fbLP_R.process(yr)
                delayR[delayPos % delayLenR] = musicR[i] + 0.42 * fbLP_L.process(yl)
                delayPos += 1
                if delayPos >= delayLenL * delayLenR { delayPos = 0 }
                mixL[i] = musicL[i] + 0.28 * yl
                mixR[i] = musicR[i] + 0.28 * yr
            }

            if current.birds > 0.0005 { birds.render(mixL, mixR, frames: n, gain: current.birds) }
            if current.crickets > 0.0005 { crickets.render(mixL, mixR, frames: n, gain: current.crickets) }
            if current.crowd > 0.0005 { crowd.render(mixL, mixR, frames: n, gain: current.crowd) }

            let outL = left + done
            for i in 0..<n {
                let a = tanhf(mixL[i])
                let b = tanhf(mixR[i])
                if let right {
                    outL[i] = a
                    right[done + i] = b
                } else {
                    outL[i] = 0.5 * (a + b)
                }
            }
            done += n
        }
    }
}
