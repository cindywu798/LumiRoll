import PhotosUI
import SwiftUI

struct PhotoBoothTabView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    let onOpenSettings: () -> Void
    let onToast: (String) -> Void

    @State private var selectedLayout: BoothLayout = .strip1x4
    @State private var selectedTheme: BoothStripTheme = .seoulCream
    @State private var selectedStock: FilmStock = .solar400
    @State private var footerTitle: String = "LUMIROLL STUDIO"
    @State private var selectedStamp: String = "★ 2027"
    @State private var slotPhotos: [UIImage] = []
    @State private var renderedStrip: UIImage? = nil

    @State private var multiPickerItems: [PhotosPickerItem] = []
    @State private var showLiveBoothCamera: Bool = false
    @State private var sharePayload: IdentifiableShareImage? = nil
    @State private var renderTask: Task<Void, Never>? = nil

    private let stampOptions = ["★ 2027", "♥ SEOUL", "✦ TOKYO", "35MM CLUB", "COZY DAY", "BESTIES"]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(settings.t("4-CUT PHOTO BOOTH", "潮流人生四格工作室"))
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .tracking(1.4)
                        .foregroundColor(LumiTheme.amber)
                    Text(settings.t("Auto Countdown Shoot or Pick from Album", "3秒倒计时自动连拍 · 或相册一键拼图"))
                        .font(.system(size: 11.5))
                        .foregroundColor(LumiTheme.muted)
                }
                Spacer()
                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13))
                        .foregroundColor(LumiTheme.ivory)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(LumiTheme.card))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)

            // Main Split: Live Rendered Strip Preview + Quick Source Buttons
            HStack(alignment: .center, spacing: 14) {
                // Live Strip Preview
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.75))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(LumiTheme.hairline, lineWidth: 1))

                    if let strip = renderedStrip {
                        Image(uiImage: strip)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .shadow(color: .black.opacity(0.6), radius: 12, y: 6)
                            .padding(10)
                    } else {
                        ProgressView().tint(LumiTheme.amber)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Right Vertical Capture & Layout Controls
                VStack(spacing: 10) {
                    // Launch Live 3-Sec Countdown Booth
                    Button {
                        HapticsSoundEngine.shared.playTap(settings: settings)
                        showLiveBoothCamera = true
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "timer")
                                .font(.system(size: 20, weight: .bold))
                            Text(settings.t("Auto\nShoot", "倒计时\n四连拍"))
                                .font(.system(size: 11, weight: .bold))
                                .multilineTextAlignment(.center)
                        }
                        .foregroundColor(.black)
                        .frame(width: 82, height: 76)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LumiTheme.amber))
                    }
                    .buttonStyle(.plain)

                    // Pick up to 4 Photos from Album
                    let pickPhotosLabel = settings.t("Pick\nPhotos", "相册\n选四张")
                    PhotosPicker(
                        selection: $multiPickerItems,
                        maxSelectionCount: selectedLayout.frameCount,
                        matching: .images
                    ) {
                        VStack(spacing: 6) {
                            Image(systemName: "photo.stack.fill")
                                .font(.system(size: 18, weight: .semibold))
                            Text(pickPhotosLabel)
                                .font(.system(size: 11, weight: .bold))
                                .multilineTextAlignment(.center)
                        }
                        .foregroundColor(LumiTheme.ivory)
                        .frame(width: 82, height: 72)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LumiTheme.card))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LumiTheme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    // Layout Switcher Pills
                    VStack(spacing: 6) {
                        ForEach(BoothLayout.allCases) { layout in
                            let active = selectedLayout == layout
                            Button {
                                HapticsSoundEngine.shared.playDialTick(settings: settings)
                                selectedLayout = layout
                            } label: {
                                Text(settings.t(layout.title))
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(active ? .black : LumiTheme.ivory)
                                    .frame(width: 82)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(active ? LumiTheme.amber : LumiTheme.card))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Shuffle Sample Scenes
                    Button {
                        HapticsSoundEngine.shared.playDialTick(settings: settings)
                        slotPhotos = StudioDemoScene.allCases.shuffled().map {
                            FilmEngine.shared.generateStudioScene($0, size: CGSize(width: 720, height: 540))
                        }
                        scheduleStripRender()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "shuffle")
                                .font(.system(size: 10))
                            Text(settings.t("Demo", "换样片"))
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundColor(LumiTheme.muted)
                        .frame(width: 82)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 9).fill(LumiTheme.surface))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity)

            // Designer Theme + Film Emulsion + Stamp Customization Drawer
            VStack(spacing: 10) {
                // 6 Strip Paper Themes
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(BoothStripTheme.allCases) { theme in
                            let active = selectedTheme == theme
                            Button {
                                HapticsSoundEngine.shared.playDialTick(settings: settings)
                                selectedTheme = theme
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(theme.swiftUIBackground)
                                        .frame(width: 14, height: 14)
                                        .overlay(Circle().stroke(theme.swiftUIAccent, lineWidth: 2))
                                    Text(settings.t(theme.title))
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(active ? .black : LumiTheme.ivory)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(active ? LumiTheme.amber : LumiTheme.card))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                // Film Stock + Stamp Row
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FilmStock.allCases) { stock in
                            let active = selectedStock == stock
                            Button {
                                HapticsSoundEngine.shared.playDialTick(settings: settings)
                                selectedStock = stock
                            } label: {
                                Text(stock.code)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(active ? .black : LumiTheme.ivory)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(active ? stock.canisterAccent : LumiTheme.card))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                // Footer Title + Cute Stamp Selector
                HStack(spacing: 8) {
                    TextField(settings.t("Strip Title...", "四格底部标题..."), text: $footerTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(LumiTheme.ivory)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(LumiTheme.card))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(LumiTheme.hairline, lineWidth: 1))

                    Menu {
                        ForEach(stampOptions, id: \.self) { stamp in
                            Button(stamp) {
                                selectedStamp = stamp
                            }
                        }
                    } label: {
                        Text(selectedStamp)
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundColor(LumiTheme.amber)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(LumiTheme.card))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(LumiTheme.amber.opacity(0.45), lineWidth: 1))
                    }
                }
                .padding(.horizontal, 16)

                // Save & Share Buttons
                HStack(spacing: 10) {
                    Button {
                        exportStrip(openShare: false)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.down.fill")
                            Text(settings.t("Save 4-Cut Strip", "保存高清人生四格"))
                        }
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(LumiTheme.amber))
                    }
                    .buttonStyle(.plain)

                    Button {
                        exportStrip(openShare: true)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.up")
                            Text(settings.t("Share", "分享"))
                        }
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(LumiTheme.ivory)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(LumiTheme.card))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(LumiTheme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .background(LumiTheme.canvas)
        .onAppear {
            if slotPhotos.isEmpty {
                slotPhotos = StudioDemoScene.allCases.map {
                    FilmEngine.shared.generateStudioScene($0, size: CGSize(width: 720, height: 540))
                }
            }
            scheduleStripRender()
        }
        .onChange(of: selectedLayout) { _ in scheduleStripRender() }
        .onChange(of: selectedTheme) { _ in scheduleStripRender() }
        .onChange(of: selectedStock) { _ in scheduleStripRender() }
        .onChange(of: footerTitle) { _ in scheduleStripRender() }
        .onChange(of: selectedStamp) { _ in scheduleStripRender() }
        .onChange(of: multiPickerItems) { items in
            guard !items.isEmpty else { return }
            Task {
                var loaded: [UIImage] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        loaded.append(FilmEngine.shared.normalizedUIImage(img, maxDimension: 1200))
                    }
                }
                await MainActor.run {
                    if !loaded.isEmpty {
                        slotPhotos = loaded
                        scheduleStripRender()
                    }
                    multiPickerItems = []
                }
            }
        }
        .fullScreenCover(isPresented: $showLiveBoothCamera) {
            LiveBoothCountdownModal(
                shotCount: selectedLayout.frameCount,
                stock: selectedStock
            ) { capturedPhotos in
                if !capturedPhotos.isEmpty {
                    slotPhotos = capturedPhotos
                    scheduleStripRender()
                    onToast(settings.t("4-Cut Session Captured!", "连拍完成，四格已生成！"))
                }
            }
            .environmentObject(settings)
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: [payload.image])
        }
    }

    private func scheduleStripRender() {
        let photos = slotPhotos
        let layout = selectedLayout
        let theme = selectedTheme
        let stock = selectedStock
        let title = footerTitle
        let stamp = selectedStamp

        renderTask?.cancel()
        renderTask = Task {
            try? await Task.sleep(nanoseconds: 50_000_000)
            if Task.isCancelled { return }
            let strip = await Task.detached(priority: .userInitiated) {
                FilmEngine.shared.renderPhotoBoothStrip(
                    photos: photos,
                    layout: layout,
                    theme: theme,
                    stock: stock,
                    footerTitle: title,
                    stampText: stamp
                )
            }.value
            if Task.isCancelled { return }
            await MainActor.run {
                renderedStrip = strip
            }
        }
    }

    private func exportStrip(openShare: Bool) {
        let photos = slotPhotos
        let layout = selectedLayout
        let theme = selectedTheme
        let stock = selectedStock
        let title = footerTitle
        let stamp = selectedStamp

        Task {
            let finalStrip = await Task.detached(priority: .userInitiated) {
                FilmEngine.shared.renderPhotoBoothStrip(
                    photos: photos,
                    layout: layout,
                    theme: theme,
                    stock: stock,
                    footerTitle: title,
                    stampText: stamp
                )
            }.value

            await MainActor.run {
                rollStore.saveItem(
                    image: finalStrip,
                    stock: stock,
                    kind: .photoBoothStrip,
                    caption: title.isEmpty ? "4-Cut · \(stock.code)" : title
                )
                if openShare {
                    sharePayload = IdentifiableShareImage(image: finalStrip)
                } else {
                    Task {
                        let ok = await rollStore.saveToPhotosLibrary(finalStrip)
                        await MainActor.run {
                            onToast(ok
                                ? settings.t("4-Cut Strip Saved to Photos!", "高清人生四格已保存到相册与胶卷！")
                                : settings.t("4-Cut Strip Saved to Roll!", "人生四格已存入胶卷柜！"))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Live 3-Second Countdown Auto-Shooting Photo Booth Modal

private struct LiveBoothCountdownModal: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var settings: AppSettings

    @StateObject private var camera = CameraSessionManager()

    let shotCount: Int
    let stock: FilmStock
    let onFinish: ([UIImage]) -> Void

    @State private var captured: [UIImage] = []
    @State private var countdownValue: Int = 0
    @State private var isRunningSession: Bool = false
    @State private var flashVisible: Bool = false
    @State private var sessionTask: Task<Void, Never>? = nil

    var body: some View {
        ZStack {
            LumiTheme.canvas.ignoresSafeArea()

            VStack(spacing: 16) {
                // Top Bar
                HStack {
                    Button {
                        sessionTask?.cancel()
                        camera.stopSession()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(LumiTheme.ivory)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(LumiTheme.card))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    QuartzLEDBadge(text: "\(captured.count) / \(shotCount)")

                    Spacer()

                    Button {
                        camera.flipCamera()
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(LumiTheme.ivory)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(LumiTheme.card))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)

                // Live Preview Stage with Giant Countdown Numeral
                ZStack {
                    if let preview = camera.livePreviewImage {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color.black
                    }

                    if countdownValue > 0 {
                        Text("\(countdownValue)")
                            .font(.system(size: 112, weight: .black, design: .rounded))
                            .foregroundColor(LumiTheme.ivory)
                            .shadow(color: LumiTheme.amber.opacity(0.85), radius: 22)
                            .transition(.scale.combined(with: .opacity))
                    }

                    if flashVisible {
                        Color.white.opacity(0.92)
                    }
                }
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(LumiTheme.amber.opacity(0.55), lineWidth: 1.5))
                .padding(.horizontal, 18)

                // Captured Strip Thumbnails Progress Row
                HStack(spacing: 10) {
                    ForEach(0..<shotCount, id: \.self) { idx in
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LumiTheme.card)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(idx == captured.count && isRunningSession ? LumiTheme.amber : LumiTheme.hairline, lineWidth: 1.5))
                            if idx < captured.count {
                                Image(uiImage: captured[idx])
                                    .resizable()
                                    .scaledToFill()
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            } else {
                                Text("\(idx + 1)")
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundColor(LumiTheme.muted)
                            }
                        }
                        .frame(height: 68)
                    }
                }
                .padding(.horizontal, 18)

                Spacer()

                // Start Countdown Button
                Button {
                    startAutoBoothSequence()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isRunningSession ? "camera.metering.center.weighted" : "play.fill")
                        Text(isRunningSession
                             ? settings.t("Pose! Shooting \(captured.count + 1) of \(shotCount)...", "摆好姿势！正在连拍第 \(captured.count + 1)/\(shotCount) 张...")
                             : settings.t("Start 3-Sec Auto Booth", "开始 3 秒倒计时自动连拍"))
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LumiTheme.amber))
                }
                .buttonStyle(.plain)
                .disabled(isRunningSession)
                .padding(.horizontal, 24)
                .padding(.bottom, 22)
            }
        }
        .onAppear {
            camera.isFrontCamera = true
            camera.updateFilterSettings(stock.defaultRecipe)
            camera.startIfNeeded()
        }
        .onDisappear {
            sessionTask?.cancel()
            camera.stopSession()
        }
    }

    private func startAutoBoothSequence() {
        captured = []
        isRunningSession = true
        sessionTask?.cancel()

        sessionTask = Task {
            for shotIdx in 0..<shotCount {
                if Task.isCancelled { return }
                // Cycle demo scenes nicely if running in demo/simulator mode
                if camera.isDemoMode {
                    let scenes = StudioDemoScene.allCases
                    await MainActor.run {
                        camera.setDemoScene(scenes[shotIdx % scenes.count])
                    }
                }
                for tick in stride(from: 3, through: 1, by: -1) {
                    if Task.isCancelled { return }
                    await MainActor.run {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                            countdownValue = tick
                        }
                        HapticsSoundEngine.shared.playCountdownBeep(settings: settings)
                    }
                    try? await Task.sleep(nanoseconds: 850_000_000)
                }

                await MainActor.run {
                    countdownValue = 0
                    HapticsSoundEngine.shared.playShutter(settings: settings)
                    withAnimation(.easeOut(duration: 0.08)) { flashVisible = true }
                }

                if let result = await camera.capturePhoto(settings: stock.defaultRecipe, aspectRatio: .threeFour) {
                    await MainActor.run {
                        captured.append(result.raw)
                    }
                }

                try? await Task.sleep(nanoseconds: 160_000_000)
                await MainActor.run {
                    withAnimation(.easeIn(duration: 0.16)) { flashVisible = false }
                }
                try? await Task.sleep(nanoseconds: 420_000_000)
            }

            await MainActor.run {
                isRunningSession = false
                camera.stopSession()
                onFinish(captured)
                dismiss()
            }
        }
    }
}
