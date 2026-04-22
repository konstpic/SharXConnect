import Foundation

/// Директивы темы от панели: в **ответе** подписки (HTTP-заголовок или `#key` в начале тела).
/// Значения записываются в `UserDefaults` под теми же ключами, что `@AppStorage` в приложении (`Theme.swift`).
public enum SubscriptionPanelThemeDirectives: Sendable {
    public static let colorSchemeDirectiveKey = "sharx-color-scheme"
    public static let accentPaletteDirectiveKey = "sharx-accent-palette"

    public static let colorSchemeDefaultsKey = "sharxColorSchemePreference"
    public static let accentPaletteDefaultsKey = "sharxAccentPalette"

    private static let colorSchemeValues: Set<String> = ["automatic", "light", "dark"]
    private static let accentPaletteValues: Set<String> = [
        "system", "aurora", "midnight", "sakura", "sunset", "graphite", "matrix", "crimson",
    ]

    /// Применяет тему из merged-директив (тело + заголовки ответа; заголовок побеждает при совпадении ключа).
    /// Невалидные значения игнорируются. Отсутствующий ключ не сбрасывает текущие настройки пользователя.
    public static func applyFromMergedDirectives(_ merged: [String: String], defaults: UserDefaults = .standard) {
        if let raw = merged[colorSchemeDirectiveKey]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let v = raw.lowercased()
            if colorSchemeValues.contains(v) {
                defaults.set(v, forKey: colorSchemeDefaultsKey)
            }
        }
        if let raw = merged[accentPaletteDirectiveKey]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let v = raw.lowercased()
            if accentPaletteValues.contains(v) {
                defaults.set(v, forKey: accentPaletteDefaultsKey)
            }
        }
    }
}
