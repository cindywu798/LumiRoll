import SwiftUI
import UIKit

enum LumiTheme {
    static let canvas = Color(red: 0.047, green: 0.043, blue: 0.039)       // #0C0B0A Darkroom Obsidian
    static let surface = Color(red: 0.094, green: 0.088, blue: 0.082)      // #181615 Brushed Gunmetal
    static let card = Color(red: 0.135, green: 0.126, blue: 0.118)         // #22201E Anodized Titanium
    static let amber = Color(red: 0.961, green: 0.510, blue: 0.192)        // #F58231 Quartz Film Amber
    static let safelight = Color(red: 0.910, green: 0.263, blue: 0.180)    // #E8432E Leica Red / Halation
    static let ivory = Color(red: 0.957, green: 0.937, blue: 0.902)        // #F4EFE6 Warm Ivory Text
    static let muted = Color(red: 0.620, green: 0.596, blue: 0.557)        // #9E988E Brushed Aluminum
    static let hairline = Color(red: 1.0, green: 0.957, blue: 0.902).opacity(0.11)
    static let chromeLight = Color(red: 0.86, green: 0.84, blue: 0.81)
    static let chromeDark = Color(red: 0.42, green: 0.40, blue: 0.38)
}

// MARK: - Glowing Quartz Camera LED Readout

struct QuartzLEDBadge: View {
    let text: String
    var color: Color = LumiTheme.amber

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .tracking(1.1)
            .foregroundColor(color)
            .shadow(color: color.opacity(0.55), radius: 5, x: 0, y: 0)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.black.opacity(0.75))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(color.opacity(0.32), lineWidth: 1)
                    )
            )
    }
}

// MARK: - Miniature 35mm Film Canister Chip

struct FilmCanisterChip: View {
    let stock: FilmStock
    let isSelected: Bool
    let language: AppLanguage

    var body: some View {
        VStack(spacing: 6) {
            // Tactile miniature 35mm film cartridge illustration
            VStack(spacing: 0) {
                // Top spool peg
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color(white: 0.24))
                    .frame(width: 14, height: 4)
                // Metallic top lip
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.14)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 44, height: 5)
                // Film canister body with signature stripe
                ZStack {
                    LinearGradient(
                        colors: [stock.canisterAccent, stock.canisterAccent.opacity(0.75)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    HStack(spacing: 0) {
                        stock.canisterSecondary.frame(width: 11)
                        Spacer()
                    }
                    VStack(spacing: 1) {
                        Text(stock.code.components(separatedBy: " ").first ?? stock.code)
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .foregroundColor(.black.opacity(0.85))
                        Text(stock.isoLabel.replacingOccurrences(of: "ISO ", with: ""))
                            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                            .foregroundColor(.black.opacity(0.72))
                    }
                    .padding(.leading, 6)
                }
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                // Metallic bottom lip
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.14)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 44, height: 5)
            }
            .shadow(color: isSelected ? stock.canisterAccent.opacity(0.45) : .black.opacity(0.35), radius: isSelected ? 8 : 3, y: 2)
            .scaleEffect(isSelected ? 1.07 : 0.94)

            Text(stock.title.resolved(language))
                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                .foregroundColor(isSelected ? LumiTheme.ivory : LumiTheme.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(width: 82)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? LumiTheme.card : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isSelected ? stock.canisterAccent.opacity(0.75) : LumiTheme.hairline.opacity(0.5), lineWidth: isSelected ? 1.4 : 0.8)
                )
        )
        .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
    }
}

// MARK: - Machined Knurled Tactile Shutter Button

struct TactileShutterButton: View {
    let isBusy: Bool
    let accent: Color
    let action: () -> Void

    @State private var isPressed = false

    var body: some View {
        Button {
            action()
        } label: {
            ZStack {
                // Machined chrome outer knurled collar
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [LumiTheme.chromeLight, LumiTheme.chromeDark, LumiTheme.chromeLight, Color(white: 0.28), LumiTheme.chromeLight],
                            center: .center
                        )
                    )
                    .frame(width: 78, height: 78)
                    .shadow(color: .black.opacity(0.65), radius: 8, y: 4)

                // Recessed dark metal well
                Circle()
                    .fill(Color(white: 0.08))
                    .frame(width: 66, height: 66)

                // Signature warm copper-amber collar accent
                Circle()
                    .stroke(accent.opacity(0.85), lineWidth: 2.2)
                    .frame(width: 62, height: 62)

                // Convex tactile plunger
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [LumiTheme.ivory, Color(red: 0.82, green: 0.78, blue: 0.72)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 54, height: 54)
                    .overlay(
                        Circle()
                            .fill(LumiTheme.safelight)
                            .frame(width: 10, height: 10)
                            .opacity(isBusy ? 0.35 : 0.92)
                    )
                    .scaleEffect(isPressed ? 0.88 : 1.0)
            }
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    withAnimation(.easeOut(duration: 0.08)) { isPressed = true }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.65)) { isPressed = false }
                }
        )
    }
}

// MARK: - Darkroom Floating Toast

struct DarkroomToastView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(LumiTheme.amber)
                .frame(width: 7, height: 7)
                .shadow(color: LumiTheme.amber, radius: 4)
            Text(message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(LumiTheme.ivory)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(LumiTheme.card.opacity(0.96))
                .overlay(Capsule().stroke(LumiTheme.amber.opacity(0.45), lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        )
    }
}

// MARK: - Share Sheet Wrapper (iOS 16+ Reliable UIImage Sharing)

struct IdentifiableShareImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
