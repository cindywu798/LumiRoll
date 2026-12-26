import Foundation
import SwiftUI

// MARK: - 8 Iconic Original Analog Film Emulsions

enum FilmStock: String, CaseIterable, Identifiable, Codable {
    case solar400      // Warm Golden Portrait 400
    case kyoto400      // Jade Shadows & Crisp Daylight 400
    case neon800T      // Tungsten Night & Red Halation 800T
    case cyber98       // 1998 Y2K Cool Cyan CCD Digicam
    case chungking2046 // Cinematic Emerald & Amber Mist
    case noir400       // Classic Silver Gelatin B&W 400
    case instant72     // Dreamy Instant Print Cream & Teal
    case sunset27      // Punchy Disposable 35mm Warm Flash

    var id: String { rawValue }

    var code: String {
        switch self {
        case .solar400: return "SLR 400"
        case .kyoto400: return "KYO 400"
        case .neon800T: return "NEO 800T"
        case .cyber98: return "CCD 98"
        case .chungking2046: return "CK 2046"
        case .noir400: return "BW 400"
        case .instant72: return "INS 72"
        case .sunset27: return "SUN 27"
        }
    }

    var isoLabel: String {
        switch self {
        case .solar400: return "ISO 400"
        case .kyoto400: return "ISO 400"
        case .neon800T: return "ISO 800T"
        case .cyber98: return "CCD '98"
        case .chungking2046: return "ISO 500T"
        case .noir400: return "ISO 400"
        case .instant72: return "ISO 640"
        case .sunset27: return "27 EXP"
        }
    }

    var title: BiText {
        switch self {
        case .solar400:
            return BiText(en: "Solar 400", zh: "暖阳 400")
        case .kyoto400:
            return BiText(en: "Kyoto 400", zh: "京都翠 400")
        case .neon800T:
            return BiText(en: "Neon 800T", zh: "霓虹 800T")
        case .cyber98:
            return BiText(en: "Cyber 98 CCD", zh: "复古 CCD 98")
        case .chungking2046:
            return BiText(en: "Emerald 2046", zh: "翡翠 2046")
        case .noir400:
            return BiText(en: "Noir 400 B&W", zh: "银盐黑白 400")
        case .instant72:
            return BiText(en: "Instant 72", zh: "拍立得 72")
        case .sunset27:
            return BiText(en: "Sunset 27", zh: "落日一次性 27")
        }
    }

    var subtitle: BiText {
        switch self {
        case .solar400:
            return BiText(en: "Warm golden skin & pastel highlights", zh: "温暖奶油肤色 · 柔和高光")
        case .kyoto400:
            return BiText(en: "Crisp jade shadows & mint daylight", zh: "日系清透青绿 · 通透胶片感")
        case .neon800T:
            return BiText(en: "Tungsten blues & crimson halation glow", zh: "夜景钨丝蓝调 · 真实红晕光环")
        case .cyber98:
            return BiText(en: "Y2K cool cyan flash & crisp nostalgia", zh: "千禧冷调青蓝 · 复古卡片机")
        case .chungking2046:
            return BiText(en: "Hong Kong emerald shadows & amber mist", zh: "港风翡翠暗部 · 暧昧琥珀光")
        case .noir400:
            return BiText(en: "Rich silver gelatin contrast & fine grain", zh: "高反差银盐黑白 · 经典颗粒")
        case .instant72:
            return BiText(en: "Creamy retro fade & soft teal depth", zh: "奶霜柔雾褪色 · 复古一次成像")
        case .sunset27:
            return BiText(en: "Punchy disposable flash & amber edge", zh: "浓郁落日色偏 · 随手抓拍胶片")
        }
    }

