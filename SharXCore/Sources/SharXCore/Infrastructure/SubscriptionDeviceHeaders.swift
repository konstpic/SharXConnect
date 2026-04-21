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

    /// Идентификатор модели (`hw.machine`), напр. `iPhone15,2`.
    /// В симуляторе возвращает архитектуру хоста (`arm64`/`x86_64`),
    /// поэтому для заголовка `x-device-model` стоит использовать
    /// `deviceModelName()`, которая корректно разрешает идентификатор
    /// симулируемого устройства через `SIMULATOR_MODEL_IDENTIFIER`.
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

    /// Маркетинговое имя устройства (`iPhone 14 Pro Max`, `iPad Pro 12.9-inch (6th generation)`, …).
    ///
    /// - На физическом устройстве читает `hw.machine` и переводит идентификатор в
    ///   человекочитаемое имя через таблицу соответствий. Если модель не опознана —
    ///   возвращает сам идентификатор (чтобы будущее железо не отдавалось как «unknown»).
    /// - На симуляторе `hw.machine` отдаёт архитектуру хоста (`arm64` / `x86_64`).
    ///   Чтобы в заголовке отображалась именно симулируемая модель, здесь читается
    ///   `SIMULATOR_MODEL_IDENTIFIER` и мапится в маркетинговое имя.
    public static func deviceModelName() -> String {
        #if targetEnvironment(simulator)
        let env = ProcessInfo.processInfo.environment
        if let simID = env["SIMULATOR_MODEL_IDENTIFIER"], !simID.isEmpty {
            return marketingName(forModelIdentifier: simID) ?? simID
        }
        if let simName = env["SIMULATOR_DEVICE_NAME"], !simName.isEmpty {
            return simName
        }
        #endif
        let id = deviceModelIdentifier()
        return marketingName(forModelIdentifier: id) ?? id
    }

    /// Пары заголовок → значение для запроса подписки.
    public static func remnawaveHeaderFields() -> [(String, String)] {
        [
            ("x-hwid", hardwareID()),
            ("x-device-os", deviceOSName()),
            ("x-ver-os", osVersionString()),
            ("x-device-model", deviceModelName()),
        ]
    }

    // MARK: - Marketing name mapping

    /// Переводит сырой `hw.machine`-идентификатор (`iPhone15,2`, `iPad14,3`, …) в
    /// маркетинговое имя. Возвращает `nil`, если модель не опознана — вызывающий код
    /// сам решает, какой fallback использовать (обычно сам идентификатор).
    ///
    /// Список сознательно ограничен актуальным для приложения парком: iPhone с iPhone 8
    /// и новее (минимальная поддержка iOS 15) + современные iPad'ы / iPad mini / iPad Pro.
    /// При добавлении нового поколения достаточно вписать 1–2 строки.
    public static func marketingName(forModelIdentifier identifier: String) -> String? {
        switch identifier {
        // MARK: iPhone
        case "iPhone10,1", "iPhone10,4": return "iPhone 8"
        case "iPhone10,2", "iPhone10,5": return "iPhone 8 Plus"
        case "iPhone10,3", "iPhone10,6": return "iPhone X"
        case "iPhone11,2": return "iPhone XS"
        case "iPhone11,4", "iPhone11,6": return "iPhone XS Max"
        case "iPhone11,8": return "iPhone XR"
        case "iPhone12,1": return "iPhone 11"
        case "iPhone12,3": return "iPhone 11 Pro"
        case "iPhone12,5": return "iPhone 11 Pro Max"
        case "iPhone12,8": return "iPhone SE (2nd generation)"
        case "iPhone13,1": return "iPhone 12 mini"
        case "iPhone13,2": return "iPhone 12"
        case "iPhone13,3": return "iPhone 12 Pro"
        case "iPhone13,4": return "iPhone 12 Pro Max"
        case "iPhone14,4": return "iPhone 13 mini"
        case "iPhone14,5": return "iPhone 13"
        case "iPhone14,2": return "iPhone 13 Pro"
        case "iPhone14,3": return "iPhone 13 Pro Max"
        case "iPhone14,6": return "iPhone SE (3rd generation)"
        case "iPhone14,7": return "iPhone 14"
        case "iPhone14,8": return "iPhone 14 Plus"
        case "iPhone15,2": return "iPhone 14 Pro"
        case "iPhone15,3": return "iPhone 14 Pro Max"
        case "iPhone15,4": return "iPhone 15"
        case "iPhone15,5": return "iPhone 15 Plus"
        case "iPhone16,1": return "iPhone 15 Pro"
        case "iPhone16,2": return "iPhone 15 Pro Max"
        case "iPhone17,3": return "iPhone 16"
        case "iPhone17,4": return "iPhone 16 Plus"
        case "iPhone17,1": return "iPhone 16 Pro"
        case "iPhone17,2": return "iPhone 16 Pro Max"
        case "iPhone17,5": return "iPhone 16e"

        // MARK: iPod touch
        case "iPod9,1": return "iPod touch (7th generation)"

        // MARK: iPad
        case "iPad7,5", "iPad7,6": return "iPad (6th generation)"
        case "iPad7,11", "iPad7,12": return "iPad (7th generation)"
        case "iPad11,6", "iPad11,7": return "iPad (8th generation)"
        case "iPad12,1", "iPad12,2": return "iPad (9th generation)"
        case "iPad13,18", "iPad13,19": return "iPad (10th generation)"

        case "iPad11,3", "iPad11,4": return "iPad Air (3rd generation)"
        case "iPad13,1", "iPad13,2": return "iPad Air (4th generation)"
        case "iPad13,16", "iPad13,17": return "iPad Air (5th generation)"
        case "iPad14,8", "iPad14,9": return "iPad Air 11-inch (M2)"
        case "iPad14,10", "iPad14,11": return "iPad Air 13-inch (M2)"

        case "iPad11,1", "iPad11,2": return "iPad mini (5th generation)"
        case "iPad14,1", "iPad14,2": return "iPad mini (6th generation)"
        case "iPad16,1", "iPad16,2": return "iPad mini (A17 Pro)"

        case "iPad7,1", "iPad7,2": return "iPad Pro 12.9-inch (2nd generation)"
        case "iPad7,3", "iPad7,4": return "iPad Pro 10.5-inch"
        case "iPad8,1", "iPad8,2", "iPad8,3", "iPad8,4": return "iPad Pro 11-inch (1st generation)"
        case "iPad8,5", "iPad8,6", "iPad8,7", "iPad8,8": return "iPad Pro 12.9-inch (3rd generation)"
        case "iPad8,9", "iPad8,10": return "iPad Pro 11-inch (2nd generation)"
        case "iPad8,11", "iPad8,12": return "iPad Pro 12.9-inch (4th generation)"
        case "iPad13,4", "iPad13,5", "iPad13,6", "iPad13,7": return "iPad Pro 11-inch (3rd generation)"
        case "iPad13,8", "iPad13,9", "iPad13,10", "iPad13,11": return "iPad Pro 12.9-inch (5th generation)"
        case "iPad14,3", "iPad14,4": return "iPad Pro 11-inch (4th generation)"
        case "iPad14,5", "iPad14,6": return "iPad Pro 12.9-inch (6th generation)"
        case "iPad16,3", "iPad16,4": return "iPad Pro 11-inch (M4)"
        case "iPad16,5", "iPad16,6": return "iPad Pro 13-inch (M4)"

        default:
            return nil
        }
    }
}
