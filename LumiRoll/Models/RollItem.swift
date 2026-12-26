import Foundation

struct PhotoEditSettings: Equatable, Codable {
    var stock: FilmStock
    var exposure: Double         // -1.0 ... +1.0 EV
    var warmth: Double           // -1.0 ... +1.0
    var grain: Double            // 0.0 ... 1.0
    var halation: Double         // 0.0 ... 1.0 (Red highlight bloom / black-mist glow)
    var lightLeak: Double        // 0.0 ... 1.0
    var lightLeakStyle: LightLeakStyle
    var vignette: Double         // 0.0 ... 1.0
    var dateStamp: DateStampStyle

    static var `default`: PhotoEditSettings {
        FilmStock.solar400.defaultRecipe
    }
}

enum RollItemKind: String, Codable {
    case filmShot
    case instantPrint
    case photoBoothStrip
    case darkroomPrint
}

struct RollItem: Identifiable, Codable, Equatable {
    let id: UUID
    let createdAt: Date
    let filename: String
    let thumbnailFilename: String
    let stock: FilmStock
    let kind: RollItemKind
    var caption: String
    var frameNumber: Int
    var isFavorite: Bool
    var isSample: Bool

    var formattedFrameCode: String {
        String(format: "%02dA", max(1, frameNumber % 37))
    }

    var shortDateString: String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy.MM.dd"
        return df.string(from: createdAt)
    }
}
