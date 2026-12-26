import Foundation
import Photos
import SwiftUI
import UIKit

/// 100% On-Device Private Film Roll Archive (Documents/LumiRollArchive) + Photos Library Saver.
@MainActor
final class RollStore: ObservableObject {
    @Published var items: [RollItem] = []
    @Published var nextFrameNumber: Int = 1

    private let fileManager = FileManager.default
    private let archiveDir: URL
    private let indexURL: URL
    private var thumbnailCache: [UUID: UIImage] = [:]

    init() {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.archiveDir = docs.appendingPathComponent("LumiRollArchive", isDirectory: true)
        self.indexURL = archiveDir.appendingPathComponent("rolls.json")

        try? fileManager.createDirectory(at: archiveDir, withIntermediateDirectories: true)
        loadArchive()
        if items.isEmpty && !UserDefaults.standard.bool(forKey: "lumiroll.didSeedSamples") {
            seedStarterContactRoll()
            UserDefaults.standard.set(true, forKey: "lumiroll.didSeedSamples")
        }
    }

    // MARK: - Persistence

    private func loadArchive() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([RollItem].self, from: data) else {
            items = []
            nextFrameNumber = 1
            return
        }
        items = decoded.sorted(by: { $0.createdAt > $1.createdAt })
        nextFrameNumber = (items.map(\.frameNumber).max() ?? 0) + 1
    }

    private func saveIndex() {
        if let encoded = try? JSONEncoder().encode(items) {
            try? encoded.write(to: indexURL, options: [.atomic])
        }
    }

    @discardableResult
    func saveItem(
        image: UIImage,
        stock: FilmStock,
        kind: RollItemKind,
        caption: String = "",
        isSample: Bool = false
    ) -> RollItem {
        let id = UUID()
        let filename = "\(id.uuidString).jpg"
        let thumbName = "\(id.uuidString)_thumb.jpg"

        let normalized = FilmEngine.shared.normalizedUIImage(image, maxDimension: 2200)
        if let jpegData = normalized.jpegData(compressionQuality: 0.90) {
            try? jpegData.write(to: archiveDir.appendingPathComponent(filename), options: [.atomic])
        }

        let thumb = FilmEngine.shared.normalizedUIImage(normalized, maxDimension: 460)
        if let thumbData = thumb.jpegData(compressionQuality: 0.80) {
            try? thumbData.write(to: archiveDir.appendingPathComponent(thumbName), options: [.atomic])
        }
        thumbnailCache[id] = thumb

        let item = RollItem(
            id: id,
            createdAt: Date(),
            filename: filename,
            thumbnailFilename: thumbName,
            stock: stock,
            kind: kind,
            caption: caption,
            frameNumber: nextFrameNumber,
            isFavorite: false,
            isSample: isSample
        )
        nextFrameNumber += 1
        items.insert(item, at: 0)
        saveIndex()
        return item
    }

    func thumbnail(for item: RollItem) -> UIImage? {
        if let cached = thumbnailCache[item.id] {
            return cached
        }
        let url = archiveDir.appendingPathComponent(item.thumbnailFilename)
        if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
            thumbnailCache[item.id] = img
            return img
        }
        return fullImage(for: item)
    }

    func fullImage(for item: RollItem) -> UIImage? {
        let url = archiveDir.appendingPathComponent(item.filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    func toggleFavorite(_ item: RollItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].isFavorite.toggle()
        saveIndex()
    }

    func updateCaption(for item: RollItem, caption: String) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].caption = caption
        saveIndex()
    }

    func delete(_ item: RollItem) {
        items.removeAll { $0.id == item.id }
        thumbnailCache.removeValue(forKey: item.id)
        try? fileManager.removeItem(at: archiveDir.appendingPathComponent(item.filename))
        try? fileManager.removeItem(at: archiveDir.appendingPathComponent(item.thumbnailFilename))
        saveIndex()
    }

    func clearAllSamples() {
        let samples = items.filter(\.isSample)
        for s in samples {
            delete(s)
        }
    }

    /// Seeds 4 rich sample frames on first launch so the Contact Sheet & Darkroom shine right away.
    private func seedStarterContactRoll() {
        let starters: [(StudioDemoScene, FilmStock, String)] = [
            (.tokyoNeonRain, .neon800T, "Shibuya Rain · 800T"),
            (.goldenCafe, .solar400, "Golden Hour Latte"),
            (.cherryDusk, .kyoto400, "Kamogawa Sakura"),
            (.vinylLounge, .chungking2046, "Midnight Jazz Bar")
        ]
        for (scene, stock, note) in starters {
            let raw = FilmEngine.shared.generateStudioScene(scene, size: CGSize(width: 960, height: 1280))
            let developed = FilmEngine.shared.developUIImage(raw, settings: stock.defaultRecipe, maxDimension: 1200, includeDateStamp: true)
            saveItem(image: developed, stock: stock, kind: .filmShot, caption: note, isSample: true)
        }
    }

    // MARK: - Save to iOS Photos Library

    func saveToPhotosLibrary(_ image: UIImage) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return false
        }
        return await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
