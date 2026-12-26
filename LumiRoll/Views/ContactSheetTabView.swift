import SwiftUI

struct ContactSheetTabView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    let onSendToDarkroom: (UIImage, FilmStock) -> Void
    let onTriggerInstantPrint: (UIImage, FilmStock, String) -> Void
    let onOpenSettings: () -> Void
    let onToast: (String) -> Void

    @State private var favoritesOnly: Bool = false
    @State private var filterStock: FilmStock? = nil
    @State private var inspectedItem: RollItem? = nil
    @State private var sharePayload: IdentifiableShareImage? = nil

    private var filteredItems: [RollItem] {
        rollStore.items.filter { item in
            if favoritesOnly && !item.isFavorite { return false }
            if let st = filterStock, item.stock != st { return false }
            return true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Darkroom Lightbox Header
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(settings.t("35MM CONTACT SHEET", "35mm 底片接触印相柜"))
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .tracking(1.4)
                        .foregroundColor(LumiTheme.amber)
                    Text(settings.t(
                        "\(rollStore.items.count) frames · 100% local private vault",
                        "已收录 \(rollStore.items.count) 格底片 · 100% 本地私密保存"
                    ))
                    .font(.system(size: 11.5))
                    .foregroundColor(LumiTheme.muted)
                }
                Spacer()

                // Export Entire Contact Sheet Poster Button!
                if !filteredItems.isEmpty {
                    Button {
                        exportContactSheetPoster()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "square.grid.3x3.fill")
                                .font(.system(size: 11))
                            Text(settings.t("Proof Sheet", "底片海报"))
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(LumiTheme.amber))
                    }
                    .buttonStyle(.plain)
                }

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
            .padding(.bottom, 10)

            // Filter Pills (All / Favorites / Film Stocks)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    filterPill(
                        label: settings.t("All", "全部"),
                        active: !favoritesOnly && filterStock == nil
                    ) {
                        favoritesOnly = false
                        filterStock = nil
                    }

                    filterPill(
                        label: "♥ " + settings.t("Starred", "精选"),
                        active: favoritesOnly
                    ) {
                        favoritesOnly.toggle()
                    }

                    ForEach(FilmStock.allCases) { stock in
                        let count = rollStore.items.filter { $0.stock == stock }.count
                        if count > 0 {
                            filterPill(
                                label: "\(stock.code) (\(count))",
                                active: filterStock == stock
                            ) {
                                filterStock = (filterStock == stock) ? nil : stock
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 10)

            // 35mm Backlit Contact Sheet Grid
            if filteredItems.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 42))
                        .foregroundColor(LumiTheme.muted.opacity(0.6))
                    Text(settings.t("No frames in this roll yet", "当前筛选下还没有底片"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(LumiTheme.ivory)
                    Text(settings.t(
                        "Capture on the Camera tab or develop a photo in Darkroom.",
                        "去胶片相机随手拍一张，或在暗房精修导入相册照片吧。"
                    ))
                    .font(.system(size: 12.5))
                    .foregroundColor(LumiTheme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
                }
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        // Decorative 35mm Sprocket Edge Header Bar
                        sprocketRail

                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)
                            ],
                            spacing: 14
                        ) {
                            ForEach(filteredItems) { item in
                                contactFrameCell(item: item)
                                    .onTapGesture {
                                        HapticsSoundEngine.shared.playTap(settings: settings)
                                        inspectedItem = item
                                    }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)

                        sprocketRail
                    }
                    .background(Color.black.opacity(0.62))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(LumiTheme.hairline, lineWidth: 1))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
            }
        }
        .background(LumiTheme.canvas)
        .sheet(item: $inspectedItem) { item in
            FrameLoupeSheet(
                item: item,
                onSendToDarkroom: { img in
                    inspectedItem = nil
                    onSendToDarkroom(img, item.stock)
                },
                onTriggerInstantPrint: { img in
                    inspectedItem = nil
                    onTriggerInstantPrint(img, item.stock, item.caption)
                },
                onToast: onToast
            )
            .environmentObject(settings)
            .environmentObject(rollStore)
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: [payload.image])
        }
    }

    private func filterPill(label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            HapticsSoundEngine.shared.playDialTick(settings: settings)
            action()
        } label: {
            Text(label)
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundColor(active ? .black : LumiTheme.ivory)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? LumiTheme.amber : LumiTheme.card))
                .overlay(Capsule().stroke(active ? LumiTheme.amber : LumiTheme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var sprocketRail: some View {
        HStack(spacing: 12) {
            ForEach(0..<12, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LumiTheme.ivory.opacity(0.16))
                    .frame(height: 11)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black)
    }

    private func contactFrameCell(item: RollItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .topTrailing) {
                if let thumb = rollStore.thumbnail(for: item) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .aspectRatio(3.0 / 4.0, contentMode: .fit)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LumiTheme.card)
                        .aspectRatio(3.0 / 4.0, contentMode: .fit)
                }

                if item.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11))
                        .foregroundColor(LumiTheme.safelight)
                        .padding(5)
                        .background(Circle().fill(Color.black.opacity(0.65)))
                        .padding(5)
                }
            }

            HStack(spacing: 4) {
                Text(item.formattedFrameCode)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(LumiTheme.amber)
                Spacer()
                Text(item.stock.code)
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(LumiTheme.muted)
                    .lineLimit(1)
            }
        }
    }

    private func exportContactSheetPoster() {
        let pairs: [(RollItem, UIImage)] = filteredItems.prefix(9).compactMap { item in
            guard let img = rollStore.fullImage(for: item) ?? rollStore.thumbnail(for: item) else { return nil }
            return (item, img)
        }
        guard !pairs.isEmpty else { return }

        Task {
            let poster = await Task.detached(priority: .userInitiated) {
                FilmEngine.shared.renderContactSheet(items: pairs)
            }.value
            await MainActor.run {
                sharePayload = IdentifiableShareImage(image: poster)
                onToast(settings.t("35mm Proof Sheet Ready to Share!", "35mm 接触印相底片海报已生成！"))
            }
        }
    }
}

