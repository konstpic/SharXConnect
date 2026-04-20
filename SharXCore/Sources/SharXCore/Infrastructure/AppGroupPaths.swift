import Foundation

public enum AppGroupPaths: Sendable {
    // App Group ID отличается между iOS и Mac Catalyst:
    // - iOS (App Store) принимает/требует короткое имя без префикса команды;
    // - Mac Catalyst + App Sandbox (обязателен для Mac App Store) требует
    //   префикс team id — именно этот литерал пишется в entitlements и именно
    //   его ждёт `containerURL(forSecurityApplicationGroupIdentifier:)` на
    //   macOS, иначе вернёт nil и всё общение main-app ↔ PacketTunnel
    //   падает на ранних этапах.
    //
    // Держим оба значения рядом и выбираем нужное через target environment,
    // чтобы оставаться в одном бинарнике SharXCore и для iPhone/iPad-сборки,
    // и для Catalyst-сборки этого же main-app.
    #if targetEnvironment(macCatalyst)
    public static let suiteName = "Q3M9UTRJTA.group.com.sharxapps.connect"
    #else
    public static let suiteName = "group.com.sharxapps.connect"
    #endif

    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suiteName)
    }

    /// Кросс-процессный `UserDefaults` на базе App Group. Используется всем
    /// кодом, которому нужно обмениваться настройками/состоянием между
    /// main-app'ом и расширениями (PacketTunnel, Widgets/Control Center
    /// intents). Если App Group по какой-то причине не подхватился
    /// (разработчик забыл capability), валимся на `.standard` — main-app
    /// продолжит работать, а extension'ы просто не увидят данные.
    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    /// LibXray / xray-core JSON (`RunXrayFromJSON`).
    public static var xrayConfigURL: URL? {
        containerURL?.appendingPathComponent("xray.json", isDirectory: false)
    }

    /// Optional directory for `geosite.dat` / `geoip.dat` (routing rules).
    public static var geoDataDirectoryURL: URL? {
        containerURL?.appendingPathComponent("geo", isDirectory: true)
    }

    public static var tunnelStateURL: URL? {
        containerURL?.appendingPathComponent("tunnel_state.json", isDirectory: false)
    }

    /// Persistent log from PacketTunnel extension (survives Xcode console resets).
    public static var tunnelExtensionLogURL: URL? {
        containerURL?.appendingPathComponent("tunnel_extension.log", isDirectory: false)
    }

    /// Системный журнал ядра Xray (ошибки/варнинги). Пишется самим xray-core
    /// по пути `log.error` из его конфигурации. Главный диагностический
    /// источник при проблемах с подключением — здесь видно, какие аутбаунды
    /// стартуют, на каких хэндшейк падает, TLS, DNS, routing и т. д.
    public static var xrayErrorLogURL: URL? {
        containerURL?.appendingPathComponent("xray_error.log", isDirectory: false)
    }

    /// Access-лог Xray: по одной строке на подключение. По умолчанию отключён
    /// в конфиге (пишем в `"none"`), потому что разрастается быстро.
    public static var xrayAccessLogURL: URL? {
        containerURL?.appendingPathComponent("xray_access.log", isDirectory: false)
    }

    /// Импортированный профиль маршрутизации (аннонс `sharx://routing/add/...`).
    public static var routingProfilesDocumentURL: URL? {
        containerURL?.appendingPathComponent("routing_profiles.json", isDirectory: false)
    }

    public static var routingProfileLegacyURL: URL? {
        containerURL?.appendingPathComponent("routing_profile.json", isDirectory: false)
    }

    public static func ensureContainer() throws -> URL {
        guard let url = containerURL else {
            throw AppGroupError.noContainer
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

public enum AppGroupError: Error, Sendable {
    case noContainer
}

extension AppGroupError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .noContainer:
            """
            No access to App Group “\(AppGroupPaths.suiteName)”. \
            In developer.apple.com create this App Group and enable it for both App IDs — the app and the SharXPacketTunnel extension; \
            in Xcode refresh the signing and reinstall the app on the device.
            """
        }
    }
}
