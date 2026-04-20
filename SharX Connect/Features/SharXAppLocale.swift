import Foundation
import SwiftUI

/// Язык интерфейса: `Locale` для `environment` и ключи String Catalog для подписей.
enum SharXAppLocalePreference: String, CaseIterable, Identifiable {
    case system
    case ru
    case en

    var id: String { rawValue }

    static let appStorageKey = "sharxAppLocale"

    static func resolved(raw: String) -> SharXAppLocalePreference {
        Self(rawValue: raw) ?? .system
    }

    var localizedName: LocalizedStringResource {
        switch self {
        case .system: "locale.system"
        case .ru: "locale.ru"
        case .en: "locale.en"
        }
    }

    static func resolvedLocale(raw: String) -> Locale {
        let pref = Self.resolved(raw: raw)
        switch pref {
        case .system:
            return Locale.autoupdatingCurrent
        case .ru:
            return Locale(identifier: "ru_RU")
        case .en:
            return Locale(identifier: "en_US")
        }
    }
}
