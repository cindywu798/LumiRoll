import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Metal
import UIKit

/// GPU-accelerated 100% on-device analog film emulation, halation bloom, frame studio, 4-cut strip, and contact sheet renderer.
final class FilmEngine: @unchecked Sendable {
    static let shared = FilmEngine()

    let ciContext: CIContext

    private init() {
        if let device = MTLCreateSystemDefaultDevice() {
            self.ciContext = CIContext(mtlDevice: device, options: [
                .cacheIntermediates: false,
                .priorityRequestLow: false
            ])
        } else {
            self.ciContext = CIContext(options: [.useSoftwareRenderer: false])
        }
    }

    // MARK: - EXIF Orientation Helpers

    func cgOrientation(from uiOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch uiOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    func normalizedUIImage(_ image: UIImage, maxDimension: CGFloat? = nil) -> UIImage {
        let origSize = image.size
        guard origSize.width > 0, origSize.height > 0 else { return image }

        var targetSize = origSize
        if let maxDim = maxDimension {
            let longest = max(origSize.width, origSize.height)
            if longest > maxDim {
                let scale = maxDim / longest
                targetSize = CGSize(width: round(origSize.width * scale), height: round(origSize.height * scale))
            }
        }

        if image.imageOrientation == .up && targetSize == origSize {
            return image
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    func cropToAspect(_ image: UIImage, ratio: CameraAspectRatio) -> UIImage {
        let norm = normalizedUIImage(image)
        let w = norm.size.width
        let h = norm.size.height
        guard w > 0, h > 0 else { return norm }

        let targetRatio = ratio.numericRatio
        let currentRatio = w / h
        var cropRect = CGRect(x: 0, y: 0, width: w, height: h)

        if abs(currentRatio - targetRatio) > 0.01 {
            if currentRatio > targetRatio {
                let newW = h * targetRatio
                cropRect = CGRect(x: (w - newW) * 0.5, y: 0, width: newW, height: h)
            } else {
                let newH = w / targetRatio
                cropRect = CGRect(x: 0, y: (h - newH) * 0.5, width: w, height: newH)
            }
        }

        guard let cg = norm.cgImage?.cropping(to: cropRect.integral) else { return norm }
        return UIImage(cgImage: cg, scale: 1.0, orientation: .up)
    }

    // MARK: - Core Analog Emulsion Pipeline (Real-time & Full-Res)

    func developCIImage(
        _ input: CIImage,
        settings: PhotoEditSettings,
        isLivePreview: Bool = false
    ) -> CIImage {
        let extent = input.extent
        guard extent.width > 0, extent.height > 0 else { return input }

        var image = input

        // 1. Exposure Compensation
        if abs(settings.exposure) > 0.01,
           let expFilter = CIFilter(name: "CIExposureAdjust") {
            expFilter.setValue(image, forKey: kCIInputImageKey)
            expFilter.setValue(settings.exposure * 1.15, forKey: kCIInputEVKey)
            if let out = expFilter.outputImage { image = out }
        }

        // 2. Signature Film Emulsion Color Science
        image = applyFilmStock(settings.stock, to: image)

        // 3. Fine Warmth / Temperature Adjustment
        if abs(settings.warmth) > 0.01,
           let tempFilter = CIFilter(name: "CITemperatureAndTint") {
            let targetTemp = 6500.0 - settings.warmth * 1600.0
            let targetTint = settings.warmth * 14.0
            tempFilter.setValue(image, forKey: kCIInputImageKey)
            tempFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            tempFilter.setValue(CIVector(x: targetTemp, y: targetTint), forKey: "inputTargetNeutral")
            if let out = tempFilter.outputImage { image = out }
        }

        // 4. True Red Halation / Soft Mist Highlight Bloom
        if settings.halation > 0.03 {
            image = applyHalation(
                to: image,
                extent: extent,
                intensity: settings.halation,
                isNeonRed: settings.stock == .neon800T || settings.stock == .sunset27,
                isLivePreview: isLivePreview
            )
        }

        // 5. Vintage Lens Vignette
        if settings.vignette > 0.02,
           let vig = CIFilter(name: "CIVignette") {
            vig.setValue(image, forKey: kCIInputImageKey)
            vig.setValue(settings.vignette * 1.45, forKey: kCIInputIntensityKey)
            vig.setValue(1.55, forKey: kCIInputRadiusKey)
            if let out = vig.outputImage { image = out }
        }

        // 6. Organic Film Grain (Luminance Monochrome Soft-Light)
        if settings.grain > 0.02 {
            image = applyFilmGrain(
                to: image,
                extent: extent,
                intensity: settings.grain,
                isLivePreview: isLivePreview
            )
        }

        // 7. Optical Light Leak Overlay (Full-res or Live Preview)
        if settings.lightLeak > 0.02 {
            image = applyLightLeak(
                to: image,
                extent: extent,
                style: settings.lightLeakStyle,
                intensity: settings.lightLeak
            )
        }

        return image.cropped(to: extent)
    }

    func developUIImage(
        _ source: UIImage,
        settings: PhotoEditSettings,
        maxDimension: CGFloat = 1800,
        includeDateStamp: Bool = true,
        date: Date = Date()
    ) -> UIImage {
        let prepared = normalizedUIImage(source, maxDimension: maxDimension)
        guard let ciInput = CIImage(image: prepared) else { return prepared }

        let gradedCI = developCIImage(ciInput, settings: settings, isLivePreview: false)
        guard let cg = ciContext.createCGImage(gradedCI, from: gradedCI.extent) else {
            return prepared
        }

        var finalImage = UIImage(cgImage: cg, scale: 1.0, orientation: .up)

        if includeDateStamp, let stampText = settings.dateStamp.formatted(date: date) {
            finalImage = burnQuartzDateStamp(onto: finalImage, text: stampText, style: settings.dateStamp)
        }

        return finalImage
    }

    func renderPreviewCGImage(
        from ciImage: CIImage,
        settings: PhotoEditSettings
    ) -> CGImage? {
        let processed = developCIImage(ciImage, settings: settings, isLivePreview: true)
        return ciContext.createCGImage(processed, from: processed.extent)
    }

    // MARK: - Emulsion Recipes

    private func applyFilmStock(_ stock: FilmStock, to input: CIImage) -> CIImage {
        var img = input

        switch stock {
        case .solar400:
            // Warm golden skin tones, creamy lifted blacks, soft sunlit highlights
            img = applyColorMatrix(
                img,
                r: CIVector(x: 1.05, y: 0.03, z: -0.01, w: 0),
                g: CIVector(x: 0.01, y: 1.01, z: 0.01, w: 0),
                b: CIVector(x: -0.02, y: 0.02, z: 0.90, w: 0),
                bias: CIVector(x: 0.022, y: 0.014, z: 0.008, w: 0)
            )
            img = applyToneCurve(img, p0: (0.0, 0.035), p1: (0.24, 0.24), p2: (0.52, 0.54), p3: (0.78, 0.81), p4: (1.0, 0.97))
            img = applyColorControls(img, saturation: 1.08, contrast: 1.04, brightness: 0.01)

        case .kyoto400:
            // Crisp Japanese jade/emerald shadows, clean airy highlights, soft mint sky
            img = applyColorMatrix(
                img,
                r: CIVector(x: 0.96, y: 0.02, z: 0.00, w: 0),
                g: CIVector(x: 0.01, y: 1.04, z: 0.02, w: 0),
                b: CIVector(x: 0.00, y: 0.04, z: 1.02, w: 0),
                bias: CIVector(x: 0.004, y: 0.024, z: 0.020, w: 0)
            )
            img = applyToneCurve(img, p0: (0.0, 0.04), p1: (0.25, 0.23), p2: (0.50, 0.53), p3: (0.76, 0.82), p4: (1.0, 0.98))
            img = applyColorControls(img, saturation: 1.05, contrast: 1.06, brightness: 0.01)

        case .neon800T:
            // Tungsten-balanced cinema night stock: deep cobalt/teal shadows, punchy neon highlights
            img = applyColorMatrix(
                img,
                r: CIVector(x: 1.04, y: -0.02, z: 0.02, w: 0),
                g: CIVector(x: -0.01, y: 1.01, z: 0.04, w: 0),
                b: CIVector(x: 0.00, y: 0.05, z: 1.12, w: 0),
                bias: CIVector(x: -0.015, y: 0.008, z: 0.036, w: 0)
            )
            img = applyToneCurve(img, p0: (0.0, 0.02), p1: (0.22, 0.18), p2: (0.50, 0.51), p3: (0.77, 0.83), p4: (1.0, 0.98))
            img = applyColorControls(img, saturation: 1.18, contrast: 1.12, brightness: -0.01)

        case .cyber98:
            // Late-90s compact CCD sensor: cool electric cyan cast, punchy highlights, crisp micro-contrast
            img = applyColorMatrix(
                img,
                r: CIVector(x: 0.94, y: 0.01, z: 0.03, w: 0),
                g: CIVector(x: 0.00, y: 1.02, z: 0.05, w: 0),
                b: CIVector(x: 0.02, y: 0.04, z: 1.10, w: 0),
                bias: CIVector(x: 0.005, y: 0.012, z: 0.028, w: 0)
            )
            img = applyToneCurve(img, p0: (0.0, 0.02), p1: (0.22, 0.21), p2: (0.50, 0.54), p3: (0.76, 0.84), p4: (1.0, 1.0))
            img = applyColorControls(img, saturation: 1.15, contrast: 1.14, brightness: 0.02)

        case .chungking2046:
            // Wong Kar-wai cinema palette: rich moody emerald shadows + warm amber/gold midtones
            img = applyColorMatrix(
                img,
                r: CIVector(x: 1.06, y: 0.04, z: -0.04, w: 0),
                g: CIVector(x: 0.02, y: 1.05, z: 0.00, w: 0),
                b: CIVector(x: -0.04, y: 0.03, z: 0.84, w: 0),
                bias: CIVector(x: -0.010, y: 0.026, z: 0.014, w: 0)
            )
            img = applyToneCurve(img, p0: (0.0, 0.018), p1: (0.24, 0.19), p2: (0.50, 0.49), p3: (0.76, 0.80), p4: (1.0, 0.95))
            img = applyColorControls(img, saturation: 1.14, contrast: 1.15, brightness: -0.02)

        case .noir400:
            // Rich silver gelatin black & white with deep ink blacks & luminous highlights
            if let mono = CIFilter(name: "CIPhotoEffectMono") {
                mono.setValue(img, forKey: kCIInputImageKey)
                if let out = mono.outputImage { img = out }
            }
            img = applyToneCurve(img, p0: (0.0, 0.025), p1: (0.24, 0.18), p2: (0.50, 0.50), p3: (0.76, 0.83), p4: (1.0, 0.97))
            img = applyColorControls(img, saturation: 0.0, contrast: 1.18, brightness: 0.0)

        case .instant72:
            // Classic integral instant print: dreamy milky shadow fade, soft teal lows, warm creamy highs
            img = applyColorMatrix(
                img,
                r: CIVector(x: 1.02, y: 0.04, z: -0.01, w: 0),
                g: CIVector(x: 0.01, y: 1.00, z: 0.03, w: 0),
                b: CIVector(x: -0.01, y: 0.04, z: 0.94, w: 0),
                bias: CIVector(x: 0.032, y: 0.040, z: 0.038, w: 0)
            )
            img = applyToneCurve(img, p0: (0.0, 0.075), p1: (0.25, 0.27), p2: (0.50, 0.53), p3: (0.76, 0.79), p4: (1.0, 0.94))
            img = applyColorControls(img, saturation: 0.92, contrast: 0.95, brightness: 0.01)

        case .sunset27:
            // Punchy warm 35mm disposable flash camera with vibrant oranges & nostalgic contrast
            img = applyColorMatrix(
                img,
                r: CIVector(x: 1.10, y: 0.05, z: -0.02, w: 0),
                g: CIVector(x: 0.02, y: 0.98, z: 0.00, w: 0),
                b: CIVector(x: -0.03, y: 0.01, z: 0.86, w: 0),
                bias: CIVector(x: 0.024, y: 0.010, z: 0.002, w: 0)
            )
            img = applyToneCurve(img, p0: (0.0, 0.03), p1: (0.23, 0.21), p2: (0.50, 0.53), p3: (0.75, 0.82), p4: (1.0, 0.97))
            img = applyColorControls(img, saturation: 1.16, contrast: 1.10, brightness: 0.01)
        }

        return img
    }

    private func applyColorMatrix(
        _ input: CIImage,
        r: CIVector,
        g: CIVector,
        b: CIVector,
        bias: CIVector
    ) -> CIImage {
        guard let f = CIFilter(name: "CIColorMatrix") else { return input }
        f.setValue(input, forKey: kCIInputImageKey)
        f.setValue(r, forKey: "inputRVector")
        f.setValue(g, forKey: "inputGVector")
        f.setValue(b, forKey: "inputBVector")
        f.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        f.setValue(bias, forKey: "inputBiasVector")
        return f.outputImage ?? input
    }

    private func applyColorControls(
        _ input: CIImage,
        saturation: Double,
        contrast: Double,
        brightness: Double
    ) -> CIImage {
        guard let f = CIFilter(name: "CIColorControls") else { return input }
        f.setValue(input, forKey: kCIInputImageKey)
        f.setValue(saturation, forKey: kCIInputSaturationKey)
        f.setValue(contrast, forKey: kCIInputContrastKey)
        f.setValue(brightness, forKey: kCIInputBrightnessKey)
        return f.outputImage ?? input
    }

    private func applyToneCurve(
        _ input: CIImage,
        p0: (CGFloat, CGFloat),
        p1: (CGFloat, CGFloat),
        p2: (CGFloat, CGFloat),
        p3: (CGFloat, CGFloat),
        p4: (CGFloat, CGFloat)
    ) -> CIImage {
        guard let f = CIFilter(name: "CIToneCurve") else { return input }
        f.setValue(input, forKey: kCIInputImageKey)
        f.setValue(CIVector(x: p0.0, y: p0.1), forKey: "inputPoint0")
        f.setValue(CIVector(x: p1.0, y: p1.1), forKey: "inputPoint1")
        f.setValue(CIVector(x: p2.0, y: p2.1), forKey: "inputPoint2")
        f.setValue(CIVector(x: p3.0, y: p3.1), forKey: "inputPoint3")
        f.setValue(CIVector(x: p4.0, y: p4.1), forKey: "inputPoint4")
        return f.outputImage ?? input
    }

    /// Authentic crimson-amber Halation / Black-Mist highlight bloom
    private func applyHalation(
        to input: CIImage,
        extent: CGRect,
        intensity: Double,
        isNeonRed: Bool,
        isLivePreview: Bool
    ) -> CIImage {
        // Isolate highlights above ~0.72 luminance
        guard let threshold = CIFilter(name: "CIColorMatrix") else { return input }
        threshold.setValue(input, forKey: kCIInputImageKey)
        threshold.setValue(CIVector(x: 3.4, y: 0, z: 0, w: 0), forKey: "inputRVector")
        threshold.setValue(CIVector(x: 0, y: 3.4, z: 0, w: 0), forKey: "inputGVector")
        threshold.setValue(CIVector(x: 0, y: 0, z: 3.4, w: 0), forKey: "inputBVector")
        threshold.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        threshold.setValue(CIVector(x: -2.45, y: -2.45, z: -2.45, w: 0), forKey: "inputBiasVector")

        guard var bright = threshold.outputImage else { return input }

        // Clamp negative values to 0
        if let clamp = CIFilter(name: "CIColorClamp") {
            clamp.setValue(bright, forKey: kCIInputImageKey)
            clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
            clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
            if let out = clamp.outputImage { bright = out }
        }

        // Tint crimson-orange for tungsten halation OR warm golden-ivory for black-mist bloom
        let strength = CGFloat(intensity) * (isNeonRed ? 0.72 : 0.42)
        let rGain: CGFloat = isNeonRed ? strength * 1.15 : strength * 0.95
        let gGain: CGFloat = isNeonRed ? strength * 0.30 : strength * 0.72
        let bGain: CGFloat = isNeonRed ? strength * 0.14 : strength * 0.56
        bright = applyColorMatrix(
            bright,
            r: CIVector(x: rGain, y: 0, z: 0, w: 0),
            g: CIVector(x: 0, y: gGain, z: 0, w: 0),
            b: CIVector(x: 0, y: 0, z: bGain, w: 0),
            bias: CIVector(x: 0, y: 0, z: 0, w: 0)
        )

        // Spread glow radius proportional to image size
        let radius = max(6.0, min(extent.width, extent.height) * (isLivePreview ? 0.018 : 0.026))
        guard let blur = CIFilter(name: "CIGaussianBlur") else { return input }
        blur.setValue(bright.clampedToExtent(), forKey: kCIInputImageKey)
        blur.setValue(radius, forKey: kCIInputRadiusKey)
        guard let glow = blur.outputImage?.cropped(to: extent) else { return input }

        guard let blend = CIFilter(name: "CIScreenBlendMode") else { return input }
        blend.setValue(glow, forKey: kCIInputImageKey)
        blend.setValue(input, forKey: kCIInputBackgroundImageKey)
        return blend.outputImage?.cropped(to: extent) ?? input
    }

    /// Organic monochrome analog film grain via CIRandomGenerator + soft light
    private func applyFilmGrain(
        to input: CIImage,
        extent: CGRect,
        intensity: Double,
        isLivePreview: Bool
    ) -> CIImage {
        guard let random = CIFilter(name: "CIRandomGenerator")?.outputImage else { return input }

        // Scale grain slightly larger so it reads as authentic 35mm silver halide crystals rather than pixel noise
        let grainScale: CGFloat = isLivePreview ? 1.15 : max(1.0, min(extent.width, extent.height) / 680.0)
        let scaledNoise = random
            .transformed(by: CGAffineTransform(scaleX: grainScale, y: grainScale))
            .cropped(to: extent)

        // Convert color noise to monochrome luminance centered at 0.5 gray with intensity-controlled alpha
        let alpha = CGFloat(min(0.42, intensity * 0.36))
        guard let monoMatrix = CIFilter(name: "CIColorMatrix") else { return input }
        monoMatrix.setValue(scaledNoise, forKey: kCIInputImageKey)
        monoMatrix.setValue(CIVector(x: 0.33, y: 0.34, z: 0.33, w: 0), forKey: "inputRVector")
        monoMatrix.setValue(CIVector(x: 0.33, y: 0.34, z: 0.33, w: 0), forKey: "inputGVector")
        monoMatrix.setValue(CIVector(x: 0.33, y: 0.34, z: 0.33, w: 0), forKey: "inputBVector")
        monoMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: alpha), forKey: "inputAVector")
        monoMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")

        guard let grainLayer = monoMatrix.outputImage?.cropped(to: extent),
              let blend = CIFilter(name: "CISoftLightBlendMode") else {
            return input
        }
        blend.setValue(grainLayer, forKey: kCIInputImageKey)
        blend.setValue(input, forKey: kCIInputBackgroundImageKey)
        return blend.outputImage?.cropped(to: extent) ?? input
    }

    /// Procedural optical light leaks composited via Screen blend
    private func applyLightLeak(
        to input: CIImage,
        extent: CGRect,
        style: LightLeakStyle,
        intensity: Double
    ) -> CIImage {
        let leakSize = CGSize(width: 240, height: max(120, round(240 * extent.height / max(1, extent.width))))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: leakSize, format: format)
        let leakImg = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor.black.cgColor)
            cg.fill(CGRect(origin: .zero, size: leakSize))

