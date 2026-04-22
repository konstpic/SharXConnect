import Foundation

/// Уровень журналирования Xray-ядра (`log.loglevel`): применяется при сборке
/// туннельного конфига через ``XrayConfigBuilder/buildJSON(nodes:selectedIndex:routingProfile:tlsFragment:logLevel:)``.
///
/// `rawValue` совпадает с форматом xray-core (см. `infra/conf/log.go`), так
/// что значение пишется в JSON как есть. Default — `.warning`: то же, что
/// было жёстко зашито до появления настройки, чтобы старые установки не
/// меняли поведение после обновления.
public enum XrayLogLevelPreference: String, CaseIterable, Sendable, Codable {
    case debug
    case info
    case warning
    case error
    case none

    /// Ключ в App Group `UserDefaults`, общий между главным приложением и
    /// packet tunnel extension — уровень читается в `TunnelConfigWriter`
    /// прямо перед записью конфига, без IPC.
    public static let appStorageKey = "sharxXrayLogLevel"

    public static let `default`: XrayLogLevelPreference = .warning

    /// Ключ `Localizable.xcstrings` для короткого названия уровня.
    public var titleKey: String {
        switch self {
        case .debug: "logs.level.debug"
        case .info: "logs.level.info"
        case .warning: "logs.level.warning"
        case .error: "logs.level.error"
        case .none: "logs.level.none"
        }
    }

    /// Применяется ли файл `xray_error.log` при этом уровне: при `.none`
    /// ядру передаётся только `loglevel: none`, файл не создаётся — чтобы
    /// не копился мусор между сессиями.
    public var writesErrorLogFile: Bool {
        self != .none
    }

    public static func load(from defaults: UserDefaults? = nil) -> XrayLogLevelPreference {
        let store = defaults ?? AppGroupPaths.sharedDefaults
        guard let raw = store.string(forKey: appStorageKey),
              let value = XrayLogLevelPreference(rawValue: raw)
        else {
            return .default
        }
        return value
    }

    public static func save(_ value: XrayLogLevelPreference, to defaults: UserDefaults? = nil) {
        let store = defaults ?? AppGroupPaths.sharedDefaults
        store.set(value.rawValue, forKey: appStorageKey)
    }
}
