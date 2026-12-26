import SwiftUI

/// SIGNATURE VIRAL FEATURE:
/// Instant film card slides out of a dark camera ejection slot in milky chemical fog,
/// then physically clears from 0% -> 100% as the user SHAKES their iPhone (CoreMotion) or warms it with a thumb hold!
struct ShakeDevelopModalView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    let photo: UIImage
    let stock: FilmStock
    let initialCaption: String
    let onToast: (String) -> Void

    @StateObject private var shakeEngine = ShakeDevelopEngine()

    @State private var selectedPaper: InstantPaperTheme = .classicCream
    @State private var caption: String = ""
    @State private var hasEjected: Bool = false
    @State private var wobbleAngle: Double = 0.0
    @State private var isSaving: Bool = false
    @State private var savedToRoll: Bool = false
    @State private var sharePayload: IdentifiableShareImage? = nil

    var body: some View {
        ZStack {
            // Deep atmospheric darkroom backdrop
            RadialGradient(
                colors: [Color(red: 0.13, green: 0.10, blue: 0.08), LumiTheme.canvas],
                center: .center,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                // Top Header Bar
                HStack {
                    Button {
                        shakeEngine.stop()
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

                    VStack(spacing: 2) {
                        Text(settings.t("INSTANT DARKROOM", "摇一摇拍立得显影"))
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .tracking(1.6)
                            .foregroundColor(LumiTheme.amber)
                        Text(shakeEngine.isComplete
                             ? settings.t("Print Fully Developed!", "化学显影完成 · 可签名分享")
                             : settings.t("Shake iPhone or Hold Print to Develop", "轻轻摇晃手机 · 或长按相纸掌心加速"))
                            .font(.system(size: 11.5))
                            .foregroundColor(LumiTheme.muted)
                    }

                    Spacer()

                    if !shakeEngine.isComplete {
                        Button {
                            shakeEngine.finishImmediately()
                        } label: {
                            Text(settings.t("Skip", "直出"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(LumiTheme.amber)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(LumiTheme.card))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(width: 34, height: 34)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)

                // Vintage Camera Ejection Roller Slot
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.black)
                    .frame(height: 12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(LumiTheme.hairline, lineWidth: 1)
                    )
                    .padding(.horizontal, 36)

                // Ejecting Instant Print Card with Live Chemical Fog Clearing
                instantPrintCardView
                    .rotationEffect(.degrees(wobbleAngle))
                    .offset(y: hasEjected ? 0 : -150)
                    .opacity(hasEjected ? 1.0 : 0.0)
                    .animation(.spring(response: 0.72, dampingFraction: 0.78), value: hasEjected)
                    .onLongPressGesture(minimumDuration: 0.1, pressing: { pressing in
                        shakeEngine.isWarmingWithFinger = pressing
                    }, perform: {})

                // Live Chemical Progress Gauge + Shake Boost Button
                if !shakeEngine.isComplete {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: shakeEngine.isShaking ? "iphone.radiowaves.left.and.right" : "hand.raised.fingers.spread")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(LumiTheme.amber)
                            ProgressView(value: shakeEngine.progress)
                                .tint(LumiTheme.amber)
                            Text("\(Int(shakeEngine.progress * 100))%")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(LumiTheme.ivory)
                                .frame(width: 40, alignment: .trailing)
                        }
                        .padding(.horizontal, 24)

                        Button {
                            shakeEngine.triggerManualShakeBoost()
                            triggerWobble()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "waveform.path.ecg")
                                Text(settings.t("Tap / Shake to Accelerate Chemistry", "点按或摇晃手机加速显影"))
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 11)
                            .background(Capsule().fill(LumiTheme.amber))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    // Post-Develop Customization: Collectible Papers + Handwritten Caption + Save & Share
                    VStack(spacing: 12) {
                        // Caption Input
                        HStack(spacing: 8) {
                            Image(systemName: "pencil.line")
                                .foregroundColor(LumiTheme.amber)
                            TextField(
                                settings.t("Add handwritten note on print...", "给这张拍立得写一句手写心情..."),
                                text: $caption
                            )
                            .font(.system(size: 14))
                            .foregroundColor(LumiTheme.ivory)
                            .submitLabel(.done)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(LumiTheme.card))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(LumiTheme.hairline, lineWidth: 1))
                        .padding(.horizontal, 20)

                        // 6 Collectible Paper Swatches
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(InstantPaperTheme.allCases) { paper in
                                    let active = selectedPaper == paper
                                    Button {
                                        HapticsSoundEngine.shared.playDialTick(settings: settings)
                                        selectedPaper = paper
                                    } label: {
                                        HStack(spacing: 6) {
                                            Circle()
                                                .fill(paper.swiftUIPaper)
                                                .frame(width: 14, height: 14)
                                                .overlay(Circle().stroke(paper.swiftUIAccent, lineWidth: 1.5))
                                            Text(settings.t(paper.title))
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundColor(active ? .black : LumiTheme.ivory)
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(active ? LumiTheme.amber : LumiTheme.card))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                        }

                        // Primary Export Actions
                        HStack(spacing: 12) {
                            Button {
                                saveInstantCard()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: savedToRoll ? "checkmark.circle.fill" : "square.and.arrow.down.fill")
                                    Text(savedToRoll
                                         ? settings.t("Saved!", "已保存！")
                                         : settings.t("Save to Photos", "存胶卷并入相册"))
                                }
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LumiTheme.amber))
                            }
                            .buttonStyle(.plain)
                            .disabled(isSaving)

                            Button {
                                shareInstantCard()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "square.and.arrow.up")
                                    Text(settings.t("Share", "分享"))
                                }
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(LumiTheme.ivory)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 13)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LumiTheme.card))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LumiTheme.hairline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 20)
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                Spacer(minLength: 4)
            }
        }
        .onAppear {
            caption = initialCaption
            HapticsSoundEngine.shared.playInstantEject(settings: settings)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                hasEjected = true
            }
            shakeEngine.start(settings: settings) {
                // Auto-archive cleanly upon full development if user wants
            }
        }
        .onDisappear {
            shakeEngine.stop()
        }
        .onChange(of: shakeEngine.shakeCount) { _ in
            triggerWobble()
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: [payload.image])
        }
    }

    // MARK: - Live Tactile Instant Print Card

    private var instantPrintCardView: some View {
        let p = shakeEngine.progress
        let blurRadius = CGFloat(max(0.0, (1.0 - p) * 20.0))
        let fogOpacity = max(0.0, pow(1.0 - p, 1.35) * 0.94)
        let saturation = 0.15 + 0.85 * p
        let contrast = 0.55 + 0.45 * p

        return VStack(spacing: 0) {
            ZStack {
                // Recessed chemical frame
                Color.black

                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .saturation(saturation)
                    .contrast(contrast)
                    .blur(radius: blurRadius)

                // Authentic un-developed teal-slate chemical emulsion fog
                LinearGradient(
                    colors: [
                        Color(red: 0.24, green: 0.34, blue: 0.35),
                        Color(red: 0.17, green: 0.23, blue: 0.26)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(fogOpacity)

                // Subtle glossy sheen across instant film plastic coat
                LinearGradient(
                    colors: [Color.white.opacity(0.18), Color.clear, Color.white.opacity(0.06)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .allowsHitTesting(false)
            }
            .aspectRatio(1.0, contentMode: .fit)
            .clipped()
            .overlay(Rectangle().stroke(Color.black.opacity(0.20), lineWidth: 1.5))

            // Iconic wide instant paper chin with handwritten caption
            VStack(spacing: 4) {
                Text(caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? (shakeEngine.isComplete ? "LumiRoll · \(stock.code)" : settings.t("Developing...", "化学显影中..."))
                     : caption)
                    .font(.custom("MarkerFelt-Thin", size: 20))
                    .foregroundColor(selectedPaper.swiftUIInk)
                    .lineLimit(1)

                Text("\(shortToday())  ·  \(stock.code)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundColor(selectedPaper.swiftUIAccent.opacity(0.85))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 16)
            .padding(.bottom, 18)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .background(
            ZStack {
                selectedPaper.swiftUIPaper
                if selectedPaper == .starlightGold {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(selectedPaper.swiftUIAccent.opacity(0.6), lineWidth: 1.5)
                        .padding(6)
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .shadow(color: .black.opacity(0.65), radius: 22, y: 12)
        .padding(.horizontal, 42)
    }

    private func triggerWobble() {
        withAnimation(.easeInOut(duration: 0.08)) {
            wobbleAngle = (shakeEngine.shakeCount % 2 == 0) ? 3.5 : -3.5
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
                wobbleAngle = 0
            }
        }
    }

    private func shortToday() -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy.MM.dd"
        return df.string(from: Date())
    }

    private func renderFinalCard() -> UIImage {
        FilmEngine.shared.renderInstantPrintCard(
            photo: photo,
            paper: selectedPaper,
            caption: caption,
            stock: stock
        )
    }

    private func saveInstantCard() {
        guard !isSaving else { return }
        isSaving = true
        let finalCard = renderFinalCard()
        rollStore.saveItem(
            image: finalCard,
            stock: stock,
            kind: .instantPrint,
            caption: caption.isEmpty ? "Instant · \(stock.code)" : caption
        )
        Task {
            let savedToPhotos = await rollStore.saveToPhotosLibrary(finalCard)
            await MainActor.run {
                isSaving = false
                savedToRoll = true
                if savedToPhotos {
                    onToast(settings.t("Saved Instant Print to Photos & Roll!", "拍立得已存入胶卷柜与相册！"))
                } else {
                    onToast(settings.t("Saved to Film Roll Archive!", "拍立得已存入胶卷柜！"))
                }
            }
        }
    }

    private func shareInstantCard() {
        let finalCard = renderFinalCard()
        if !savedToRoll {
            rollStore.saveItem(
                image: finalCard,
                stock: stock,
                kind: .instantPrint,
                caption: caption.isEmpty ? "Instant · \(stock.code)" : caption
            )
            savedToRoll = true
        }
        sharePayload = IdentifiableShareImage(image: finalCard)
    }
}