    /// Signature canister body color for the tactile 35mm film cartridge carousel
    var canisterAccent: Color {
        switch self {
        case .solar400: return Color(red: 0.94, green: 0.67, blue: 0.24)
        case .kyoto400: return Color(red: 0.20, green: 0.69, blue: 0.49)
        case .neon800T: return Color(red: 0.90, green: 0.28, blue: 0.24)
        case .cyber98: return Color(red: 0.28, green: 0.66, blue: 0.94)
        case .chungking2046: return Color(red: 0.16, green: 0.62, blue: 0.56)
        case .noir400: return Color(red: 0.78, green: 0.78, blue: 0.75)
        case .instant72: return Color(red: 0.95, green: 0.87, blue: 0.72)
        case .sunset27: return Color(red: 0.95, green: 0.44, blue: 0.22)
        }
    }

    var canisterSecondary: Color {
        switch self {
        case .solar400: return Color(red: 0.22, green: 0.14, blue: 0.08)
        case .kyoto400: return Color(red: 0.08, green: 0.22, blue: 0.17)
        case .neon800T: return Color(red: 0.09, green: 0.14, blue: 0.28)
        case .cyber98: return Color(red: 0.13, green: 0.16, blue: 0.26)
        case .chungking2046: return Color(red: 0.18, green: 0.12, blue: 0.08)
        case .noir400: return Color(red: 0.14, green: 0.14, blue: 0.14)
        case .instant72: return Color(red: 0.22, green: 0.26, blue: 0.28)
        case .sunset27: return Color(red: 0.28, green: 0.11, blue: 0.10)
        }
    }

    /// Default analog recipe parameters for this film stock
    var defaultRecipe: PhotoEditSettings {
        switch self {
        case .solar400:
            return PhotoEditSettings(stock: self, exposure: 0.10, warmth: 0.25, grain: 0.28, halation: 0.18, lightLeak: 0.0, lightLeakStyle: .amberCorner, vignette: 0.22, dateStamp: .quartzClassic)
        case .kyoto400:
            return PhotoEditSettings(stock: self, exposure: 0.08, warmth: -0.10, grain: 0.24, halation: 0.10, lightLeak: 0.0, lightLeakStyle: .prismEdge, vignette: 0.18, dateStamp: .quartzClassic)
        case .neon800T:
            return PhotoEditSettings(stock: self, exposure: 0.02, warmth: -0.22, grain: 0.38, halation: 0.72, lightLeak: 0.12, lightLeakStyle: .rubyFlare, vignette: 0.34, dateStamp: .quartzClassic)
        case .cyber98:
            return PhotoEditSettings(stock: self, exposure: 0.05, warmth: -0.28, grain: 0.16, halation: 0.22, lightLeak: 0.0, lightLeakStyle: .cyanGlow, vignette: 0.14, dateStamp: .digicamY2K)
        case .chungking2046:
            return PhotoEditSettings(stock: self, exposure: -0.04, warmth: 0.12, grain: 0.34, halation: 0.45, lightLeak: 0.18, lightLeakStyle: .amberCorner, vignette: 0.38, dateStamp: .none)
        case .noir400:
            return PhotoEditSettings(stock: self, exposure: 0.04, warmth: 0.0, grain: 0.48, halation: 0.12, lightLeak: 0.0, lightLeakStyle: .vintageBurn, vignette: 0.36, dateStamp: .none)
        case .instant72:
            return PhotoEditSettings(stock: self, exposure: 0.12, warmth: 0.15, grain: 0.26, halation: 0.24, lightLeak: 0.10, lightLeakStyle: .warmRibbon, vignette: 0.28, dateStamp: .none)
        case .sunset27:
            return PhotoEditSettings(stock: self, exposure: 0.08, warmth: 0.35, grain: 0.42, halation: 0.28, lightLeak: 0.35, lightLeakStyle: .amberCorner, vignette: 0.32, dateStamp: .quartzClassic)
        }
    }

    /// Simulated vintage lens EXIF caption for gallery frames
    var simulatedExif: String {
        switch self {
        case .solar400: return "35mm · f/2.0 · 1/250s · ISO 400"
        case .kyoto400: return "40mm · f/2.8 · 1/500s · ISO 400"
        case .neon800T: return "50mm · f/1.4 · 1/60s · ISO 800T"
        case .cyber98: return "28mm · f/2.8 · 1/125s · CCD '98"
        case .chungking2046: return "35mm · f/1.4 · 1/30s · ISO 500T"
        case .noir400: return "50mm · f/2.0 · 1/500s · BW 400"
        case .instant72: return "60mm · f/8.0 · 1/125s · ISO 640"
        case .sunset27: return "32mm · f/10 · 1/100s · 27 EXP"
        }
    }
}

