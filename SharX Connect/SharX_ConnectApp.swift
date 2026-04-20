//
//  SharX_ConnectApp.swift
//  SharX Connect
//

import SharXCore
import SwiftData
import SwiftUI

@main
struct SharX_ConnectApp: App {
    /// На уровне окна, чтобы `.sheet` и прочие презентации тоже сразу подхватывали светлую/тёмную тему.
    @AppStorage("sharxColorSchemePreference") private var colorSchemePreferenceRaw: String = SharXColorSchemePreference.automatic.rawValue
    @AppStorage(SharXAppLocalePreference.appStorageKey) private var appLocaleRaw: String = SharXAppLocalePreference.system.rawValue
    /// Выбранная цветовая палитра. Применяется через `.tint` на корне окна,
    /// поэтому любые `Color.accentColor`, `.tint()` по умолчанию и ambient-
    /// градиенты фона получают цвет выбранной палитры (кроме `.system`,
    /// которая оставляет дефолт из `Assets.xcassets`).
    @AppStorage(SharXAccentPalette.storageKey) private var accentPaletteRaw: String = SharXAccentPalette.system.rawValue

    init() {
        // Переносим `liveActivityEnabled` / `dynamicIslandEnabled` из
        // `UserDefaults.standard` (1.0) в App Group suite (1.1+), чтобы их
        // видел виджет-extension с `ToggleVPNIntent`. Миграция одноразовая
        // и идемпотентная — безопасно вызывать при каждом старте.
        SharXLiveActivityPreferences.migrateFromStandardIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            let preferredScheme = SharXColorSchemePreference.resolved(colorSchemePreferenceRaw).preferredColorScheme
            SharXPaletteHost {
                RootTabView()
            }
            .environment(\.sharxPalette, SharXAccentPalette.resolved(accentPaletteRaw))
            .preferredColorScheme(preferredScheme)
            .environment(\.locale, SharXAppLocalePreference.resolvedLocale(raw: appLocaleRaw))
        }
        .modelContainer(for: SubscriptionEntity.self)
    }
}

/// Хост читает актуальный `colorScheme` на уровне `View` (где `@Environment`
/// реактивно обновляется при смене темы), и применяет `.tint(...)` с цветом
/// выбранной палитры. Вынесено из `App.body`, потому что `@Environment(\.colorScheme)`
/// на уровне `App` struct не гарантированно реактивен.
private struct SharXPaletteHost<Content: View>: View {
    @AppStorage(SharXAccentPalette.storageKey) private var accentPaletteRaw: String = SharXAccentPalette.system.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        let palette = SharXAccentPalette.resolved(accentPaletteRaw)
        content()
            .tint(palette == .system ? Color.accentColor : palette.accentColor(colorScheme: colorScheme))
    }
}
