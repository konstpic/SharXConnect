import Foundation
@testable import SharXCore
import Testing

@Suite("Panel theme directives → UserDefaults")
struct SubscriptionPanelThemeDirectivesTests {
    private func isolatedDefaults() -> (UserDefaults, String) {
        let name = "net.sharx.tests.paneltheme.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        return (d, name)
    }

    @Test("apply writes valid color scheme and accent palette")
    func appliesValidValues() {
        let (defaults, suite) = isolatedDefaults()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let merged: [String: String] = [
            SubscriptionPanelThemeDirectives.colorSchemeDirectiveKey: "dark",
            SubscriptionPanelThemeDirectives.accentPaletteDirectiveKey: "aurora",
        ]
        SubscriptionPanelThemeDirectives.applyFromMergedDirectives(merged, defaults: defaults)

        #expect(defaults.string(forKey: SubscriptionPanelThemeDirectives.colorSchemeDefaultsKey) == "dark")
        #expect(defaults.string(forKey: SubscriptionPanelThemeDirectives.accentPaletteDefaultsKey) == "aurora")
    }

    @Test("values are accepted case-insensitively")
    func lowercasesBeforeValidate() {
        let (defaults, suite) = isolatedDefaults()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        SubscriptionPanelThemeDirectives.applyFromMergedDirectives(
            [SubscriptionPanelThemeDirectives.colorSchemeDirectiveKey: "LIGHT"],
            defaults: defaults
        )
        #expect(defaults.string(forKey: SubscriptionPanelThemeDirectives.colorSchemeDefaultsKey) == "light")
    }

    @Test("invalid tokens do not write")
    func skipsInvalid() {
        let (defaults, suite) = isolatedDefaults()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        defaults.set("dark", forKey: SubscriptionPanelThemeDirectives.colorSchemeDefaultsKey)
        SubscriptionPanelThemeDirectives.applyFromMergedDirectives(
            [SubscriptionPanelThemeDirectives.colorSchemeDirectiveKey: "not-a-theme"],
            defaults: defaults
        )
        #expect(defaults.string(forKey: SubscriptionPanelThemeDirectives.colorSchemeDefaultsKey) == "dark")
    }

    @Test("missing keys do not clear existing defaults")
    func absentKeysNoOp() {
        let (defaults, suite) = isolatedDefaults()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        defaults.set("matrix", forKey: SubscriptionPanelThemeDirectives.accentPaletteDefaultsKey)
        SubscriptionPanelThemeDirectives.applyFromMergedDirectives([:], defaults: defaults)
        #expect(defaults.string(forKey: SubscriptionPanelThemeDirectives.accentPaletteDefaultsKey) == "matrix")
    }
}
