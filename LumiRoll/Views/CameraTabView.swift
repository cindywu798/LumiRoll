import PhotosUI
import SwiftUI

struct CameraTabView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    @StateObject private var camera = CameraSessionManager()

    let onShowInstantPrint: (UIImage, FilmStock) -> Void
    let onOpenSettings: () -> Void
    let onToast: (String) -> Void

    @State private var selectedStock: FilmStock = .solar400
    @State private var aspectRatio: CameraAspectRatio = .threeFour
    @State private var exposureEV: Double = 0.0
    @State private var lightLeakEnabled: Bool = false
    @State private var showShutterFlash: Bool = false
    @State private var showEVControl: Bool = false
    @State private var importedPickerItem: PhotosPickerItem? = nil

    private var activeRecipe: PhotoEditSettings {
        var r = selectedStock.defaultRecipe
        r.exposure = exposureEV
        r.dateStamp = settings.defaultDateStamp
        if lightLeakEnabled {
            r.lightLeak = max(r.lightLeak, 0.42)
        } else {
            r.lightLeak = 0.0
        }
        return r
    }

    var body: some View {
        VStack(spacing: 0) {
            topCameraBar
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 8)

            // Main Live Viewfinder
            viewfinderStage
                .padding(.horizontal, 14)

            // Film Stock Description Strip
            HStack(spacing: 8) {
                Circle()
                    .fill(selectedStock.canisterAccent)
                    .frame(width: 7, height: 7)
                Text(settings.t(selectedStock.title))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(LumiTheme.ivory)
                Text("·")
                    .foregroundColor(LumiTheme.muted)
                Text(settings.t(selectedStock.subtitle))
                    .font(.system(size: 11.5))
                    .foregroundColor(LumiTheme.muted)
                    .lineLimit(1)
                Spacer()
                Text(selectedStock.isoLabel)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(LumiTheme.amber)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 6)

            // Tactile 35mm Film Canister Carousel
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FilmStock.allCases) { stock in
                        FilmCanisterChip(
                            stock: stock,
                            isSelected: stock == selectedStock,
                            language: settings.language
                        )
                        .onTapGesture {
                            if selectedStock != stock {
                                selectedStock = stock
                                HapticsSoundEngine.shared.playDialTick(settings: settings)
                                syncCameraFilter()
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
            .frame(height: 92)

            // Bottom Shutter & Mechanical Controls Deck
            shutterDeck
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 10)
        }
        .background(LumiTheme.canvas)
        .onAppear {
            syncCameraFilter()
            camera.startIfNeeded()
        }
        .onDisappear {
            camera.stopSession()
        }
        .onChange(of: exposureEV) { _ in syncCameraFilter() }
        .onChange(of: lightLeakEnabled) { _ in syncCameraFilter() }
        .onChange(of: settings.defaultDateStamp) { _ in syncCameraFilter() }
        .onChange(of: importedPickerItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    await developImportedPhoto(uiImage)
                }
                await MainActor.run {
                    importedPickerItem = nil
                }
            }
        }
    }

    // MARK: - Top Brushed Titanium Control Bar

    private var topCameraBar: some View {
        HStack(spacing: 8) {
            // Brand emblem & live exposure counter
            HStack(spacing: 6) {
                Circle()
                    .fill(LumiTheme.safelight)
                    .frame(width: 9, height: 9)
                    .shadow(color: LumiTheme.safelight.opacity(0.8), radius: 4)
                Text("LUMI")
                    .font(.system(size: 13, weight: .black, design: .monospaced))
                    .tracking(1.6)
                    .foregroundColor(LumiTheme.ivory)
            }

            QuartzLEDBadge(text: String(format: "%02d/36", max(1, rollStore.items.count % 37)))

            Spacer()

            // Flash Cycle
            topControlIcon(
                icon: camera.flashMode.iconName,
                active: camera.flashMode == .on
            ) {
                HapticsSoundEngine.shared.playDialTick(settings: settings)
                camera.flashMode.cycle()
            }

            // Aspect Ratio Cycle
            Button {
                HapticsSoundEngine.shared.playDialTick(settings: settings)
                let all = CameraAspectRatio.allCases
                if let idx = all.firstIndex(of: aspectRatio) {
                    aspectRatio = all[(idx + 1) % all.count]
                }
            } label: {
                Text(aspectRatio.rawValue)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(LumiTheme.ivory)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(LumiTheme.card))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(LumiTheme.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)

            // Optical Light Leak quick toggle
            topControlIcon(
                icon: "sun.max.trianglebadge.exclamationmark",
                active: lightLeakEnabled
            ) {
                HapticsSoundEngine.shared.playDialTick(settings: settings)
                lightLeakEnabled.toggle()
            }

            // EV Dial Toggle
            topControlIcon(
                icon: "plusminus.circle",
                active: showEVControl || abs(exposureEV) > 0.05
            ) {
                HapticsSoundEngine.shared.playTap(settings: settings)
                withAnimation(.easeInOut(duration: 0.2)) {
                    showEVControl.toggle()
                }
            }

            // Settings Button
            topControlIcon(icon: "gearshape.fill", active: false) {
                HapticsSoundEngine.shared.playTap(settings: settings)
                onOpenSettings()
            }
        }
    }

    private func topControlIcon(icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(active ? LumiTheme.amber : LumiTheme.ivory)
                .frame(width: 32, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(active ? LumiTheme.amber.opacity(0.16) : LumiTheme.card))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? LumiTheme.amber.opacity(0.55) : LumiTheme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Live Optical Viewfinder Stage

    private var viewfinderStage: some View {
        GeometryReader { geo in
            let maxW = geo.size.width
            let maxH = geo.size.height
            let targetRatio = aspectRatio.numericRatio
            let fittedSize: CGSize = {
                if maxW / max(1, maxH) > targetRatio {
                    return CGSize(width: maxH * targetRatio, height: maxH)
                } else {
                    return CGSize(width: maxW, height: maxW / targetRatio)
                }
            }()

            ZStack {
                // Dark optical camera chamber background
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(LumiTheme.hairline, lineWidth: 1)
                    )

                // Live CoreImage Graded Preview
                ZStack {
                    if let preview = camera.livePreviewImage {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFill()
                            .frame(width: fittedSize.width, height: fittedSize.height)
                            .clipped()
                    } else {
                        VStack(spacing: 10) {
                            ProgressView()
                                .tint(LumiTheme.amber)
                            Text(settings.t("Warming up optical sensor...", "正在唤醒胶片取景器..."))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(LumiTheme.muted)
                        }
                    }

                    // Rangefinder Framing Reticle Overlay
                    rangefinderGridOverlay(size: fittedSize)

                    // Live Quartz Date Stamp Preview
                    if let datePreview = settings.defaultDateStamp.formatted() {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                Text(datePreview)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .tracking(1.4)
                                    .foregroundColor(Color(red: 1.0, green: 0.44, blue: 0.16))
                                    .shadow(color: Color(red: 1.0, green: 0.22, blue: 0.05), radius: 5)
                                    .padding(.trailing, 14)
                                    .padding(.bottom, 12)
                            }
                        }
                    }

                    // Shutter optical flash curtain
                    if showShutterFlash {
                        Color.white
                            .opacity(0.88)
                            .transition(.opacity)
                    }
                }
                .frame(width: fittedSize.width, height: fittedSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeInOut(duration: 0.22), value: aspectRatio)

                // Floating Top HUD inside Viewfinder (Instant Mode Pill + Studio Demo Switcher)
                VStack {
                    HStack(spacing: 8) {
                        // Instant Shake-Print Mode Toggle Pill
                        Button {
                            HapticsSoundEngine.shared.playDialTick(settings: settings)
                            settings.instantPrintOnCapture.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: settings.instantPrintOnCapture ? "sparkles" : "film")
                                    .font(.system(size: 11, weight: .bold))
                                Text(settings.instantPrintOnCapture
                                     ? settings.t("SHAKE PRINT ON", "摇晃拍立得 · 开")
                                     : settings.t("35MM ROLL", "35mm 直出"))
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            }
                            .foregroundColor(settings.instantPrintOnCapture ? .black : LumiTheme.ivory)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(settings.instantPrintOnCapture ? LumiTheme.amber : Color.black.opacity(0.65)))
                            .overlay(Capsule().stroke(LumiTheme.amber.opacity(0.55), lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        // Studio Demo / Live Camera Mode Switcher
                        Button {
                            HapticsSoundEngine.shared.playDialTick(settings: settings)
                            camera.toggleDemoMode()
                        } label: {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(camera.isDemoMode ? LumiTheme.amber : Color.green)
                                    .frame(width: 6, height: 6)
                                Text(camera.isDemoMode
                                     ? settings.t("STUDIO DEMO", "虚拟样片")
                                     : settings.t("LIVE LENS", "实拍镜头"))
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(LumiTheme.ivory)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.black.opacity(0.65)))
                            .overlay(Capsule().stroke(LumiTheme.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)

                    Spacer()

                    // Demo Scene Picker Strip when in Studio Demo Mode
                    if camera.isDemoMode {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(StudioDemoScene.allCases) { scene in
                                    let active = camera.demoScene == scene
                                    Button {
                                        HapticsSoundEngine.shared.playDialTick(settings: settings)
                                        camera.setDemoScene(scene)
                                    } label: {
                                        Text(settings.t(scene.title))
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundColor(active ? .black : LumiTheme.ivory)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(active ? LumiTheme.amber : Color.black.opacity(0.68)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                        .padding(.bottom, showEVControl ? 4 : 10)
                    }

                    // Precision EV Exposure Compensation Slider
                    if showEVControl {
                        HStack(spacing: 10) {
                            Text(String(format: "EV %+.1f", exposureEV))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(LumiTheme.amber)
                                .frame(width: 58, alignment: .leading)
                            Slider(value: $exposureEV, in: -1.2...1.2, step: 0.1)
                                .tint(LumiTheme.amber)
                            Button {
                                exposureEV = 0.0
                            } label: {
                                Text("0")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(LumiTheme.ivory)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(LumiTheme.card))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.76)))
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                    }
                }
            }
        }
    }

    private func rangefinderGridOverlay(size: CGSize) -> some View {
        ZStack {
            // Subtle rule-of-thirds optical hairlines
            Path { p in
                let w = size.width
                let h = size.height
                p.move(to: CGPoint(x: w / 3, y: 0)); p.addLine(to: CGPoint(x: w / 3, y: h))
                p.move(to: CGPoint(x: w * 2 / 3, y: 0)); p.addLine(to: CGPoint(x: w * 2 / 3, y: h))
                p.move(to: CGPoint(x: 0, y: h / 3)); p.addLine(to: CGPoint(x: w, y: h / 3))
                p.move(to: CGPoint(x: 0, y: h * 2 / 3)); p.addLine(to: CGPoint(x: w, y: h * 2 / 3))
            }
            .stroke(Color.white.opacity(0.14), lineWidth: 0.6)

            // Center rangefinder focus bracket
            RoundedRectangle(cornerRadius: 3)
                .stroke(LumiTheme.amber.opacity(0.42), lineWidth: 1)
                .frame(width: 44, height: 32)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Bottom Mechanical Shutter Deck

    private var shutterDeck: some View {
        let latestThumb: UIImage? = rollStore.items.first.flatMap { rollStore.thumbnail(for: $0) }
        let importLabel = settings.t("Import", "导入冲洗")
        return HStack {
            // Left: Quick Photo Library Import with Selected Film Emulsion
            PhotosPicker(selection: $importedPickerItem, matching: .images) {
                VStack(spacing: 4) {
                    ZStack {
                        if let thumb = latestThumb {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 46, height: 46)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(LumiTheme.ivory.opacity(0.35), lineWidth: 1.2)
                                )
                        } else {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LumiTheme.card)
                                .frame(width: 46, height: 46)
                                .overlay(
                                    Image(systemName: "photo.on.rectangle")
                                        .foregroundColor(LumiTheme.ivory)
                                )
                        }
                        // Small import plus badge
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(LumiTheme.amber)
                            .background(Circle().fill(LumiTheme.canvas).padding(2))
                            .offset(x: 18, y: 18)
                    }
                    Text(importLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(LumiTheme.muted)
                }
            }
            .buttonStyle(.plain)
            .frame(width: 72)

            Spacer()

            // Center: Tactile Machined Shutter Plunger
            TactileShutterButton(
                isBusy: camera.isCapturing,
                accent: selectedStock.canisterAccent
            ) {
                performShutterCapture()
            }

            Spacer()

            // Right: Flip Lens / Next Scene
            Button {
                HapticsSoundEngine.shared.playDialTick(settings: settings)
                camera.flipCamera()
            } label: {
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(LumiTheme.card)
                            .frame(width: 46, height: 46)
                            .overlay(Circle().stroke(LumiTheme.hairline, lineWidth: 1))
                        Image(systemName: camera.isDemoMode ? "sparkles.tv" : "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(LumiTheme.ivory)
                    }
                    Text(camera.isDemoMode
                         ? settings.t("Scene", "换景")
                         : settings.t("Flip", "翻转"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(LumiTheme.muted)
                }
            }
            .buttonStyle(.plain)
            .frame(width: 72)
        }
    }

    // MARK: - Capture & Develop Actions

    private func syncCameraFilter() {
        camera.updateFilterSettings(activeRecipe)
    }

    private func performShutterCapture() {
        HapticsSoundEngine.shared.playShutter(settings: settings)
        withAnimation(.easeOut(duration: 0.08)) {
            showShutterFlash = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.easeIn(duration: 0.18)) {
                showShutterFlash = false
            }
        }

        let currentRecipe = activeRecipe
        let currentStock = selectedStock
        let currentRatio = aspectRatio

        Task {
            guard let captured = await camera.capturePhoto(settings: currentRecipe, aspectRatio: currentRatio) else {
                return
            }

            await MainActor.run {
                if settings.instantPrintOnCapture {
                    onShowInstantPrint(captured.developed, currentStock)
                } else {
                    rollStore.saveItem(
                        image: captured.developed,
                        stock: currentStock,
                        kind: .filmShot,
                        caption: "\(currentStock.code) · \(settings.t("Roll Shot", "胶片抓拍"))"
                    )
                    if settings.autoSaveToPhotos {
                        Task {
                            _ = await rollStore.saveToPhotosLibrary(captured.developed)
                        }
                    }
                    onToast(settings.t("Developed to Film Roll!", "已冲洗并存入胶卷柜！"))
                }
            }
        }
    }

    private func developImportedPhoto(_ source: UIImage) async {
        let recipe = activeRecipe
        let stock = selectedStock
        let cropped = FilmEngine.shared.cropToAspect(source, ratio: aspectRatio)
        let developed = await Task.detached(priority: .userInitiated) {
            FilmEngine.shared.developUIImage(cropped, settings: recipe, maxDimension: 1800, includeDateStamp: true)
        }.value

        await MainActor.run {
            HapticsSoundEngine.shared.playShutter(settings: settings)
            if settings.instantPrintOnCapture {
                onShowInstantPrint(developed, stock)
            } else {
                rollStore.saveItem(image: developed, stock: stock, kind: .filmShot)
                onToast(settings.t("Imported & Developed!", "相册照片已冲洗存入胶卷！"))
            }
        }
    }
}
