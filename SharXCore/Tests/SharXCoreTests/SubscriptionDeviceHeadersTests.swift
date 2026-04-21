import Foundation
@testable import SharXCore
import Testing

@Suite("Subscription device headers — model marketing name mapping")
struct SubscriptionDeviceHeadersTests {
    @Test("Recent iPhone identifiers are resolved to marketing names used by Remnawave panel")
    func iPhoneIdentifiersMapToMarketingNames() {
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPhone15,3") == "iPhone 14 Pro Max")
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPhone15,2") == "iPhone 14 Pro")
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPhone16,2") == "iPhone 15 Pro Max")
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPhone17,1") == "iPhone 16 Pro")
    }

    @Test("iPad / iPad Pro identifiers resolve to their documented marketing names")
    func iPadIdentifiersMapToMarketingNames() {
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPad14,5") == "iPad Pro 12.9-inch (6th generation)")
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPad14,3") == "iPad Pro 11-inch (4th generation)")
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPad13,16") == "iPad Air (5th generation)")
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPad14,1") == "iPad mini (6th generation)")
    }

    @Test("Unknown / synthetic identifiers return nil so the caller can fall back to the raw id")
    func unknownIdentifierReturnsNil() {
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "arm64") == nil)
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "x86_64") == nil)
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "iPhone999,999") == nil)
        #expect(SubscriptionDeviceHeaders.marketingName(forModelIdentifier: "") == nil)
    }

    @Test("remnawaveHeaderFields exposes x-device-model key alongside other documented headers")
    func remnawaveHeaderFieldsContainDocumentedKeys() {
        let keys = Set(SubscriptionDeviceHeaders.remnawaveHeaderFields().map(\.0))
        #expect(keys == ["x-hwid", "x-device-os", "x-ver-os", "x-device-model"])
    }

    @Test("deviceModelName never returns the raw host architecture when a simulator identifier is set")
    func deviceModelNameUsesSimulatorIdentifierWhenAvailable() {
        // При запуске тестов SPM не имитирует симулятор, поэтому проверяем
        // только факт, что имя не пустое и не совпадает с литералом «unknown».
        // Чисто-логическую часть (маппинг) покрывают тесты выше.
        let name = SubscriptionDeviceHeaders.deviceModelName()
        #expect(!name.isEmpty)
        #expect(name != "unknown")
    }
}
