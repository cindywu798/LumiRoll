import AVFoundation
import Foundation
import UIKit

@MainActor
final class HapticsSoundEngine {
    static let shared = HapticsSoundEngine()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate: Double = 44100.0
    private var isEngineConfigured = false

    private var shutterBuffer: AVAudioPCMBuffer?
    private var dialTickBuffer: AVAudioPCMBuffer?
    private var ejectWhirBuffer: AVAudioPCMBuffer?
    private var countdownBeepBuffer: AVAudioPCMBuffer?
    private var developChimeBuffer: AVAudioPCMBuffer?

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let notificationFeedback = UINotificationFeedbackGenerator()

    private init() {
        prepareBuffers()
    }

    private func ensureAudioReady() {
        guard !isEngineConfigured else {
            if !engine.isRunning {
                try? engine.start()
            }
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.mainMixerNode.outputVolume = 0.72
            try engine.start()
            isEngineConfigured = true
        } catch {
            isEngineConfigured = false
        }
    }

    private func prepareBuffers() {
        shutterBuffer = buildShutterBuffer()
        dialTickBuffer = buildDialTickBuffer()
        ejectWhirBuffer = buildEjectWhirBuffer()
        countdownBeepBuffer = buildCountdownBeepBuffer()
        developChimeBuffer = buildDevelopChimeBuffer()
    }

