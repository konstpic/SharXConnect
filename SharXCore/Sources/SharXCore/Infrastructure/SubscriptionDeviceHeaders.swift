import Darwin
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Заголовки устройства для панелей Remnawave / стандарта Happ (`x-hwid`, `x-device-os`, …).
/// См. [HWID device limit](https://docs.rw/docs/features/hwid-device-limit/).
public enum SubscriptionDeviceHeaders: Sendable {
    private static let keychainAccount = "subscription.x-hwid"
    private static let lock = NSLock()

    /// Стабильный идентификатор для `x-hwid` (хранится в Keychain).
    public static func hardwareID() -> String {
        lock.lock()
        defer { lock.unlock() }
        if let existing = KeychainStore.string(account: keychainAccount), !existing.isEmpty {
            return existing
        }
        let newId = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        do {
            try KeychainStore.set(newId, account: keychainAccount)
        } catch {
            // Если Keychain недоступен, всё равно отдаём id в рамках процесса.
        }
        return KeychainStore.string(account: keychainAccount) ?? newId
    }

    public static func deviceOSName() -> String {
        #if os(iOS)
        return "iOS"
        #elseif os(macOS)
        return "macOS"
        #else
        return "Unknown"
        #endif
    }

    public static func osVersionString() -> String {
        #if os(iOS)
        return UIDevice.current.systemVersion
        #elseif os(macOS)
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if v.patchVersion > 0 {
            return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        }
        return "\(v.majorVersion).\(v.minorVersion)"
        #else
        return "0"
        #endif
    }

    /// Идентификатор модели (`hw.machine`), напр. `iPhone15,2` или `arm64` в симуляторе.
    public static func deviceModelIdentifier() -> String {
        var size: size_t = 0
        guard sysctlbyname("hw.machine", nil, &size, nil, 0) == 0, size > 0 else {
            return "unknown"
        }
        var buf = [CChar](repeating: 0, count: Int(size))
        guard sysctlbyname("hw.machine", &buf, &size, nil, 0) == 0 else {
            return "unknown"
        }
        return String(cString: buf)
    }

    /// Пары заголовок → значение для запроса подписки.
    public static func remnawaveHeaderFields() -> [(String, String)] {
        [
            ("x-hwid", hardwareID()),
            ("x-device-os", deviceOSName()),
            ("x-ver-os", osVersionString()),
            ("x-device-model", deviceModelIdentifier()),
        ]
    }
}