// MARK: - Optical Light Leak Styles

enum LightLeakStyle: String, CaseIterable, Identifiable, Codable {
    case amberCorner
    case rubyFlare
    case warmRibbon
    case prismEdge
    case cyanGlow
    case vintageBurn

    var id: String { rawValue }

    var title: BiText {
        switch self {
        case .amberCorner: return BiText(en: "Amber Sun", zh: "暖琥珀漏光")
        case .rubyFlare: return BiText(en: "Ruby Edge", zh: "绯红胶片边")
        case .warmRibbon: return BiText(en: "Film Burn", zh: "卷首烧灼")
        case .prismEdge: return BiText(en: "Prism Ray", zh: "彩虹折射")
        case .cyanGlow: return BiText(en: "Y2K Halo", zh: "千禧蓝光晕")
        case .vintageBurn: return BiText(en: "Golden Fog", zh: "复古雾斑")
        }
    }
}

// MARK: - Quartz Date Stamp Styles

enum DateStampStyle: String, CaseIterable, Identifiable, Codable {
    case none
    case quartzClassic   // '26 12 26
    case digicamY2K      // 2026/12/26
    case cinemaMonth     // DEC 26 '26

    var id: String { rawValue }

    var title: BiText {
        switch self {
        case .none: return BiText(en: "Off", zh: "关闭")
        case .quartzClassic: return BiText(en: "'26 12 26", zh: "经典石英 '26")
        case .digicamY2K: return BiText(en: "2026/12/26", zh: "CCD 2026/12")
        case .cinemaMonth: return BiText(en: "DEC 26 '26", zh: "英文胶片印")
        }
    }

    func formatted(date: Date = Date()) -> String? {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        switch self {
        case .none:
            return nil
        case .quartzClassic:
            df.dateFormat = "''yy MM dd"
            return df.string(from: date)
        case .digicamY2K:
            df.dateFormat = "yyyy/MM/dd"
            return df.string(from: date)
        case .cinemaMonth:
            df.dateFormat = "MMM dd ''yy"
            return df.string(from: date).uppercased()
        }
    }
}

// MARK: - Camera Aspect Ratios

enum CameraAspectRatio: String, CaseIterable, Identifiable, Codable {
    case threeFour = "3:4"
    case square = "1:1"
    case fourFive = "4:5"
    case cinema = "16:9"

    var id: String { rawValue }

    /// Width / Height ratio
    var numericRatio: CGFloat {
        switch self {
        case .threeFour: return 3.0 / 4.0
        case .square: return 1.0
        case .fourFive: return 4.0 / 5.0
        case .cinema: return 16.0 / 9.0
        }
    }
}

// MARK: - Darkroom Viral Export Frame Templates

enum ExportFrameTemplate: String, CaseIterable, Identifiable, Codable {
    case rawFilm
    case instantCard
    case sprocket35mm
    case cinemaLetterbox
    case museumExif
    case y2kDigicam

    var id: String { rawValue }

    var title: BiText {
        switch self {
        case .rawFilm: return BiText(en: "Full Bleed", zh: "原片无边")
        case .instantCard: return BiText(en: "Instant Card", zh: "拍立得相纸")
        case .sprocket35mm: return BiText(en: "35mm Film", zh: "35mm 齿孔")
        case .cinemaLetterbox: return BiText(en: "Cinema 2.39", zh: "电影字幕框")
        case .museumExif: return BiText(en: "Gallery EXIF", zh: "画廊参数框")
        case .y2kDigicam: return BiText(en: "CCD Frame", zh: "复古取景框")
        }
    }

