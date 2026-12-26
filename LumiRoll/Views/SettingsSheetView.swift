import SwiftUI

struct SettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    let onToast: (String) -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                LumiTheme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        // Brand Card
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(LinearGradient(colors: [LumiTheme.card, Color.black], startPoint: .top, endPoint: .bottom))
                                    .frame(width: 58, height: 58)
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(LumiTheme.amber.opacity(0.45), lineWidth: 1))
                                Image(systemName: "camera.aperture")
                                    .font(.system(size: 26, weight: .semibold))
                                    .foregroundColor(LumiTheme.amber)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("LumiRoll · 光卷暗房")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(LumiTheme.ivory)
                                Text(settings.t(
                                    "100% On-Device 35mm Film & Instant Studio",
                                    "100% 本地离线 35mm 胶片与拍立得暗房"
                                ))
                                .font(.system(size: 12.5))
                                .foregroundColor(LumiTheme.muted)
                            }
                            Spacer()
                        }
                        .padding(16)
                        .background(cardBackground)

                        // Language Switcher
                        VStack(alignment: .leading, spacing: 12) {
                            sectionTitle(settings.t("LANGUAGE", "界面语言"))
                            HStack(spacing: 10) {
                                ForEach(AppLanguage.allCases) { lang in
                                    let active = settings.language == lang
                                    Button {
                                        HapticsSoundEngine.shared.playDialTick(settings: settings)
                                        settings.language = lang
                                    } label: {
                                        Text(lang.displayName)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(active ? .black : LumiTheme.ivory)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 11)
                                            .background(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .fill(active ? LumiTheme.amber : LumiTheme.surface)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(16)
                        .background(cardBackground)

                        // Camera & Darkroom Preferences
                        VStack(alignment: .leading, spacing: 14) {
                            sectionTitle(settings.t("CAMERA & TACTILE FEEL", "相机手感与冲洗偏好"))

                            toggleRow(
                                icon: "speaker.wave.2.fill",
                                title: settings.t("Mechanical Shutter & Motor Audio", "拟物机械快门与过片音效"),
                                isOn: $settings.soundEnabled
                            )
                            Divider().background(LumiTheme.hairline)

                            toggleRow(
                                icon: "iphone.radiowaves.left.and.right",
                                title: settings.t("Tactile Haptic Detents", "物理刻度与摇晃震动反馈"),
                                isOn: $settings.hapticsEnabled
                            )
                            Divider().background(LumiTheme.hairline)

                            toggleRow(
                                icon: "sparkles.rectangle.stack",
                                title: settings.t("Shake-to-Develop Instant Sheet on Capture", "拍摄后弹出摇一摇拍立得显影"),
                                isOn: $settings.instantPrintOnCapture
                            )
                            Divider().background(LumiTheme.hairline)

                            toggleRow(
                                icon: "photo.badge.arrow.down",
                                title: settings.t("Auto-Save Shots to iOS Photos", "拍摄后自动保存到系统相册"),
                                isOn: $settings.autoSaveToPhotos
                            )
                        }
                        .padding(16)
                        .background(cardBackground)

                        // Default Quartz Date Stamp
                        VStack(alignment: .leading, spacing: 12) {
                            sectionTitle(settings.t("DEFAULT QUARTZ DATE STAMP", "默认石英胶片日期印记"))
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                ForEach(DateStampStyle.allCases) { style in
                                    let active = settings.defaultDateStamp == style
                                    Button {
                                        HapticsSoundEngine.shared.playDialTick(settings: settings)
                                        settings.defaultDateStamp = style
                                    } label: {
                                        Text(settings.t(style.title))
                                            .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                            .foregroundColor(active ? .black : LumiTheme.ivory)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .background(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .fill(active ? LumiTheme.amber : LumiTheme.surface)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(16)
                        .background(cardBackground)

                        // Privacy & Sample Roll Management
                        VStack(alignment: .leading, spacing: 12) {
                            sectionTitle(settings.t("ON-DEVICE PRIVACY", "100% 本地隐私保障"))
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundColor(Color(red: 0.30, green: 0.80, blue: 0.56))
                                    .font(.system(size: 18))
                                Text(settings.t(
                                    "Every film emulsion, halation glow, instant print, and 4-cut strip is rendered locally on your iPhone GPU. Zero cloud uploads, zero accounts, zero tracking.",
                                    "每一张胶片冲洗、红晕光晕、拍立得显影与人生四格都在你的 iPhone 本机 GPU 完成，零上传、零账号、零广告追踪。"
                                ))
                                .font(.system(size: 13))
                                .foregroundColor(LumiTheme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                            }

                            if rollStore.items.contains(where: \.isSample) {
                                Button(role: .destructive) {
                                    rollStore.clearAllSamples()
                                    onToast(settings.t("Starter samples removed", "已清除示例样片"))
                                } label: {
                                    HStack {
                                        Image(systemName: "trash")
                                        Text(settings.t("Remove Starter Sample Photos", "清除初始暗房示例样片"))
                                    }
                                    .font(.system(size: 13, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(LumiTheme.safelight.opacity(0.16)))
                                }
                                .foregroundColor(LumiTheme.safelight)
                                .padding(.top, 4)
                            }
                        }
                        .padding(16)
                        .background(cardBackground)
                    }
                    .padding(16)
                }
            }
            .navigationTitle(settings.t("Darkroom Settings", "暗房设置"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.t("Done", "完成")) {
                        dismiss()
                    }
                    .foregroundColor(LumiTheme.amber)
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(LumiTheme.card)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(LumiTheme.hairline, lineWidth: 1))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .tracking(1.4)
            .foregroundColor(LumiTheme.muted)
    }

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundColor(LumiTheme.amber)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(LumiTheme.ivory)
            }
        }
        .tint(LumiTheme.amber)
    }
}