// MARK: - Full-Screen Darkroom Loupe Inspection Sheet

private struct FrameLoupeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var rollStore: RollStore

    let item: RollItem
    let onSendToDarkroom: (UIImage) -> Void
    let onTriggerInstantPrint: (UIImage) -> Void
    let onToast: (String) -> Void

    @State private var fullImage: UIImage? = nil
    @State private var sharePayload: IdentifiableShareImage? = nil

    private var liveItem: RollItem {
        rollStore.items.first(where: { $0.id == item.id }) ?? item
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LumiTheme.canvas.ignoresSafeArea()

                VStack(spacing: 14) {
                    if let img = fullImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .shadow(color: .black.opacity(0.65), radius: 16, y: 8)
                            .padding(.horizontal, 16)
                    } else {
                        ProgressView().tint(LumiTheme.amber)
                            .frame(maxHeight: .infinity)
                    }

                    // Frame Metadata Strip
                    HStack {
                        QuartzLEDBadge(text: "\(liveItem.formattedFrameCode) · \(liveItem.stock.code)")
                        Spacer()
                        Text(liveItem.shortDateString)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(LumiTheme.muted)
                    }
                    .padding(.horizontal, 20)

                    if !liveItem.caption.isEmpty {
                        Text(liveItem.caption)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(LumiTheme.ivory)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                    }

                    // Primary Actions Grid
                    HStack(spacing: 10) {
                        actionButton(icon: "wand.and.stars", label: settings.t("Darkroom", "进暗房")) {
                            if let img = fullImage { onSendToDarkroom(img) }
                        }
                        actionButton(icon: "sparkles", label: settings.t("Polaroid", "拍立得")) {
                            if let img = fullImage { onTriggerInstantPrint(img) }
                        }
                        actionButton(icon: "square.and.arrow.down", label: settings.t("Photos", "存相册")) {
                            guard let img = fullImage else { return }
                            Task {
                                let ok = await rollStore.saveToPhotosLibrary(img)
                                await MainActor.run {
                                    onToast(ok
                                        ? settings.t("Saved to Photos!", "已保存到系统相册！")
                                        : settings.t("Photos permission needed", "请在系统设置中允许保存相册"))
                                }
                            }
                        }
                        actionButton(icon: "square.and.arrow.up", label: settings.t("Share", "分享")) {
                            if let img = fullImage {
                                sharePayload = IdentifiableShareImage(image: img)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }
            .navigationTitle(settings.t("Darkroom Loupe", "底片放大镜"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) {
                        rollStore.delete(liveItem)
                        dismiss()
                        onToast(settings.t("Frame deleted", "已删除该底片"))
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(LumiTheme.safelight)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            HapticsSoundEngine.shared.playDialTick(settings: settings)
                            rollStore.toggleFavorite(liveItem)
                        } label: {
                            Image(systemName: liveItem.isFavorite ? "heart.fill" : "heart")
                                .foregroundColor(liveItem.isFavorite ? LumiTheme.safelight : LumiTheme.ivory)
                        }
                        Button(settings.t("Done", "完成")) {
                            dismiss()
                        }
                        .foregroundColor(LumiTheme.amber)
                        .fontWeight(.semibold)
                    }
                }
            }
        }
        .onAppear {
            fullImage = rollStore.fullImage(for: item) ?? rollStore.thumbnail(for: item)
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: [payload.image])
        }
    }

    private func actionButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticsSoundEngine.shared.playTap(settings: settings)
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(LumiTheme.amber)
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(LumiTheme.ivory)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LumiTheme.card))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LumiTheme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