    var iconName: String {
        switch self {
        case .rawFilm: return "photo"
        case .instantCard: return "rectangle.portrait.bottomthird.inset.filled"
        case .sprocket35mm: return "film"
        case .cinemaLetterbox: return "film.stack"
        case .museumExif: return "photo.artframe"
        case .y2kDigicam: return "viewfinder"
        }
    }
}

// MARK: - Instant Print Paper Themes (6 Collectible Papers)

enum InstantPaperTheme: String, CaseIterable, Identifiable, Codable {
    case classicCream
    case matteObsidian
    case pastelPeach
    case matchaMist
    case cafeStripe
    case starlightGold

    var id: String { rawValue }

    var title: BiText {
        switch self {
        case .classicCream: return BiText(en: "Classic Cream", zh: "经典奶油白")
        case .matteObsidian: return BiText(en: "Obsidian Matte", zh: "哑光黑金")
        case .pastelPeach: return BiText(en: "Blush Peach", zh: "蜜桃粉雾")
        case .matchaMist: return BiText(en: "Kyoto Matcha", zh: "京都抹茶")
        case .cafeStripe: return BiText(en: "Café Check", zh: "复古格纹")
        case .starlightGold: return BiText(en: "2027 Gold", zh: "2027 星光金")
        }
    }

    var paperColor: UIColor {
        switch self {
        case .classicCream: return UIColor(red: 0.968, green: 0.956, blue: 0.928, alpha: 1.0)
        case .matteObsidian: return UIColor(red: 0.110, green: 0.106, blue: 0.114, alpha: 1.0)
        case .pastelPeach: return UIColor(red: 0.976, green: 0.896, blue: 0.872, alpha: 1.0)
        case .matchaMist: return UIColor(red: 0.882, green: 0.918, blue: 0.858, alpha: 1.0)
        case .cafeStripe: return UIColor(red: 0.956, green: 0.942, blue: 0.902, alpha: 1.0)
        case .starlightGold: return UIColor(red: 0.145, green: 0.125, blue: 0.105, alpha: 1.0)
        }
    }

    var inkColor: UIColor {
        switch self {
        case .classicCream, .pastelPeach, .matchaMist, .cafeStripe:
            return UIColor(red: 0.17, green: 0.15, blue: 0.14, alpha: 1.0)
        case .matteObsidian:
            return UIColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 1.0)
        case .starlightGold:
            return UIColor(red: 0.96, green: 0.82, blue: 0.52, alpha: 1.0)
        }
    }

    var accentColor: UIColor {
        switch self {
        case .classicCream: return UIColor(red: 0.78, green: 0.42, blue: 0.22, alpha: 1.0)
        case .matteObsidian: return UIColor(red: 0.95, green: 0.52, blue: 0.22, alpha: 1.0)
        case .pastelPeach: return UIColor(red: 0.78, green: 0.36, blue: 0.42, alpha: 1.0)
        case .matchaMist: return UIColor(red: 0.26, green: 0.45, blue: 0.32, alpha: 1.0)
        case .cafeStripe: return UIColor(red: 0.62, green: 0.34, blue: 0.22, alpha: 1.0)
        case .starlightGold: return UIColor(red: 0.95, green: 0.74, blue: 0.34, alpha: 1.0)
        }
    }

    var swiftUIPaper: Color { Color(paperColor) }
    var swiftUIInk: Color { Color(inkColor) }
    var swiftUIAccent: Color { Color(accentColor) }
}

// MARK: - 4-Cut Photo Booth Themes & Layouts

enum BoothStripTheme: String, CaseIterable, Identifiable, Codable {
    case seoulCream
    case midnightFilm
    case matchaKyoto
    case roseY2K
    case skyChecker
    case gold2027

    var id: String { rawValue }

    var title: BiText {
        switch self {
        case .seoulCream: return BiText(en: "Seoul Cream", zh: "首尔奶油白")
        case .midnightFilm: return BiText(en: "Midnight Noir", zh: "午夜黑胶片")
        case .matchaKyoto: return BiText(en: "Kyoto Matcha", zh: "抹茶京都")
        case .roseY2K: return BiText(en: "Blush Y2K", zh: "甜酷千禧粉")
        case .skyChecker: return BiText(en: "Retro Check", zh: "复古蓝格纹")
        case .gold2027: return BiText(en: "2027 Gold", zh: "2027 鎏金限定")
        }
    }