            let w = leakSize.width
            let h = leakSize.height
            let a = CGFloat(min(1.0, intensity))

            func drawRadial(center: CGPoint, radius: CGFloat, colors: [UIColor]) {
                let cfColors = colors.map { $0.cgColor } as CFArray
                guard let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cfColors, locations: nil) else { return }
                cg.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
            }

            switch style {
            case .amberCorner:
                drawRadial(
                    center: CGPoint(x: w * 0.94, y: h * 0.14),
                    radius: max(w, h) * 0.72,
                    colors: [
                        UIColor(red: 1.0, green: 0.42, blue: 0.08, alpha: 0.85 * a),
                        UIColor(red: 0.98, green: 0.20, blue: 0.05, alpha: 0.36 * a),
                        UIColor.clear
                    ]
                )
                drawRadial(
                    center: CGPoint(x: w * 0.05, y: h * 0.88),
                    radius: max(w, h) * 0.44,
                    colors: [
                        UIColor(red: 1.0, green: 0.65, blue: 0.22, alpha: 0.55 * a),
                        UIColor.clear
                    ]
                )
            case .rubyFlare:
                drawRadial(
                    center: CGPoint(x: w * 0.04, y: h * 0.50),
                    radius: max(w, h) * 0.62,
                    colors: [
                        UIColor(red: 1.0, green: 0.14, blue: 0.18, alpha: 0.88 * a),
                        UIColor(red: 0.95, green: 0.35, blue: 0.12, alpha: 0.34 * a),
                        UIColor.clear
                    ]
                )
            case .warmRibbon:
                let colors = [
                    UIColor(red: 1.0, green: 0.34, blue: 0.08, alpha: 0.85 * a).cgColor,
                    UIColor(red: 1.0, green: 0.68, blue: 0.20, alpha: 0.42 * a).cgColor,
                    UIColor.clear.cgColor
                ] as CFArray
                if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.26, 0.65]) {
                    cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: w * 0.65, y: h * 0.25), options: [])
                }
            case .prismEdge:
                drawRadial(
                    center: CGPoint(x: w * 0.88, y: h * 0.82),
                    radius: max(w, h) * 0.56,
                    colors: [
                        UIColor(red: 1.0, green: 0.26, blue: 0.55, alpha: 0.65 * a),
                        UIColor(red: 0.98, green: 0.75, blue: 0.20, alpha: 0.38 * a),
                        UIColor(red: 0.20, green: 0.85, blue: 0.78, alpha: 0.22 * a),
                        UIColor.clear
                    ]
                )
            case .cyanGlow:
                drawRadial(
                    center: CGPoint(x: w * 0.14, y: h * 0.16),
                    radius: max(w, h) * 0.60,
                    colors: [
                        UIColor(red: 0.22, green: 0.82, blue: 1.0, alpha: 0.70 * a),
                        UIColor(red: 0.54, green: 0.38, blue: 1.0, alpha: 0.32 * a),
                        UIColor.clear
                    ]
                )
            case .vintageBurn:
                drawRadial(
                    center: CGPoint(x: w * 0.5, y: h * 0.04),
                    radius: max(w, h) * 0.58,
                    colors: [
                        UIColor(red: 1.0, green: 0.76, blue: 0.42, alpha: 0.75 * a),
                        UIColor(red: 0.85, green: 0.38, blue: 0.14, alpha: 0.28 * a),
                        UIColor.clear
                    ]
                )
            }
        }

        guard let ciLeakRaw = CIImage(image: leakImg) else { return input }
        let sx = extent.width / max(1, ciLeakRaw.extent.width)
        let sy = extent.height / max(1, ciLeakRaw.extent.height)
        let scaledLeak = ciLeakRaw
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
            .cropped(to: extent)

        guard let blend = CIFilter(name: "CIScreenBlendMode") else { return input }
        blend.setValue(scaledLeak, forKey: kCIInputImageKey)
        blend.setValue(input, forKey: kCIInputBackgroundImageKey)
        return blend.outputImage?.cropped(to: extent) ?? input
    }

    // MARK: - Quartz LED Orange Date Stamp

    func burnQuartzDateStamp(onto image: UIImage, text: String, style: DateStampStyle) -> UIImage {
        let size = image.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            image.draw(in: CGRect(origin: .zero, size: size))
            let cg = ctx.cgContext

            let baseDim = min(size.width, size.height)
            let fontSize = max(18, baseDim * 0.038)
            let font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)

            let color: UIColor = (style == .digicamY2K)
                ? UIColor(red: 1.0, green: 0.78, blue: 0.28, alpha: 0.94)
                : UIColor(red: 1.0, green: 0.42, blue: 0.16, alpha: 0.95)

            let glowColor: UIColor = (style == .digicamY2K)
                ? UIColor(red: 1.0, green: 0.58, blue: 0.08, alpha: 0.85)
                : UIColor(red: 1.0, green: 0.22, blue: 0.06, alpha: 0.90)

            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .kern: fontSize * 0.10
            ]
            let attrStr = NSAttributedString(string: text, attributes: attrs)
            let textSize = attrStr.size()

            let padX = size.width * 0.055
            let padY = size.height * 0.048
            let origin = CGPoint(x: size.width - textSize.width - padX, y: size.height - textSize.height - padY)

            cg.saveGState()
            cg.setShadow(offset: .zero, blur: fontSize * 0.42, color: glowColor.cgColor)
            attrStr.draw(at: origin)
            cg.setShadow(offset: .zero, blur: fontSize * 0.14, color: color.cgColor)
            attrStr.draw(at: origin)
            cg.restoreGState()
        }
    }

    // MARK: - 6 Viral Export Frame Templates

    func renderFramedExport(
        developedPhoto: UIImage,
        template: ExportFrameTemplate,
        stock: FilmStock,
        instantPaper: InstantPaperTheme = .classicCream,
        caption: String = "",
        cinemaSubtitlePrimary: String = "Some moments stay golden forever.",
        cinemaSubtitleSecondary: String = "有些瞬间，永远停在那一格胶片里。",
        date: Date = Date()
    ) -> UIImage {
        let photo = normalizedUIImage(developedPhoto, maxDimension: 1800)

        switch template {
        case .rawFilm:
            return photo

        case .instantCard:
            return renderInstantPrintCard(
                photo: photo,
                paper: instantPaper,
                caption: caption,
                stock: stock,
                date: date
            )

        case .sprocket35mm:
            return render35mmSprocketFrame(photo: photo, stock: stock, date: date)

        case .cinemaLetterbox:
            return renderCinemaLetterbox(
                photo: photo,
                primaryLine: cinemaSubtitlePrimary,
                secondaryLine: cinemaSubtitleSecondary,
                stock: stock
            )

        case .museumExif:
            return renderMuseumExifFrame(photo: photo, stock: stock, caption: caption, date: date)

        case .y2kDigicam:
            return renderY2KDigicamFrame(photo: photo, stock: stock, date: date)
        }
    }

    func renderInstantPrintCard(
        photo: UIImage,
        paper: InstantPaperTheme,
        caption: String,
        stock: FilmStock,
        date: Date = Date()
    ) -> UIImage {
        let canvasW: CGFloat = 1200
        let sidePad: CGFloat = 72
        let topPad: CGFloat = 78
        let photoSide: CGFloat = canvasW - sidePad * 2 // 1056
        let bottomPad: CGFloat = 290
        let canvasH: CGFloat = topPad + photoSide + bottomPad // 1424

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            let bounds = CGRect(x: 0, y: 0, width: canvasW, height: canvasH)
            cg.setFillColor(paper.paperColor.cgColor)
            cg.fill(bounds)

            // Decorative subtle paper patterns for specialty collectible papers
            if paper == .cafeStripe {
                cg.setStrokeColor(paper.accentColor.withAlphaComponent(0.11).cgColor)
                cg.setLineWidth(2)
                for x in stride(from: CGFloat(0), through: canvasW, by: 48) {
                    cg.move(to: CGPoint(x: x, y: 0))
                    cg.addLine(to: CGPoint(x: x, y: canvasH))
                }
                for y in stride(from: CGFloat(0), through: canvasH, by: 48) {
                    cg.move(to: CGPoint(x: 0, y: y))
                    cg.addLine(to: CGPoint(x: canvasW, y: y))
                }
                cg.strokePath()
            } else if paper == .starlightGold {
                let borderRect = bounds.insetBy(dx: 24, dy: 24)
                cg.setStrokeColor(paper.accentColor.withAlphaComponent(0.55).cgColor)
                cg.setLineWidth(3)
                cg.stroke(borderRect)
            }

            // Inner recessed photo well
            let photoRect = CGRect(x: sidePad, y: topPad, width: photoSide, height: photoSide)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 3), blur: 10, color: UIColor.black.withAlphaComponent(0.18).cgColor)
            cg.setFillColor(UIColor.black.cgColor)
            cg.fill(photoRect)
            cg.restoreGState()

            drawAspectFill(photo, in: photoRect, context: cg)

            // Subtle inner glossy bevel around instant print opening
            cg.setStrokeColor(UIColor.black.withAlphaComponent(0.22).cgColor)
            cg.setLineWidth(3)
            cg.stroke(photoRect)

            // Handwritten-feel caption + date footer
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy.MM.dd"
            let dateStr = df.string(from: date)

            let displayCaption = caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "LumiRoll · \(stock.code)"
                : caption

            let captionFont = UIFont(name: "MarkerFelt-Thin", size: 48)
                ?? UIFont.italicSystemFont(ofSize: 44)
            let captionAttrs: [NSAttributedString.Key: Any] = [
                .font: captionFont,
                .foregroundColor: paper.inkColor
            ]
            let capStr = NSAttributedString(string: displayCaption, attributes: captionAttrs)
            let capSize = capStr.size()
            let capY = photoRect.maxY + 74
            capStr.draw(at: CGPoint(x: max(sidePad, (canvasW - capSize.width) * 0.5), y: capY))

            let metaFont = UIFont.monospacedSystemFont(ofSize: 24, weight: .medium)
            let metaAttrs: [NSAttributedString.Key: Any] = [
                .font: metaFont,
                .foregroundColor: paper.accentColor.withAlphaComponent(0.85),
                .kern: 3.0
            ]
            let metaText = "\(dateStr)   ·   \(stock.code)"
            let metaStr = NSAttributedString(string: metaText, attributes: metaAttrs)
            let metaSize = metaStr.size()
            metaStr.draw(at: CGPoint(x: (canvasW - metaSize.width) * 0.5, y: canvasH - 86))
        }
    }

    private func render35mmSprocketFrame(photo: UIImage, stock: FilmStock, date: Date) -> UIImage {
        let canvasW: CGFloat = 1440
        let canvasH: CGFloat = 1120
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(red: 0.06, green: 0.055, blue: 0.052, alpha: 1.0).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            // Draw authentic 35mm rounded sprocket perforations top and bottom
            let holeW: CGFloat = 54
            let holeH: CGFloat = 78
            let holeCount = 11
            let spacing = (canvasW - 80) / CGFloat(holeCount)
            cg.setFillColor(UIColor(red: 0.94, green: 0.92, blue: 0.88, alpha: 1.0).cgColor)
            for i in 0..<holeCount {
                let hx = 40 + CGFloat(i) * spacing + (spacing - holeW) * 0.5
                let topRect = CGRect(x: hx, y: 36, width: holeW, height: holeH)
                let botRect = CGRect(x: hx, y: canvasH - 36 - holeH, width: holeW, height: holeH)
                cg.addPath(UIBezierPath(roundedRect: topRect, cornerRadius: 12).cgPath)
                cg.addPath(UIBezierPath(roundedRect: botRect, cornerRadius: 12).cgPath)
            }
            cg.fillPath()

            // Main film exposure frame
            let frameRect = CGRect(x: 78, y: 174, width: canvasW - 156, height: canvasH - 348)
            drawAspectFill(photo, in: frameRect, context: cg)

            // Amber glowing negative edge markings
            let edgeColor = UIColor(red: 0.98, green: 0.56, blue: 0.20, alpha: 0.92)
            let edgeFont = UIFont.monospacedSystemFont(ofSize: 24, weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [.font: edgeFont, .foregroundColor: edgeColor, .kern: 3.5]

            let topMark = NSAttributedString(string: "LUMIROLL  \(stock.code)   ▶   24A", attributes: attrs)
            topMark.draw(at: CGPoint(x: 84, y: 132))

            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy · MM · dd"
            let botMark = NSAttributedString(string: "SAFETY FILM 5063   ·   \(df.string(from: date))   ·   25", attributes: attrs)
            botMark.draw(at: CGPoint(x: 84, y: canvasH - 162))
        }
    }

    private func renderCinemaLetterbox(
        photo: UIImage,
        primaryLine: String,
        secondaryLine: String,
        stock: FilmStock
    ) -> UIImage {
        let canvasW: CGFloat = 1600
        let canvasH: CGFloat = 1200 // Classic 4:3 post containing a 2.39:1 widescreen strip
        let stripH: CGFloat = 670
        let stripY: CGFloat = (canvasH - stripH) * 0.5 - 16

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(red: 0.04, green: 0.04, blue: 0.045, alpha: 1.0).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            let frameRect = CGRect(x: 0, y: stripY, width: canvasW, height: stripH)
            drawAspectFill(photo, in: frameRect, context: cg)

            // Subtle cinema bottom gradient for crisp subtitle legibility
            let gradColors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.55).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: gradColors, locations: [0, 1]) {
                cg.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: frameRect.maxY - 170),
                    end: CGPoint(x: 0, y: frameRect.maxY),
                    options: []
                )
            }

            // Film stock subtle badge top-right in matte bar
            let badgeAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 22, weight: .semibold),
                .foregroundColor: UIColor(white: 0.55, alpha: 1.0),
                .kern: 4.0
            ]
            let badge = NSAttributedString(string: "LUMIROLL CINEMA  ·  \(stock.code)", attributes: badgeAttrs)
            badge.draw(at: CGPoint(x: (canvasW - badge.size().width) * 0.5, y: 96))

            // Iconic warm yellow cinema subtitles
            let subColor = UIColor(red: 0.99, green: 0.89, blue: 0.52, alpha: 0.98)
            let style = NSMutableParagraphStyle()
            style.alignment = .center

            let zhFont = UIFont.systemFont(ofSize: 40, weight: .semibold)
            let enFont = UIFont.systemFont(ofSize: 30, weight: .medium)

            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 2), blur: 6, color: UIColor.black.cgColor)
            if !secondaryLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let zhAttr = NSAttributedString(string: secondaryLine, attributes: [
                    .font: zhFont,
                    .foregroundColor: subColor,
                    .paragraphStyle: style
                ])
                zhAttr.draw(in: CGRect(x: 80, y: frameRect.maxY + 38, width: canvasW - 160, height: 58))
            }
            if !primaryLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let enAttr = NSAttributedString(string: primaryLine, attributes: [
                    .font: enFont,
                    .foregroundColor: subColor.withAlphaComponent(0.92),
                    .paragraphStyle: style
                ])
                enAttr.draw(in: CGRect(x: 80, y: frameRect.maxY + 104, width: canvasW - 160, height: 48))
            }
            cg.restoreGState()
        }
    }

    private func renderMuseumExifFrame(photo: UIImage, stock: FilmStock, caption: String, date: Date) -> UIImage {
        let canvasW: CGFloat = 1440
        let pad: CGFloat = 108
        let footerH: CGFloat = 230
        let photoW = canvasW - pad * 2
        let aspect = max(0.65, min(1.5, photo.size.height / max(1, photo.size.width)))
        let photoH = round(photoW * aspect)
        let canvasH = pad + photoH + footerH

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(red: 0.985, green: 0.980, blue: 0.970, alpha: 1.0).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            let photoRect = CGRect(x: pad, y: pad, width: photoW, height: photoH)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 14), blur: 32, color: UIColor.black.withAlphaComponent(0.14).cgColor)
            cg.setFillColor(UIColor.white.cgColor)
            cg.fill(photoRect)
            cg.restoreGState()

            drawAspectFill(photo, in: photoRect, context: cg)

            // Crisp museum typography bar
            let leftY = photoRect.maxY + 56
            let titleStr = caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "LUMIROLL  \(stock.code)"
                : caption
            let titleAttr = NSAttributedString(string: titleStr, attributes: [
                .font: UIFont.systemFont(ofSize: 34, weight: .bold),
                .foregroundColor: UIColor(white: 0.10, alpha: 1.0),
                .kern: 1.5
            ])
            titleAttr.draw(at: CGPoint(x: pad, y: leftY))

            let exifAttr = NSAttributedString(string: stock.simulatedExif, attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 24, weight: .regular),
                .foregroundColor: UIColor(white: 0.44, alpha: 1.0),
                .kern: 1.2
            ])
            exifAttr.draw(at: CGPoint(x: pad, y: leftY + 52))

            // Red signature dot & date on right
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy.MM.dd"
            let dateAttr = NSAttributedString(string: df.string(from: date), attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 24, weight: .medium),
                .foregroundColor: UIColor(white: 0.35, alpha: 1.0)
            ])
            let dSize = dateAttr.size()
            dateAttr.draw(at: CGPoint(x: canvasW - pad - dSize.width, y: leftY + 26))

            let dotRect = CGRect(x: canvasW - pad - dSize.width - 34, y: leftY + 32, width: 18, height: 18)
            cg.setFillColor(UIColor(red: 0.90, green: 0.27, blue: 0.16, alpha: 1.0).cgColor)
            cg.fillEllipse(in: dotRect)
        }
    }

    private func renderY2KDigicamFrame(photo: UIImage, stock: FilmStock, date: Date) -> UIImage {
        let size = CGSize(width: 1440, height: 1080)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            drawAspectFill(photo, in: CGRect(origin: .zero, size: size), context: cg)

            // Retro 2004 digicam HUD overlay
            let hudColor = UIColor(red: 0.92, green: 0.98, blue: 0.94, alpha: 0.90)
            let accent = UIColor(red: 0.24, green: 0.94, blue: 0.52, alpha: 0.95)

            // Viewfinder corner brackets
            cg.setStrokeColor(hudColor.cgColor)
            cg.setLineWidth(5)
            let m: CGFloat = 68
            let arm: CGFloat = 54
            let corners: [(CGPoint, CGFloat, CGFloat)] = [
                (CGPoint(x: m, y: m), 1, 1),
                (CGPoint(x: size.width - m, y: m), -1, 1),
                (CGPoint(x: m, y: size.height - m), 1, -1),
                (CGPoint(x: size.width - m, y: size.height - m), -1, -1)
            ]
            for (pt, sx, sy) in corners {
                cg.move(to: CGPoint(x: pt.x + sx * arm, y: pt.y))
                cg.addLine(to: pt)
                cg.addLine(to: CGPoint(x: pt.x, y: pt.y + sy * arm))
            }
            cg.strokePath()

            // Center autofocus reticle
            let cx = size.width * 0.5
            let cy = size.height * 0.5
            cg.setStrokeColor(accent.withAlphaComponent(0.75).cgColor)
            cg.setLineWidth(3)
            cg.stroke(CGRect(x: cx - 56, y: cy - 42, width: 112, height: 84))

            let hudFont = UIFont.monospacedSystemFont(ofSize: 32, weight: .bold)
            let hudAttrs: [NSAttributedString.Key: Any] = [
                .font: hudFont,
                .foregroundColor: hudColor
            ]

            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 2), blur: 4, color: UIColor.black.cgColor)
            NSAttributedString(string: "● REC   \(stock.isoLabel)   FINE", attributes: [
                .font: hudFont,
                .foregroundColor: UIColor(red: 1.0, green: 0.30, blue: 0.24, alpha: 0.96)
            ]).draw(at: CGPoint(x: 96, y: 92))

            NSAttributedString(string: "BATTERY ▮▮▮▯", attributes: [
                .font: hudFont,
                .foregroundColor: accent
            ]).draw(at: CGPoint(x: size.width - 360, y: 92))

            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy/MM/dd HH:mm"
            NSAttributedString(string: df.string(from: date), attributes: hudAttrs)
                .draw(at: CGPoint(x: 96, y: size.height - 134))

            NSAttributedString(string: "LUMI-CCD 3.2MP", attributes: hudAttrs)
                .draw(at: CGPoint(x: size.width - 390, y: size.height - 134))
            cg.restoreGState()
        }
    }

    // MARK: - 4-Cut Photo Booth Strip Renderer

    func renderPhotoBoothStrip(
        photos: [UIImage],
        layout: BoothLayout,
        theme: BoothStripTheme,
        stock: FilmStock,
        footerTitle: String,
        stampText: String,
        date: Date = Date()
    ) -> UIImage {
        let needed = layout.frameCount
        let recipe = stock.defaultRecipe
        var graded: [UIImage] = []
        for idx in 0..<needed {
            if idx < photos.count {
                graded.append(developUIImage(photos[idx], settings: recipe, maxDimension: 1000, includeDateStamp: false))
            } else {
                let fallback = generateStudioScene(StudioDemoScene.allCases[idx % StudioDemoScene.allCases.count], size: CGSize(width: 800, height: 600))
                graded.append(developUIImage(fallback, settings: recipe, maxDimension: 1000, includeDateStamp: false))
            }
        }

        let canvasSize: CGSize
        switch layout {
        case .strip1x4: canvasSize = CGSize(width: 900, height: 2480)
        case .grid2x2: canvasSize = CGSize(width: 1500, height: 1960)
        case .cinema1x3: canvasSize = CGSize(width: 980, height: 2060)
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            let bounds = CGRect(origin: .zero, size: canvasSize)
            cg.setFillColor(theme.backgroundColor.cgColor)
            cg.fill(bounds)

            // Decorative theme pattern
            if theme == .skyChecker {
                let tile: CGFloat = 54
                cg.setFillColor(theme.accentColor.withAlphaComponent(0.08).cgColor)
                for row in 0..<Int(ceil(canvasSize.height / tile)) {
                    for col in 0..<Int(ceil(canvasSize.width / tile)) where (row + col).isMultiple(of: 2) {
                        cg.fill(CGRect(x: CGFloat(col) * tile, y: CGFloat(row) * tile, width: tile, height: tile))
                    }
                }
            } else if theme == .gold2027 {
                cg.setStrokeColor(theme.accentColor.withAlphaComponent(0.60).cgColor)
                cg.setLineWidth(4)
                cg.stroke(bounds.insetBy(dx: 24, dy: 24))
            } else if theme == .roseY2K {
                // Cute soft polka dots
                cg.setFillColor(theme.accentColor.withAlphaComponent(0.10).cgColor)
                for y in stride(from: CGFloat(36), to: canvasSize.height, by: 96) {
                    for x in stride(from: CGFloat(36), to: canvasSize.width, by: 96) {
                        cg.fillEllipse(in: CGRect(x: x, y: y, width: 12, height: 12))
                    }
                }
            }

            // Compute frame rects per layout
            var rects: [CGRect] = []
            switch layout {
            case .strip1x4:
                let padX: CGFloat = 58
                let topY: CGFloat = 78
                let gap: CGFloat = 34
                let frameW = canvasSize.width - padX * 2
                let frameH: CGFloat = 496
                for i in 0..<4 {
                    rects.append(CGRect(x: padX, y: topY + CGFloat(i) * (frameH + gap), width: frameW, height: frameH))
                }
            case .grid2x2:
                let pad: CGFloat = 68
                let gap: CGFloat = 36
                let frameW = (canvasSize.width - pad * 2 - gap) * 0.5
                let frameH: CGFloat = 760
                for row in 0..<2 {
                    for col in 0..<2 {
                        let x = pad + CGFloat(col) * (frameW + gap)
                        let y = 94 + CGFloat(row) * (frameH + gap)
                        rects.append(CGRect(x: x, y: y, width: frameW, height: frameH))
                    }
                }
            case .cinema1x3:
                let padX: CGFloat = 64
                let topY: CGFloat = 94
                let gap: CGFloat = 42
                let frameW = canvasSize.width - padX * 2
                let frameH: CGFloat = 520
                for i in 0..<3 {
                    rects.append(CGRect(x: padX, y: topY + CGFloat(i) * (frameH + gap), width: frameW, height: frameH))
                }
            }

            // Draw frames with rounded corner clip & subtle border
            for (i, rect) in rects.enumerated() where i < graded.count {
                cg.saveGState()
                let path = UIBezierPath(roundedRect: rect, cornerRadius: 10)
                path.addClip()
                drawAspectFill(graded[i], in: rect, context: cg)
                cg.restoreGState()

                cg.setStrokeColor(theme.textColor.withAlphaComponent(0.14).cgColor)
                cg.setLineWidth(2.5)
                cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 10).cgPath)
                cg.strokePath()

                // Tiny frame index badge on corner for film strip vibe
                let idxStr = NSAttributedString(string: String(format: "%02d", i + 1), attributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: 22, weight: .bold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.85)
                ])
                cg.saveGState()
                cg.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.cgColor)
                idxStr.draw(at: CGPoint(x: rect.minX + 18, y: rect.minY + 14))
                cg.restoreGState()
            }

            // Designer Footer Brand, Custom Caption & Stamp
            let footerTop = (rects.last?.maxY ?? (canvasSize.height - 260)) + 48
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy.MM.dd"

            let mainTitle = footerTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "LUMIROLL PHOTO BOOTH"
                : footerTitle
            let titleAttr = NSAttributedString(string: mainTitle, attributes: [
                .font: UIFont.systemFont(ofSize: layout == .grid2x2 ? 52 : 42, weight: .heavy),
                .foregroundColor: theme.textColor,
                .kern: 3.0
            ])
            let tSize = titleAttr.size()
            titleAttr.draw(at: CGPoint(x: (canvasSize.width - tSize.width) * 0.5, y: footerTop))

            let subText = "\(df.string(from: date))   ·   \(stock.code)   \(stampText)"
            let subAttr = NSAttributedString(string: subText, attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: layout == .grid2x2 ? 28 : 24, weight: .semibold),
                .foregroundColor: theme.accentColor,
                .kern: 2.2
            ])
            let sSize = subAttr.size()
            subAttr.draw(at: CGPoint(x: (canvasSize.width - sSize.width) * 0.5, y: footerTop + tSize.height + 24))
        }
    }

    // MARK: - 35mm Contact Sheet Poster Renderer

    func renderContactSheet(
        items: [(item: RollItem, image: UIImage)],
        title: String = "LUMIROLL CONTACT SHEET · ROLL #01"
    ) -> UIImage {
        let displayItems = Array(items.prefix(9))
        let canvasSize = CGSize(width: 1500, height: 2040)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(red: 0.055, green: 0.052, blue: 0.050, alpha: 1.0).cgColor)
            cg.fill(CGRect(origin: .zero, size: canvasSize))

            let amber = UIColor(red: 0.98, green: 0.55, blue: 0.20, alpha: 0.94)
            let headerAttr = NSAttributedString(string: title, attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 34, weight: .bold),
                .foregroundColor: amber,
                .kern: 3.5
            ])
            headerAttr.draw(at: CGPoint(x: 84, y: 66))

            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy.MM.dd"
            let dateAttr = NSAttributedString(string: "35MM PROOF  ·  \(df.string(from: Date()))", attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 22, weight: .medium),
                .foregroundColor: UIColor(white: 0.58, alpha: 1.0),
                .kern: 2.0
            ])
            dateAttr.draw(at: CGPoint(x: 84, y: 118))

            // 3x3 Contact Sheet Grid with sprocket holes along each row
            let cols = 3
            let rows = 3
            let padX: CGFloat = 84
            let topY: CGFloat = 195
            let gapX: CGFloat = 34
            let rowPitch: CGFloat = 580
            let cellW = (canvasSize.width - padX * 2 - gapX * CGFloat(cols - 1)) / CGFloat(cols)
            let cellH: CGFloat = 460

            for r in 0..<rows {
                let rowY = topY + CGFloat(r) * rowPitch
                // Sprocket holes above row
                cg.setFillColor(UIColor(white: 0.85, alpha: 0.22).cgColor)
                for s in 0..<18 {
                    let sx = padX + CGFloat(s) * 74
                    cg.addPath(UIBezierPath(roundedRect: CGRect(x: sx, y: rowY - 34, width: 32, height: 22), cornerRadius: 5).cgPath)
                }
                cg.fillPath()

                for c in 0..<cols {
                    let idx = r * cols + c
                    let rect = CGRect(x: padX + CGFloat(c) * (cellW + gapX), y: rowY, width: cellW, height: cellH)
                    if idx < displayItems.count {
                        drawAspectFill(displayItems[idx].image, in: rect, context: cg)
                        let code = "\(displayItems[idx].item.formattedFrameCode)  \(displayItems[idx].item.stock.code)"
                        NSAttributedString(string: code, attributes: [
                            .font: UIFont.monospacedSystemFont(ofSize: 20, weight: .semibold),
                            .foregroundColor: amber.withAlphaComponent(0.90),
                            .kern: 1.5
                        ]).draw(at: CGPoint(x: rect.minX, y: rect.maxY + 12))
                    } else {
                        cg.setStrokeColor(UIColor(white: 0.20, alpha: 1.0).cgColor)
                        cg.setLineWidth(2)
                        cg.stroke(rect)
                        NSAttributedString(string: String(format: "%02dA  UNEXPOSED", idx + 1), attributes: [
                            .font: UIFont.monospacedSystemFont(ofSize: 18, weight: .regular),
                            .foregroundColor: UIColor(white: 0.32, alpha: 1.0)
                        ]).draw(at: CGPoint(x: rect.minX + 16, y: rect.midY - 12))
                    }
                }
            }
        }
    }

    // MARK: - Rich Atmospheric Procedural Studio Demo Scenes

    func generateStudioScene(_ scene: StudioDemoScene, size: CGSize = CGSize(width: 1080, height: 1440)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            let w = size.width
            let h = size.height

            func drawLinear(_ colors: [UIColor], from: CGPoint, to: CGPoint) {
                let arr = colors.map { $0.cgColor } as CFArray
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: arr, locations: nil) {
                    cg.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                }
            }

            func drawBokeh(center: CGPoint, radius: CGFloat, color: UIColor) {
                let arr = [color.cgColor, color.withAlphaComponent(0.35).cgColor, UIColor.clear.cgColor] as CFArray
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: arr, locations: [0, 0.45, 1.0]) {
                    cg.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
                }
            }

            switch scene {
            case .tokyoNeonRain:
                // Midnight cobalt sky to wet asphalt reflections
                drawLinear([
                    UIColor(red: 0.05, green: 0.07, blue: 0.16, alpha: 1),
                    UIColor(red: 0.09, green: 0.12, blue: 0.24, alpha: 1),
                    UIColor(red: 0.06, green: 0.06, blue: 0.11, alpha: 1)
                ], from: .zero, to: CGPoint(x: 0, y: h))

                // City silhouette towers
                cg.setFillColor(UIColor(red: 0.04, green: 0.05, blue: 0.10, alpha: 1).cgColor)
                let towers: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (0, 0.22, 0.26, 0.48), (0.24, 0.15, 0.22, 0.55),
                    (0.48, 0.28, 0.24, 0.42), (0.72, 0.12, 0.28, 0.58)
                ]
                for (tx, ty, tw, th) in towers {
                    cg.fill(CGRect(x: tx * w, y: ty * h, width: tw * w, height: th * h))
                }

                // Bright neon signboards (triggers true red Halation in Neon 800T!)
                let signs: [(CGRect, UIColor)] = [
                    (CGRect(x: w * 0.12, y: h * 0.28, width: w * 0.14, height: h * 0.22), UIColor(red: 1.0, green: 0.24, blue: 0.28, alpha: 1)),
                    (CGRect(x: w * 0.74, y: h * 0.24, width: w * 0.16, height: h * 0.18), UIColor(red: 0.22, green: 0.92, blue: 0.96, alpha: 1)),
                    (CGRect(x: w * 0.52, y: h * 0.36, width: w * 0.18, height: h * 0.09), UIColor(red: 1.0, green: 0.76, blue: 0.24, alpha: 1))
                ]
                for (rect, col) in signs {
                    drawBokeh(center: CGPoint(x: rect.midX, y: rect.midY), radius: max(rect.width, rect.height) * 1.4, color: col.withAlphaComponent(0.70))
                    cg.setFillColor(UIColor.white.withAlphaComponent(0.95).cgColor)
                    cg.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 10, dy: 10), cornerRadius: 8).cgPath)
                    cg.fillPath()
                    cg.setStrokeColor(col.cgColor)
                    cg.setLineWidth(8)
                    cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 10).cgPath)
                    cg.strokePath()
                }

                // Wet street horizon & shimmering reflections
                drawLinear([
                    UIColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1),
                    UIColor(red: 0.03, green: 0.04, blue: 0.08, alpha: 1)
                ], from: CGPoint(x: 0, y: h * 0.66), to: CGPoint(x: 0, y: h))

                // Streetlamp & car tail-light bokeh reflections
                drawBokeh(center: CGPoint(x: w * 0.30, y: h * 0.65), radius: w * 0.20, color: UIColor(red: 1.0, green: 0.20, blue: 0.18, alpha: 0.95))
                drawBokeh(center: CGPoint(x: w * 0.68, y: h * 0.67), radius: w * 0.22, color: UIColor(red: 1.0, green: 0.85, blue: 0.48, alpha: 0.95))
                drawBokeh(center: CGPoint(x: w * 0.20, y: h * 0.82), radius: w * 0.28, color: UIColor(red: 1.0, green: 0.24, blue: 0.32, alpha: 0.45))
                drawBokeh(center: CGPoint(x: w * 0.78, y: h * 0.84), radius: w * 0.30, color: UIColor(red: 0.22, green: 0.86, blue: 0.94, alpha: 0.42))

                // Diagonal fine rain streaks
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.16).cgColor)
                cg.setLineWidth(1.8)
                for i in 0..<75 {
                    let rx = CGFloat((i * 137) % 100) / 100.0 * w
                    let ry = CGFloat((i * 293) % 100) / 100.0 * h
                    cg.move(to: CGPoint(x: rx, y: ry))
                    cg.addLine(to: CGPoint(x: rx - 14, y: ry + 68))
                }
                cg.strokePath()

            case .goldenCafe:
                // Warm golden-hour sunlit coastal window
                drawLinear([
                    UIColor(red: 0.96, green: 0.74, blue: 0.46, alpha: 1),
                    UIColor(red: 0.94, green: 0.56, blue: 0.34, alpha: 1),
                    UIColor(red: 0.32, green: 0.21, blue: 0.16, alpha: 1)
                ], from: CGPoint(x: w * 0.2, y: 0), to: CGPoint(x: w * 0.8, y: h))

                // Glowing low sun orb
                drawBokeh(center: CGPoint(x: w * 0.66, y: h * 0.30), radius: w * 0.46, color: UIColor(red: 1.0, green: 0.95, blue: 0.78, alpha: 0.95))
                cg.setFillColor(UIColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 1).cgColor)
                cg.fillEllipse(in: CGRect(x: w * 0.56, y: h * 0.22, width: w * 0.20, height: w * 0.20))

                // Shimmering ocean band
                drawLinear([
                    UIColor(red: 0.34, green: 0.44, blue: 0.54, alpha: 0.92),
                    UIColor(red: 0.88, green: 0.60, blue: 0.40, alpha: 0.88)
                ], from: CGPoint(x: 0, y: h * 0.46), to: CGPoint(x: 0, y: h * 0.66))

                // Warm wooden café table in foreground
                drawLinear([
                    UIColor(red: 0.44, green: 0.26, blue: 0.16, alpha: 1),
                    UIColor(red: 0.24, green: 0.14, blue: 0.09, alpha: 1)
                ], from: CGPoint(x: 0, y: h * 0.64), to: CGPoint(x: 0, y: h))

                // Ceramic iced latte glass silhouette + sunlit rim
                let cupRect = CGRect(x: w * 0.36, y: h * 0.54, width: w * 0.24, height: h * 0.28)
                cg.setFillColor(UIColor(red: 0.94, green: 0.88, blue: 0.78, alpha: 0.92).cgColor)
                cg.addPath(UIBezierPath(roundedRect: cupRect, cornerRadius: 24).cgPath)
                cg.fillPath()
                cg.setFillColor(UIColor(red: 0.46, green: 0.26, blue: 0.14, alpha: 0.85).cgColor)
                cg.addPath(UIBezierPath(roundedRect: CGRect(x: cupRect.minX + 12, y: cupRect.minY + 34, width: cupRect.width - 24, height: cupRect.height * 0.45), cornerRadius: 16).cgPath)
                cg.fillPath()

                // Window mullion shadow bars
                cg.setFillColor(UIColor(red: 0.12, green: 0.08, blue: 0.06, alpha: 0.55).cgColor)
                cg.fill(CGRect(x: 0, y: 0, width: w * 0.09, height: h))
                cg.fill(CGRect(x: w * 0.91, y: 0, width: w * 0.09, height: h))
                cg.fill(CGRect(x: 0, y: h * 0.45, width: w, height: h * 0.025))

            case .cherryDusk:
                // Kyoto pastel twilight sky & glowing paper lanterns
                drawLinear([
                    UIColor(red: 0.26, green: 0.35, blue: 0.58, alpha: 1),
                    UIColor(red: 0.72, green: 0.54, blue: 0.66, alpha: 1),
                    UIColor(red: 0.96, green: 0.76, blue: 0.68, alpha: 1)
                ], from: .zero, to: CGPoint(x: 0, y: h * 0.72))

                // River & dusk bridge
                drawLinear([
                    UIColor(red: 0.18, green: 0.24, blue: 0.36, alpha: 1),
                    UIColor(red: 0.10, green: 0.14, blue: 0.22, alpha: 1)
                ], from: CGPoint(x: 0, y: h * 0.70), to: CGPoint(x: 0, y: h))

                // Glowing vermilion Japanese paper lanterns
                let lanterns: [(CGPoint, CGFloat)] = [
                    (CGPoint(x: w * 0.24, y: h * 0.42), 54),
                    (CGPoint(x: w * 0.52, y: h * 0.48), 44),
                    (CGPoint(x: w * 0.78, y: h * 0.38), 60)
                ]
                for (pt, rad) in lanterns {
                    drawBokeh(center: pt, radius: rad * 3.6, color: UIColor(red: 1.0, green: 0.52, blue: 0.32, alpha: 0.75))
                    cg.setFillColor(UIColor(red: 1.0, green: 0.88, blue: 0.72, alpha: 0.96).cgColor)
                    cg.fillEllipse(in: CGRect(x: pt.x - rad * 0.75, y: pt.y - rad, width: rad * 1.5, height: rad * 2.0))
                }

                // Soft floating sakura blossom bokeh petals
                for i in 0..<42 {
                    let px = CGFloat((i * 197 + 43) % 100) / 100.0 * w
                    let py = CGFloat((i * 113 + 17) % 68) / 100.0 * h
                    let r = CGFloat(14 + (i % 4) * 10)
                    drawBokeh(center: CGPoint(x: px, y: py), radius: r, color: UIColor(red: 1.0, green: 0.82, blue: 0.88, alpha: 0.82))
                }

            case .vinylLounge:
                // Moody emerald & warm tungsten midnight vinyl bar
                drawLinear([
                    UIColor(red: 0.06, green: 0.13, blue: 0.12, alpha: 1),
                    UIColor(red: 0.09, green: 0.16, blue: 0.14, alpha: 1),
                    UIColor(red: 0.05, green: 0.06, blue: 0.06, alpha: 1)
                ], from: .zero, to: CGPoint(x: 0, y: h))

                // Warm amber tungsten pendant glow
                drawBokeh(center: CGPoint(x: w * 0.50, y: h * 0.24), radius: w * 0.62, color: UIColor(red: 1.0, green: 0.62, blue: 0.22, alpha: 0.88))
                cg.setFillColor(UIColor(red: 1.0, green: 0.95, blue: 0.80, alpha: 1).cgColor)
                cg.fillEllipse(in: CGRect(x: w * 0.44, y: h * 0.20, width: w * 0.12, height: w * 0.12))

                // Vintage wooden turntable platter & vinyl record
                let deckRect = CGRect(x: w * 0.10, y: h * 0.52, width: w * 0.80, height: h * 0.36)
                cg.setFillColor(UIColor(red: 0.32, green: 0.19, blue: 0.11, alpha: 1).cgColor)
                cg.addPath(UIBezierPath(roundedRect: deckRect, cornerRadius: 24).cgPath)
                cg.fillPath()

                let discCenter = CGPoint(x: w * 0.46, y: h * 0.70)
                let discR = w * 0.28
                cg.setFillColor(UIColor(white: 0.06, alpha: 1).cgColor)
                cg.fillEllipse(in: CGRect(x: discCenter.x - discR, y: discCenter.y - discR, width: discR * 2, height: discR * 2))

                // Subtle record grooves
                cg.setStrokeColor(UIColor(white: 0.25, alpha: 0.45).cgColor)
                cg.setLineWidth(2)
                for step in stride(from: discR * 0.38, through: discR * 0.94, by: 14) {
                    cg.strokeEllipse(in: CGRect(x: discCenter.x - step, y: discCenter.y - step, width: step * 2, height: step * 2))
                }

                // Warm vermilion center vinyl label
                let lblR = discR * 0.32
                cg.setFillColor(UIColor(red: 0.92, green: 0.36, blue: 0.18, alpha: 1).cgColor)
                cg.fillEllipse(in: CGRect(x: discCenter.x - lblR, y: discCenter.y - lblR, width: lblR * 2, height: lblR * 2))
                cg.setFillColor(UIColor(white: 0.88, alpha: 1).cgColor)
                cg.fillEllipse(in: CGRect(x: discCenter.x - 10, y: discCenter.y - 10, width: 20, height: 20))
            }
        }
    }

    // MARK: - Drawing Utility

    private func drawAspectFill(_ image: UIImage, in rect: CGRect, context: CGContext) {
        guard image.size.width > 0, image.size.height > 0 else { return }
        context.saveGState()
        context.clip(to: rect)
        let imgAspect = image.size.width / image.size.height
        let rectAspect = rect.width / rect.height
        var drawRect = rect
        if imgAspect > rectAspect {
            let scaledW = rect.height * imgAspect
            drawRect = CGRect(x: rect.midX - scaledW * 0.5, y: rect.minY, width: scaledW, height: rect.height)
        } else {
            let scaledH = rect.width / imgAspect
            drawRect = CGRect(x: rect.minX, y: rect.midY - scaledH * 0.5, width: rect.width, height: scaledH)
        }
        image.draw(in: drawRect)
        context.restoreGState()
    }
}