    private func makeBuffer(duration: Double, generator: (Int, Double) -> Float) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }
        buffer.frameLength = frameCount
        guard let ptr = buffer.floatChannelData?[0] else { return nil }
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            ptr[i] = max(-0.98, min(0.98, generator(i, t)))
        }
        return buffer
    }

    /// Authentic twin-curtain mechanical SLR shutter + mirror slap
    private func buildShutterBuffer() -> AVAudioPCMBuffer? {
        var seed: UInt64 = 0x5A17_9C31
        func nextNoise() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let val = Double((seed >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            return Float(val * 2.0 - 1.0)
        }
        return makeBuffer(duration: 0.16) { _, t in
            let n = nextNoise()
            // First curtain click (t = 0.00 ... 0.025)
            let click1Env = Float(exp(-t * 145.0))
            let click1Body = Float(sin(2.0 * .pi * 240.0 * t)) * Float(exp(-t * 95.0))
            // Second curtain snap at t = 0.055s
            let t2 = max(0.0, t - 0.052)
            let click2Env: Float = t >= 0.052 ? Float(exp(-t2 * 185.0)) : 0.0
            let click2Metal: Float = t >= 0.052 ? Float(sin(2.0 * .pi * 1650.0 * t2)) * click2Env * 0.25 : 0.0
            // Subtle film advance spring settle
            let t3 = max(0.0, t - 0.095)
            let settle: Float = t >= 0.095 ? Float(sin(2.0 * .pi * 480.0 * t3)) * Float(exp(-t3 * 70.0)) * 0.14 : 0.0
            return (n * click1Env * 0.65) + (click1Body * 0.35) + (n * click2Env * 0.45) + click2Metal + settle
        }
    }

    /// Subtle precision aperture / film dial click
    private func buildDialTickBuffer() -> AVAudioPCMBuffer? {
        var seed: UInt64 = 0x1337_CAFE
        func nextNoise() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(Double((seed >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) * 2.0 - 1.0)
        }
        return makeBuffer(duration: 0.025) { _, t in
            let env = Float(exp(-t * 280.0))
            let ping = Float(sin(2.0 * .pi * 2100.0 * t))
            return (ping * 0.22 + nextNoise() * 0.18) * env
        }
    }

    /// Classic instant camera motorized film ejection whir
    private func buildEjectWhirBuffer() -> AVAudioPCMBuffer? {
        var seed: UInt64 = 0x9988_7766
        func nextNoise() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(Double((seed >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) * 2.0 - 1.0)
        }
        return makeBuffer(duration: 0.68) { _, t in
            let fadeIn = Float(min(1.0, t / 0.06))
            let fadeOut = Float(max(0.0, min(1.0, (0.68 - t) / 0.14)))
            let env = fadeIn * fadeOut
            let motorFreq = 195.0 - 28.0 * t
            let gear = sin(2.0 * .pi * motorFreq * t) * 0.45
                + sin(2.0 * .pi * (motorFreq * 2.0) * t) * 0.25
                + sin(2.0 * .pi * (motorFreq * 3.03) * t) * 0.14
            let pulse = 0.72 + 0.28 * sin(2.0 * .pi * 26.0 * t)
            let roller = Double(nextNoise()) * 0.14
            return Float((gear * pulse + roller) * 0.34) * env
        }
    }

    /// Warm analog countdown chime for 4-cut photo booth
    private func buildCountdownBeepBuffer() -> AVAudioPCMBuffer? {
        return makeBuffer(duration: 0.14) { _, t in
            let env = Float(min(1.0, t / 0.008) * exp(-t * 22.0))
            let tone = sin(2.0 * .pi * 880.0 * t) * 0.75 + sin(2.0 * .pi * 1760.0 * t) * 0.18
            return Float(tone * 0.30) * env
        }
    }

    /// Warm darkroom chime when instant photo finishes developing
    private func buildDevelopChimeBuffer() -> AVAudioPCMBuffer? {
        return makeBuffer(duration: 0.55) { _, t in
            let env1 = Float(min(1.0, t / 0.015) * exp(-t * 6.5))
            let t2 = max(0.0, t - 0.08)
            let env2: Float = t >= 0.08 ? Float(min(1.0, t2 / 0.015) * exp(-t2 * 6.0)) : 0.0
            let n1 = Float(sin(2.0 * .pi * 523.25 * t)) * env1 * 0.22 // C5
            let n2 = Float(sin(2.0 * .pi * 659.25 * t2)) * env2 * 0.22 // E5
            let n3 = Float(sin(2.0 * .pi * 783.99 * t2)) * env2 * 0.18 // G5
            return n1 + n2 + n3
        }
    }

    private func play(_ buffer: AVAudioPCMBuffer?, soundEnabled: Bool) {
        guard soundEnabled, let buffer else { return }
        ensureAudioReady()
        guard isEngineConfigured else { return }
        if !player.isPlaying {
            player.play()
        }
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    }

    // MARK: - Public Actions

    func playShutter(settings: AppSettings) {
        if settings.hapticsEnabled {
            rigidImpact.impactOccurred(intensity: 0.95)
        }
        play(shutterBuffer, soundEnabled: settings.soundEnabled)
    }

    func playDialTick(settings: AppSettings) {
        if settings.hapticsEnabled {
            selectionFeedback.selectionChanged()
        }
        play(dialTickBuffer, soundEnabled: settings.soundEnabled)
    }

    func playInstantEject(settings: AppSettings) {
        if settings.hapticsEnabled {
            mediumImpact.impactOccurred(intensity: 0.8)
        }
        play(ejectWhirBuffer, soundEnabled: settings.soundEnabled)
    }

    func playShakeTick(settings: AppSettings) {
        if settings.hapticsEnabled {
            lightImpact.impactOccurred(intensity: 0.55)
        }
    }

    func playCountdownBeep(settings: AppSettings) {
        if settings.hapticsEnabled {
            lightImpact.impactOccurred(intensity: 0.7)
        }
        play(countdownBeepBuffer, soundEnabled: settings.soundEnabled)
    }

    func playDevelopComplete(settings: AppSettings) {
        if settings.hapticsEnabled {
            notificationFeedback.notificationOccurred(.success)
        }
        play(developChimeBuffer, soundEnabled: settings.soundEnabled)
    }

    func playSuccessToast(settings: AppSettings) {
        if settings.hapticsEnabled {
            notificationFeedback.notificationOccurred(.success)
        }
    }

    func playTap(settings: AppSettings) {
        if settings.hapticsEnabled {
            lightImpact.impactOccurred(intensity: 0.45)
        }
    }
}