    var backgroundColor: UIColor {
        switch self {
        case .seoulCream: return UIColor(red: 0.972, green: 0.960, blue: 0.935, alpha: 1.0)
        case .midnightFilm: return UIColor(red: 0.085, green: 0.085, blue: 0.095, alpha: 1.0)
        case .matchaKyoto: return UIColor(red: 0.875, green: 0.922, blue: 0.855, alpha: 1.0)
        case .roseY2K: return UIColor(red: 0.985, green: 0.875, blue: 0.905, alpha: 1.0)
        case .skyChecker: return UIColor(red: 0.880, green: 0.930, blue: 0.980, alpha: 1.0)
        case .gold2027: return UIColor(red: 0.120, green: 0.095, blue: 0.085, alpha: 1.0)
        }
    }

    var textColor: UIColor {
        switch self {
        case .seoulCream, .matchaKyoto, .roseY2K, .skyChecker:
            return UIColor(red: 0.16, green: 0.15, blue: 0.16, alpha: 1.0)
        case .midnightFilm:
            return UIColor(red: 0.94, green: 0.92, blue: 0.88, alpha: 1.0)
        case .gold2027:
            return UIColor(red: 0.96, green: 0.81, blue: 0.48, alpha: 1.0)
        }
    }

    var accentColor: UIColor {
        switch self {
        case .seoulCream: return UIColor(red: 0.86, green: 0.42, blue: 0.24, alpha: 1.0)
        case .midnightFilm: return UIColor(red: 0.95, green: 0.50, blue: 0.22, alpha: 1.0)
        case .matchaKyoto: return UIColor(red: 0.24, green: 0.48, blue: 0.34, alpha: 1.0)
        case .roseY2K: return UIColor(red: 0.88, green: 0.28, blue: 0.48, alpha: 1.0)
        case .skyChecker: return UIColor(red: 0.22, green: 0.46, blue: 0.78, alpha: 1.0)
        case .gold2027: return UIColor(red: 0.95, green: 0.72, blue: 0.30, alpha: 1.0)
        }
    }

    var swiftUIBackground: Color { Color(backgroundColor) }
    var swiftUIText: Color { Color(textColor) }
    var swiftUIAccent: Color { Color(accentColor) }
}

enum BoothLayout: String, CaseIterable, Identifiable, Codable {
    case strip1x4
    case grid2x2
    case cinema1x3

    var id: String { rawValue }

    var frameCount: Int {
        switch self {
        case .strip1x4, .grid2x2: return 4
        case .cinema1x3: return 3
        }
    }

    var title: BiText {
        switch self {
        case .strip1x4: return BiText(en: "1×4 Strip", zh: "经典竖四格")
        case .grid2x2: return BiText(en: "2×2 Grid", zh: "2×2 方格")
        case .cinema1x3: return BiText(en: "3-Cut Film", zh: "三格电影条")
        }
    }
}

// MARK: - Studio Procedural Demo Scenes (For Simulator / Indoor Instant Testing)

enum StudioDemoScene: String, CaseIterable, Identifiable {
    case tokyoNeonRain
    case goldenCafe
    case cherryDusk
    case vinylLounge

    var id: String { rawValue }

    var title: BiText {
        switch self {
        case .tokyoNeonRain: return BiText(en: "Tokyo Neon Rain", zh: "东京霓虹雨夜")
        case .goldenCafe: return BiText(en: "Golden Hour Café", zh: "落日海边咖啡")
        case .cherryDusk: return BiText(en: "Kyoto Sakura Dusk", zh: "京都樱花暮色")
        case .vinylLounge: return BiText(en: "Midnight Vinyl Bar", zh: "午夜黑胶唱片店")
        }
    }
}
