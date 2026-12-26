import CoreMotion
import Foundation
import SwiftUI

/// Drives physical Shake-to-Develop chemistry using CoreMotion accelerometer + gentle passive development + finger-warm hold boost.
@MainActor
final class ShakeDevelopEngine: ObservableObject {
    @Published var progress: Double = 0.0   // 0.0 (milky fog) -> 1.0 (fully developed)
    @Published var isShaking: Bool = false
    @Published var shakeCount: Int = 0
    @Published var isWarmingWithFinger: Bool = false
    @Published var isComplete: Bool = false

    private let motionManager = CMMotionManager()
    private var timer: Timer?
    private var lastShakeTime: TimeInterval = 0
    private var settings: AppSettings?
    private var onComplete: (() -> Void)?

    func start(settings: AppSettings, onComplete: @escaping () -> Void) {
        stop()
        self.settings = settings
        self.onComplete = onComplete
        self.progress = 0.03
        self.shakeCount = 0
        self.isShaking = false
        self.isWarmingWithFinger = false
        self.isComplete = false

        // Gentle passive chemical development (~14 seconds naturally, or ~2.5s when actively shaking!)
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickPassive()
            }
        }

        // CoreMotion accelerometer shake detector
        if motionManager.isDeviceMotionAvailable {
            motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
            motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
                guard let motion else { return }
                let acc = motion.userAcceleration
                let mag = sqrt(acc.x * acc.x + acc.y * acc.y + acc.z * acc.z)
                Task { @MainActor [weak self] in
                    self?.handleMotionMagnitude(mag)
                }
            }
        } else if motionManager.isAccelerometerAvailable {
            motionManager.accelerometerUpdateInterval = 1.0 / 30.0
            motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
                guard let data else { return }
                let a = data.acceleration
                let mag = abs(sqrt(a.x * a.x + a.y * a.y + a.z * a.z) - 1.0)
                Task { @MainActor [weak self] in
                    self?.handleMotionMagnitude(mag)
                }
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        motionManager.stopDeviceMotionUpdates()
        motionManager.stopAccelerometerUpdates()
        isShaking = false
        isWarmingWithFinger = false
    }

    func triggerManualShakeBoost() {
        applyBoost(amount: 0.16, countShake: true)
    }

    func finishImmediately() {
        progress = 1.0
        completeIfNeeded()
    }

    private func tickPassive() {
        guard !isComplete else { return }
        let baseStep = 0.0036
        let warmBonus = isWarmingWithFinger ? 0.0155 : 0.0
        progress = min(1.0, progress + baseStep + warmBonus)
        if Date().timeIntervalSinceReferenceDate - lastShakeTime > 0.35 {
            isShaking = false
        }
        completeIfNeeded()
    }

    private func handleMotionMagnitude(_ magnitude: Double) {
        guard !isComplete else { return }
        let now = Date().timeIntervalSinceReferenceDate
        if magnitude > 0.72 && (now - lastShakeTime) > 0.14 {
            lastShakeTime = now
            let boost = min(0.14, 0.055 + (magnitude - 0.72) * 0.045)
            applyBoost(amount: boost, countShake: true)
        }
    }

    private func applyBoost(amount: Double, countShake: Bool) {
        guard !isComplete else { return }
        isShaking = true
        if countShake {
            shakeCount += 1
            if let settings {
                HapticsSoundEngine.shared.playShakeTick(settings: settings)
            }
        }
        progress = min(1.0, progress + amount)
        completeIfNeeded()
    }

    private func completeIfNeeded() {
        guard progress >= 1.0, !isComplete else { return }
        isComplete = true
        isShaking = false
        isWarmingWithFinger = false
        stop()
        if let settings {
            HapticsSoundEngine.shared.playDevelopComplete(settings: settings)
        }
        onComplete?()
    }
}
