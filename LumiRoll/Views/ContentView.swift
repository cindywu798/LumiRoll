import SwiftUI

enum MainTab: Int, CaseIterable, Identifiable {
    case camera = 0
    case darkroom = 1
    case booth = 2
    case rolls = 3

    var id: Int { rawValue }

    var iconName: String {
        switch self {
        case .camera: return "camera.aperture"
        case .darkroom: return "wand.and.stars"
        case .booth: return "rectangle.grid.1x2"
        case .rolls: return "film.stack"
        }
    }

    var title: BiText {
        switch self {
        case .camera: return BiText(en: "Camera", zh: "胶片相机")
        case .darkroom: return BiText(en: "Darkroom", zh: "暗房精修")
        case .booth: return BiText(en: "4-Cut", zh: "人生四格")
        case .rolls: return BiText(en: "Rolls", zh: "胶卷柜")
        }
    }
}

struct InstantDevelopPayload: Identifiable {
    let id = UUID()
    let developedPhoto: UIImage
    let stock: FilmStock
    let initialCaption: String
}

struct ContentView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    @State private var selectedTab: MainTab = .camera
    @State private var showSettingsSheet = false
    @State private var instantPayload: InstantDevelopPayload? = nil
    @State private var darkroomIncomingPhoto: UIImage? = nil
    @State private var darkroomIncomingStock: FilmStock? = nil
    @State private var toastMessage: String? = nil

    var body: some View {
        ZStack(alignment: .top) {
            LumiTheme.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                // Active Tab Content
                Group {
                    switch selectedTab {
                    case .camera:
                        CameraTabView(
                            onShowInstantPrint: { photo, stock in
                                instantPayload = InstantDevelopPayload(
                                    developedPhoto: photo,
                                    stock: stock,
                                    initialCaption: ""
                                )
                            },
                            onOpenSettings: { showSettingsSheet = true },
                            onToast: showToast
                        )
                    case .darkroom:
                        DarkroomTabView(
                            incomingPhoto: $darkroomIncomingPhoto,
                            incomingStock: $darkroomIncomingStock,
                            onShowInstantPrint: { photo, stock, caption in
                                instantPayload = InstantDevelopPayload(
                                    developedPhoto: photo,
                                    stock: stock,
                                    initialCaption: caption
                                )
                            },
                            onOpenSettings: { showSettingsSheet = true },
                            onToast: showToast
                        )
                    case .booth:
                        PhotoBoothTabView(
                            onOpenSettings: { showSettingsSheet = true },
                            onToast: showToast
                        )
                    case .rolls:
                        ContactSheetTabView(
                            onSendToDarkroom: { image, stock in
                                darkroomIncomingPhoto = image
                                darkroomIncomingStock = stock
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedTab = .darkroom
                                }
                            },
                            onTriggerInstantPrint: { image, stock, caption in
                                instantPayload = InstantDevelopPayload(
                                    developedPhoto: image,
                                    stock: stock,
                                    initialCaption: caption
                                )
                            },
                            onOpenSettings: { showSettingsSheet = true },
                            onToast: showToast
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Custom Brushed Titanium Bottom Tab Bar
                darkroomTabBar
            }

            // Floating Darkroom Toast Banner
            if let message = toastMessage {
                DarkroomToastView(message: message)
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
            }
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsSheetView(onToast: showToast)
                .environmentObject(settings)
                .environmentObject(rollStore)
        }
        .fullScreenCover(item: $instantPayload) { payload in
            ShakeDevelopModalView(
                photo: payload.developedPhoto,
                stock: payload.stock,
                initialCaption: payload.initialCaption,
                onToast: showToast
            )
            .environmentObject(settings)
            .environmentObject(rollStore)
        }
    }

    private var darkroomTabBar: some View {
        HStack(spacing: 4) {
            ForEach(MainTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    HapticsSoundEngine.shared.playTap(settings: settings)
                    withAnimation(.easeOut(duration: 0.18)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if isSelected {
                                Capsule()
                                    .fill(LumiTheme.amber.opacity(0.16))
                                    .frame(width: 48, height: 28)
                            }
                            Image(systemName: tab.iconName)
                                .font(.system(size: 17, weight: isSelected ? .semibold : .regular))
                                .foregroundColor(isSelected ? LumiTheme.amber : LumiTheme.muted)
                        }
                        Text(settings.t(tab.title))
                            .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                            .foregroundColor(isSelected ? LumiTheme.ivory : LumiTheme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(
            LumiTheme.surface
                .overlay(alignment: .top) {
                    Rectangle().fill(LumiTheme.hairline).frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func showToast(_ text: String) {
        HapticsSoundEngine.shared.playSuccessToast(settings: settings)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            toastMessage = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.3) {
            if toastMessage == text {
                withAnimation(.easeOut(duration: 0.25)) {
                    toastMessage = nil
                }
            }
        }
    }
}
