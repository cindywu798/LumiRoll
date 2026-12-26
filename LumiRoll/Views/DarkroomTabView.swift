import PhotosUI
import SwiftUI

private enum DarkroomToolTab: Int, CaseIterable, Identifiable {
    case film = 0
    case tune = 1
    case frame = 2

    var id: Int { rawValue }

    var title: BiText {
        switch self {
        case .film: return BiText(en: "Emulsion", zh: "胶片配方")
        case .tune: return BiText(en: "Lab Tune", zh: "暗房精调")
        case .frame: return BiText(en: "Frames", zh: "晒图相框")
        }
    }

    var icon: String {
        switch self {
        case .film: return "film"
        case .tune: return "slider.horizontal.3"
        case .frame: return "photo.artframe"
        }
    }
}

struct DarkroomTabView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    @Binding var incomingPhoto: UIImage?
    @Binding var incomingStock: FilmStock?

    let onShowInstantPrint: (UIImage, FilmStock, String) -> Void
    let onOpenSettings: () -> Void
    let onToast: (String) -> Void

    @State private var sourceImage: UIImage? = nil
    @State private var previewImage: UIImage? = nil
    @State private var recipe: PhotoEditSettings = FilmStock.solar400.defaultRecipe
    @State private var selectedTool: DarkroomToolTab = .film
    @State private var selectedTemplate: ExportFrameTemplate = .rawFilm
    @State private var instantPaper: InstantPaperTheme = .classicCream
    @State private var caption: String = ""
    @State private var cinemaLineEN: String = "Some moments stay golden forever."
    @State private var cinemaLineZH: String = "有些瞬间，永远停在那一格胶片里。"

    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var isShowingOriginal: Bool = false
    @State private var isRendering: Bool = false
    @State private var demoSceneIndex: Int = 0
    @State private var sharePayload: IdentifiableShareImage? = nil
    @State private var renderTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(spacing: 0) {
            // Top Darkroom Header
            headerBar
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)

            // Live Interactive Canvas Preview (Hold to compare Before/After)
            previewCanvas
                .padding(.horizontal, 16)

            // Tool Mode Segmented Switcher
            HStack(spacing: 6) {
                ForEach(DarkroomToolTab.allCases) { tab in
                    let active = selectedTool == tab
                    Button {
                        HapticsSoundEngine.shared.playTap(settings: settings)
                        selectedTool = tab
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 12, weight: .semibold))
                            Text(settings.t(tab.title))
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundColor(active ? .black : LumiTheme.ivory)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(active ? LumiTheme.amber : LumiTheme.card))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)

            // Tool Control Deck
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    switch selectedTool {
                    case .film:
                        emulsionControlPanel
                    case .tune:
                        labTuneControlPanel
                    case .frame:
                        frameStudioPanel
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            .frame(height: 186)

            // Export Action Strip
            actionFooter
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .background(LumiTheme.canvas)
        .onAppear {
            loadInitialImageIfNeeded()
        }
        .onChange(of: incomingPhoto) { newPhoto in
            if let newPhoto {
                sourceImage = FilmEngine.shared.normalizedUIImage(newPhoto, maxDimension: 1800)
                if let st = incomingStock {
                    recipe = st.defaultRecipe
                }
                incomingPhoto = nil
                incomingStock = nil
                scheduleRender()
            }
        }
        .onChange(of: pickerItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImg = UIImage(data: data) {
                    await MainActor.run {
                        sourceImage = FilmEngine.shared.normalizedUIImage(uiImg, maxDimension: 1800)
                        scheduleRender()
                    }
                }
                await MainActor.run { pickerItem = nil }
            }
        }
        .onChange(of: recipe) { _ in scheduleRender() }
        .onChange(of: selectedTemplate) { _ in scheduleRender() }
        .onChange(of: instantPaper) { _ in scheduleRender() }
        .onChange(of: caption) { _ in
            if selectedTemplate == .instantCard || selectedTemplate == .museumExif {
                scheduleRender()
            }
        }
        .onChange(of: cinemaLineEN) { _ in
            if selectedTemplate == .cinemaLetterbox { scheduleRender() }
        }
        .onChange(of: cinemaLineZH) { _ in
            if selectedTemplate == .cinemaLetterbox { scheduleRender() }
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: [payload.image])
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(settings.t("DARKROOM LAB", "胶片暗房精修"))
                    .font(.system(size: 13, weight: .black, design: .monospaced))
                    .tracking(1.4)
                    .foregroundColor(LumiTheme.amber)
                Text(settings.t(recipe.stock.title))
                    .font(.system(size: 11.5))
                    .foregroundColor(LumiTheme.muted)
            }

            Spacer()

            // Load Sample Scene Cycle
            Button {
                HapticsSoundEngine.shared.playDialTick(settings: settings)
                let scenes = StudioDemoScene.allCases
                demoSceneIndex = (demoSceneIndex + 1) % scenes.count
                sourceImage = FilmEngine.shared.generateStudioScene(scenes[demoSceneIndex], size: CGSize(width: 1080, height: 1440))
                scheduleRender()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11))
                    Text(settings.t("Sample", "换样片"))
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundColor(LumiTheme.ivory)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(LumiTheme.card))
                .overlay(Capsule().stroke(LumiTheme.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)

            // Import From Photos Library
            let importTitle = settings.t("Import", "选照片")
            PhotosPicker(selection: $pickerItem, matching: .images) {
                HStack(spacing: 4) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 12))
                    Text(importTitle)
                        .font(.system(size: 11.5, weight: .bold))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(LumiTheme.amber))
            }
            .buttonStyle(.plain)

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
    }

    // MARK: - Live Preview Canvas

    private var previewCanvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(LumiTheme.hairline, lineWidth: 1))

            if let displayImg = (isShowingOriginal ? sourceImage : (previewImage ?? sourceImage)) {
                Image(uiImage: displayImg)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(10)
            } else {
                ProgressView().tint(LumiTheme.amber)
            }

            // Hold-for-Original Comparison Pill
            VStack {
                HStack {
                    if isShowingOriginal {
                        QuartzLEDBadge(text: settings.t("ORIGINAL RAW", "对比原图"), color: LumiTheme.ivory)
                    } else if isRendering {
                        QuartzLEDBadge(text: settings.t("DEVELOPING...", "冲洗中..."))
                    }
                    Spacer()
                    Text(settings.t("Hold to Compare", "长按对比原图"))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(LumiTheme.ivory.opacity(0.75))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.black.opacity(0.62)))
                }
                .padding(12)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onLongPressGesture(minimumDuration: 0.08, pressing: { pressing in
            isShowingOriginal = pressing
        }, perform: {})
    }

    // MARK: - Tool Panels

    private var emulsionControlPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FilmStock.allCases) { stock in
                        FilmCanisterChip(
                            stock: stock,
                            isSelected: recipe.stock == stock,
                            language: settings.language
                        )
                        .onTapGesture {
                            HapticsSoundEngine.shared.playDialTick(settings: settings)
                            let keepDate = recipe.dateStamp
                            recipe = stock.defaultRecipe
                            recipe.dateStamp = keepDate
                        }
                    }
                }
            }

            // Quartz Date Stamp Row
            HStack(spacing: 6) {
                Text(settings.t("DATE", "日期印"))
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(LumiTheme.muted)
                    .frame(width: 48, alignment: .leading)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(DateStampStyle.allCases) { style in
                            let active = recipe.dateStamp == style
                            Button {
                                HapticsSoundEngine.shared.playDialTick(settings: settings)
                                recipe.dateStamp = style
                            } label: {
                                Text(settings.t(style.title))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(active ? .black : LumiTheme.ivory)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(active ? LumiTheme.amber : LumiTheme.card))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var labTuneControlPanel: some View {
        VStack(spacing: 10) {
            sliderRow(label: settings.t("Exposure", "曝光 EV"), value: $recipe.exposure, range: -1.0...1.0, format: "%+.2f")
            sliderRow(label: settings.t("Warmth", "暖调色温"), value: $recipe.warmth, range: -1.0...1.0, format: "%+.2f")
            sliderRow(label: settings.t("Film Grain", "胶片颗粒"), value: $recipe.grain, range: 0.0...1.0, format: "%.0f%%", multiplier: 100)
            sliderRow(label: settings.t("Halation", "红晕黑柔"), value: $recipe.halation, range: 0.0...1.0, format: "%.0f%%", multiplier: 100)
            sliderRow(label: settings.t("Vignette", "复古暗角"), value: $recipe.vignette, range: 0.0...1.0, format: "%.0f%%", multiplier: 100)
            sliderRow(label: settings.t("Light Leak", "光学漏光"), value: $recipe.lightLeak, range: 0.0...1.0, format: "%.0f%%", multiplier: 100)

            // Light Leak Style Picker
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(LightLeakStyle.allCases) { style in
                        let active = recipe.lightLeakStyle == style
                        Button {
                            HapticsSoundEngine.shared.playDialTick(settings: settings)
                            recipe.lightLeakStyle = style
                            if recipe.lightLeak < 0.15 { recipe.lightLeak = 0.40 }
                        } label: {
                            Text(settings.t(style.title))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(active ? .black : LumiTheme.ivory)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(active ? LumiTheme.amber : LumiTheme.card))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func sliderRow(
        label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        format: String,
        multiplier: Double = 1.0
    ) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(LumiTheme.ivory)
                .frame(width: 72, alignment: .leading)
            Slider(value: value, in: range)
                .tint(LumiTheme.amber)
            Text(String(format: format, value.wrappedValue * multiplier))
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(LumiTheme.amber)
                .frame(width: 44, alignment: .trailing)
        }
    }

    private var frameStudioPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 6 Export Frame Templates
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ExportFrameTemplate.allCases) { tpl in
                        let active = selectedTemplate == tpl
                        Button {
                            HapticsSoundEngine.shared.playDialTick(settings: settings)
                            selectedTemplate = tpl
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: tpl.iconName)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(active ? .black : LumiTheme.amber)
                                Text(settings.t(tpl.title))
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(active ? .black : LumiTheme.ivory)
                            }
                            .frame(width: 82, height: 58)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(active ? LumiTheme.amber : LumiTheme.card))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(active ? LumiTheme.amber : LumiTheme.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Context-specific Frame Customization
            if selectedTemplate == .instantCard {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(InstantPaperTheme.allCases) { paper in
                            let active = instantPaper == paper
                            Button {
                                HapticsSoundEngine.shared.playDialTick(settings: settings)
                                instantPaper = paper
                            } label: {
                                HStack(spacing: 5) {
                                    Circle().fill(paper.swiftUIPaper).frame(width: 12, height: 12)
                                        .overlay(Circle().stroke(paper.swiftUIAccent, lineWidth: 1))
                                    Text(settings.t(paper.title))
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(active ? .black : LumiTheme.ivory)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(active ? LumiTheme.amber : LumiTheme.card))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                captionInputField(placeholder: settings.t("Handwritten print note...", "输入拍立得手写备注..."), text: $caption)
            } else if selectedTemplate == .cinemaLetterbox {
                captionInputField(placeholder: settings.t("Chinese subtitle...", "中文电影台词..."), text: $cinemaLineZH)
                captionInputField(placeholder: settings.t("English subtitle...", "英文双语台词..."), text: $cinemaLineEN)
            } else if selectedTemplate == .museumExif {
                captionInputField(placeholder: settings.t("Gallery title (optional)...", "画廊作品标题（可选）..."), text: $caption)
            }
        }
    }

    private func captionInputField(placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "text.quote")
                .font(.system(size: 12))
                .foregroundColor(LumiTheme.amber)
            TextField(placeholder, text: text)
                .font(.system(size: 12.5))
                .foregroundColor(LumiTheme.ivory)
                .submitLabel(.done)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(LumiTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(LumiTheme.hairline, lineWidth: 1))
    }

    // MARK: - Export Action Footer

    private var actionFooter: some View {
        HStack(spacing: 10) {
            // Shake-to-Develop Instant Print Trigger
            Button {
                guard let base = sourceImage else { return }
                let graded = FilmEngine.shared.developUIImage(base, settings: recipe, maxDimension: 1800, includeDateStamp: false)
                onShowInstantPrint(graded, recipe.stock, caption)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                    Text(settings.t("Shake Print", "摇晃拍立得"))
                }
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(LumiTheme.amber)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12).fill(LumiTheme.card))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(LumiTheme.amber.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)

            // Save Full-Res Export
            Button {
                exportDarkroomPrint(openShare: false)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.down.fill")
                    Text(settings.t("Save HD", "导出存相册"))
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12).fill(LumiTheme.amber))
            }
            .buttonStyle(.plain)

            // Share Sheet
            Button {
                exportDarkroomPrint(openShare: true)
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(LumiTheme.ivory)
                    .frame(width: 46, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12).fill(LumiTheme.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(LumiTheme.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Rendering Pipeline

    private func loadInitialImageIfNeeded() {
        if let incoming = incomingPhoto {
            sourceImage = FilmEngine.shared.normalizedUIImage(incoming, maxDimension: 1800)
            if let st = incomingStock { recipe = st.defaultRecipe }
            incomingPhoto = nil
            incomingStock = nil
            scheduleRender()
            return
        }
        guard sourceImage == nil else { return }
        sourceImage = FilmEngine.shared.generateStudioScene(.tokyoNeonRain, size: CGSize(width: 1080, height: 1440))
        recipe = FilmStock.neon800T.defaultRecipe
        scheduleRender()
    }

    private func scheduleRender() {
        guard let src = sourceImage else { return }
        let currentRecipe = recipe
        let tpl = selectedTemplate
        let paper = instantPaper
        let cap = caption
        let cEN = cinemaLineEN
        let cZH = cinemaLineZH

        renderTask?.cancel()
        isRendering = true

        renderTask = Task {
            try? await Task.sleep(nanoseconds: 45_000_000)
            if Task.isCancelled { return }

            let output = await Task.detached(priority: .userInitiated) {
                let developed = FilmEngine.shared.developUIImage(
                    src,
                    settings: currentRecipe,
                    maxDimension: 960,
                    includeDateStamp: tpl == .rawFilm
                )
                return FilmEngine.shared.renderFramedExport(
                    developedPhoto: developed,
                    template: tpl,
                    stock: currentRecipe.stock,
                    instantPaper: paper,
                    caption: cap,
                    cinemaSubtitlePrimary: cEN,
                    cinemaSubtitleSecondary: cZH
                )
            }.value

            if Task.isCancelled { return }
            await MainActor.run {
                self.previewImage = output
                self.isRendering = false
            }
        }
    }

    private func exportDarkroomPrint(openShare: Bool) {
        guard let src = sourceImage else { return }
        let currentRecipe = recipe
        let tpl = selectedTemplate
        let paper = instantPaper
        let cap = caption
        let cEN = cinemaLineEN
        let cZH = cinemaLineZH

        Task {
            let finalHD = await Task.detached(priority: .userInitiated) {
                let developed = FilmEngine.shared.developUIImage(
                    src,
                    settings: currentRecipe,
                    maxDimension: 1800,
                    includeDateStamp: tpl == .rawFilm
                )
                return FilmEngine.shared.renderFramedExport(
                    developedPhoto: developed,
                    template: tpl,
                    stock: currentRecipe.stock,
                    instantPaper: paper,
                    caption: cap,
                    cinemaSubtitlePrimary: cEN,
                    cinemaSubtitleSecondary: cZH
                )
            }.value

            await MainActor.run {
                rollStore.saveItem(
                    image: finalHD,
                    stock: currentRecipe.stock,
                    kind: .darkroomPrint,
                    caption: cap.isEmpty ? "\(currentRecipe.stock.code) · \(settings.t(tpl.title))" : cap
                )
                if openShare {
                    sharePayload = IdentifiableShareImage(image: finalHD)
                } else {
                    Task {
                        let ok = await rollStore.saveToPhotosLibrary(finalHD)
                        await MainActor.run {
                            onToast(ok
                                ? settings.t("Saved HD Print to Photos & Roll!", "高清暗房作品已存入相册与胶卷！")
                                : settings.t("Saved to LumiRoll Archive!", "已保存到本地胶卷柜！"))
                        }
                    }
                }
            }
        }
    }
}
