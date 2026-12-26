import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case en
    case zh

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .zh: return "简体中文"
        }
    }

    var shortBadge: String {
        switch self {
        case .en: return "EN"
        case .zh: return "中文"
        }
    }

    static var systemDefault: AppLanguage {
        let code = Locale.preferredLanguages.first?.lowercased() ?? "en"
        return code.hasPrefix("zh") ? .zh : .en
    }
}

struct BiText: Hashable {
    let en: String
    let zh: String

    func resolved(_ lang: AppLanguage) -> String {
        lang == .zh ? zh : en
    }
}

@MainActor
final class AppSettings: ObservableObject {
    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Keys.language) }
    }
    @Published var soundEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: Keys.soundEnabled) }
    }
    @Published var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }
    @Published var autoSaveToPhotos: Bool {
        didSet { UserDefaults.standard.set(autoSaveToPhotos, forKey: Keys.autoSaveToPhotos) }
    }
    @Published var defaultDateStamp: DateStampStyle {
        didSet { UserDefaults.standard.set(defaultDateStamp.rawValue, forKey: Keys.dateStamp) }
    }
    @Published var instantPrintOnCapture: Bool {
        didSet { UserDefaults.standard.set(instantPrintOnCapture, forKey: Keys.instantPrint) }
    }

    private enum Keys {
        static let language = "lumiroll.language"
        static let soundEnabled = "lumiroll.soundEnabled"
        static let hapticsEnabled = "lumiroll.hapticsEnabled"
        static let autoSaveToPhotos = "lumiroll.autoSaveToPhotos"
        static let dateStamp = "lumiroll.dateStamp"
        static let instantPrint = "lumiroll.instantPrint"
    }

    init() {
        let ud = UserDefaults.standard
        if let raw = ud.string(forKey: Keys.language), let saved = AppLanguage(rawValue: raw) {
            self.language = saved
        } else {
            self.language = AppLanguage.systemDefault
        }
        self.soundEnabled = ud.object(forKey: Keys.soundEnabled) as? Bool ?? true
        self.hapticsEnabled = ud.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        self.autoSaveToPhotos = ud.object(forKey: Keys.autoSaveToPhotos) as? Bool ?? false
        if let rawDate = ud.string(forKey: Keys.dateStamp), let style = DateStampStyle(rawValue: rawDate) {
            self.defaultDateStamp = style
        } else {
            self.defaultDateStamp = .quartzClassic
        }
        self.instantPrintOnCapture = ud.object(forKey: Keys.instantPrint) as? Bool ?? true
    }

    func t(_ en: String, _ zh: String) -> String {
        language == .zh ? zh : en
    }

    func t(_ text: BiText) -> String {
        text.resolved(language)
    }

    func toggleLanguage() {
        language = (language == .en) ? .zh : .en
    }
}
