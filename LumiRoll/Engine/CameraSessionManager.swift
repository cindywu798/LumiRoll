import AVFoundation
import CoreImage
import Foundation
import SwiftUI
import UIKit

enum CameraFlashSetting: String, CaseIterable, Identifiable {
    case auto
    case on
    case off

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .auto: return "bolt.badge.a.fill"
        case .on: return "bolt.fill"
        case .off: return "bolt.slash"
        }
    }

    var avFlashMode: AVCaptureDevice.FlashMode {
        switch self {
        case .auto: return .auto
        case .on: return .on
        case .off: return .off
        }
    }

    mutating func cycle() {
        switch self {
        case .auto: self = .on
        case .on: self = .off
        case .off: self = .auto
        }
    }
}

/// Non-MainActor hardware capture worker isolating AVCaptureSession and delegate callbacks cleanly.
private final class CameraCaptureWorker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.cindy.LumiRoll.camera.session", qos: .userInitiated)
    private let videoQueue = DispatchQueue(label: "com.cindy.LumiRoll.camera.video", qos: .userInitiated)
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()

    private var currentVideoInput: AVCaptureDeviceInput?
    private var isConfigured = false
    private var lastFrameTimestamp: CFTimeInterval = 0

    private let settingsLock = NSLock()
    private var activeSettings: PhotoEditSettings = .default
    private var photoCompletion: ((UIImage?) -> Void)?

    var onPreviewFrame: ((UIImage) -> Void)?

    func updateFilterSettings(_ settings: PhotoEditSettings) {
        settingsLock.lock()
        activeSettings = settings
        settingsLock.unlock()
    }

    func configureAndStart(useFront: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo

                if let device = self.pickCameraDevice(useFront: useFront),
                   let input = try? AVCaptureDeviceInput(device: device),
                   self.session.canAddInput(input) {
                    self.session.addInput(input)
                    self.currentVideoInput = input
                }

                self.videoOutput.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                ]
                self.videoOutput.alwaysDiscardsLateVideoFrames = true
                self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
                if self.session.canAddOutput(self.videoOutput) {
                    self.session.addOutput(self.videoOutput)
                }

                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                }

                self.applyPortraitOrientation(to: self.videoOutput.connection(with: .video), mirrored: useFront)
                self.session.commitConfiguration()
                self.isConfigured = true
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    func switchCamera(useFront: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            if let existing = self.currentVideoInput {
                self.session.removeInput(existing)
            }
            if let device = self.pickCameraDevice(useFront: useFront),
               let input = try? AVCaptureDeviceInput(device: device),
               self.session.canAddInput(input) {
                self.session.addInput(input)
                self.currentVideoInput = input
            }
            self.applyPortraitOrientation(to: self.videoOutput.connection(with: .video), mirrored: useFront)
            self.session.commitConfiguration()
        }
    }

    func applyExposureBias(_ ev: Float) {
        sessionQueue.async { [weak self] in
            guard let device = self?.currentVideoInput?.device else { return }
            do {
                try device.lockForConfiguration()
                let clamped = max(device.minExposureTargetBias, min(device.maxExposureTargetBias, ev * 1.4))
                device.setExposureTargetBias(clamped, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {
                // Ignore transient hardware lock failure
            }
        }
    }

    func captureHardwarePhoto(
        flashMode: AVCaptureDevice.FlashMode,
        useFront: Bool,
        completion: @escaping (UIImage?) -> Void
    ) {
        sessionQueue.async { [weak self] in
            guard let self else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            guard self.session.isRunning else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            self.photoCompletion = completion
            let photoSettings = AVCapturePhotoSettings()
            if self.photoOutput.supportedFlashModes.contains(flashMode) && !useFront {
                photoSettings.flashMode = flashMode
            }
            if let conn = self.photoOutput.connection(with: .video) {
                self.applyPortraitOrientation(to: conn, mirrored: useFront)
            }
            self.photoOutput.capturePhoto(with: photoSettings, delegate: self)
        }
    }

    private func pickCameraDevice(useFront: Bool) -> AVCaptureDevice? {
        let position: AVCaptureDevice.Position = useFront ? .front : .back
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) {
            return device
        }
        return AVCaptureDevice.default(for: .video)
    }

    private func applyPortraitOrientation(to connection: AVCaptureConnection?, mirrored: Bool) {
        guard let connection else { return }
        if #available(iOS 17.0, *) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        } else {
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }
        if connection.isVideoMirroringSupported {
            connection.isVideoMirrored = mirrored
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = CACurrentMediaTime()
        if now - lastFrameTimestamp < 0.042 { return }
        lastFrameTimestamp = now

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        var ciImage = CIImage(cvPixelBuffer: pixelBuffer)

        let longest = max(ciImage.extent.width, ciImage.extent.height)
        if longest > 720 {
            let scale = 720.0 / longest
            ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        settingsLock.lock()
        let settings = activeSettings
        settingsLock.unlock()

        if let cgImage = FilmEngine.shared.renderPreviewCGImage(from: ciImage, settings: settings) {
            let preview = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
            onPreviewFrame?(preview)
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        var resultImage: UIImage? = nil
        if error == nil, let data = photo.fileDataRepresentation(), let uiImg = UIImage(data: data) {
            resultImage = FilmEngine.shared.normalizedUIImage(uiImg, maxDimension: 2200)
        }
        let cb = photoCompletion
        photoCompletion = nil
        DispatchQueue.main.async {
            cb?(resultImage)
        }
    }
}

/// Manages real-time AVCaptureSession + CoreImage filtered viewfinder, full-resolution capture, and graceful Studio Demo fallback.
@MainActor
final class CameraSessionManager: ObservableObject {
    @Published var livePreviewImage: UIImage?
    @Published var isCameraAuthorized: Bool = false
    @Published var permissionDenied: Bool = false
    @Published var isDemoMode: Bool = false
    @Published var isFrontCamera: Bool = false
    @Published var flashMode: CameraFlashSetting = .auto
    @Published var demoScene: StudioDemoScene = .tokyoNeonRain
    @Published var isCapturing: Bool = false

    private let worker = CameraCaptureWorker()
    private var activeSettings: PhotoEditSettings = .default
    private var cachedDemoBase: [StudioDemoScene: UIImage] = [:]

    init() {
        #if targetEnvironment(simulator)
        self.isDemoMode = true
        #endif
        worker.onPreviewFrame = { [weak self] frame in
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.isDemoMode else { return }
                self.livePreviewImage = frame
            }
        }
    }

    func updateFilterSettings(_ settings: PhotoEditSettings) {
        activeSettings = settings
        worker.updateFilterSettings(settings)
        if !isDemoMode {
            worker.applyExposureBias(Float(settings.exposure))
        } else {
            refreshDemoPreview()
        }
    }

    func setDemoScene(_ scene: StudioDemoScene) {
        demoScene = scene
        if isDemoMode {
            refreshDemoPreview()
        }
    }

    func toggleDemoMode() {
        if !isCameraAuthorized && !isDemoMode {
            isDemoMode = true
            refreshDemoPreview()
            return
        }
        isDemoMode.toggle()
        if isDemoMode {
            worker.stop()
            refreshDemoPreview()
        } else {
            startIfNeeded()
        }
    }

    func startIfNeeded() {
        #if targetEnvironment(simulator)
        isDemoMode = true
        refreshDemoPreview()
        return
        #else
        if isDemoMode {
            refreshDemoPreview()
            return
        }
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            isCameraAuthorized = true
            permissionDenied = false
            worker.configureAndStart(useFront: isFrontCamera)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isCameraAuthorized = granted
                    self.permissionDenied = !granted
                    if granted {
                        self.isDemoMode = false
                        self.worker.configureAndStart(useFront: self.isFrontCamera)
                    } else {
                        self.isDemoMode = true
                        self.refreshDemoPreview()
                    }
                }
            }
        case .denied, .restricted:
            isCameraAuthorized = false
            permissionDenied = true
            isDemoMode = true
            refreshDemoPreview()
        @unknown default:
            isDemoMode = true
            refreshDemoPreview()
        }
        #endif
    }

    func stopSession() {
        worker.stop()
    }

    func flipCamera() {
        isFrontCamera.toggle()
        guard !isDemoMode, isCameraAuthorized else {
            let all = StudioDemoScene.allCases
            if let idx = all.firstIndex(of: demoScene) {
                demoScene = all[(idx + 1) % all.count]
                refreshDemoPreview()
            }
            return
        }
        worker.switchCamera(useFront: isFrontCamera)
    }

    func refreshDemoPreview() {
        let scene = demoScene
        let settings = activeSettings
        let base: UIImage
        if let cached = cachedDemoBase[scene] {
            base = cached
        } else {
            let generated = FilmEngine.shared.generateStudioScene(scene, size: CGSize(width: 720, height: 960))
            cachedDemoBase[scene] = generated
            base = generated
        }
        Task.detached(priority: .userInitiated) {
            let developed = FilmEngine.shared.developUIImage(base, settings: settings, maxDimension: 720, includeDateStamp: false)
            await MainActor.run { [weak self] in
                self?.livePreviewImage = developed
            }
        }
    }

    /// Captures a high-resolution frame, crops to ratio, and develops it with the active analog emulsion.
    func capturePhoto(
        settings: PhotoEditSettings,
        aspectRatio: CameraAspectRatio
    ) async -> (raw: UIImage, developed: UIImage)? {
        guard !isCapturing else { return nil }
        isCapturing = true
        defer { isCapturing = false }

        let rawImage: UIImage?
        if isDemoMode || !isCameraAuthorized {
            rawImage = FilmEngine.shared.generateStudioScene(demoScene, size: CGSize(width: 1200, height: 1600))
        } else {
            let flash = flashMode.avFlashMode
            let front = isFrontCamera
            let hwPhoto = await withCheckedContinuation { continuation in
                worker.captureHardwarePhoto(flashMode: flash, useFront: front) { img in
                    continuation.resume(returning: img)
                }
            }
            rawImage = hwPhoto ?? FilmEngine.shared.generateStudioScene(demoScene, size: CGSize(width: 1200, height: 1600))
        }

        guard let source = rawImage else { return nil }
        let cropped = FilmEngine.shared.cropToAspect(source, ratio: aspectRatio)
        let developed = await Task.detached(priority: .userInitiated) {
            FilmEngine.shared.developUIImage(
                cropped,
                settings: settings,
                maxDimension: 1800,
                includeDateStamp: true,
                date: Date()
            )
        }.value

        return (cropped, developed)
    }
}
