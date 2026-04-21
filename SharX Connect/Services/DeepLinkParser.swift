import Foundation

enum DeepLinkParser {
    /// URL-схемы, на которые откликается приложение (должны совпадать с
    /// `CFBundleURLSchemes` в `AppInfo.plist`). Держим в одном месте, чтобы
    /// парсер и документация жили в синхроне и не расходились руками.
    ///
    /// - `sharx` — публичная, задокументированная схема приложения. На ней
    ///   строятся все внутренние QR-коды, шаблоны в документации и раздел
    ///   настроек «URL-схемы».
    /// - `happ`, `incy` — тихие совместимые aliases: в русскоязычных каналах
    ///   многие распространяют подписочные QR-коды именно с этими схемами.
    ///   SharX открывает их, чтобы пользователю не пришлось переклеивать
    ///   ссылку вручную; в UI они не светятся, чтобы не давать ложного
    ///   ощущения «поддержки» чужих продуктов.
    static let supportedSchemes: [String] = [
        "sharx",
        "happ",
        "incy",
    ]

    /// Схема SharX Connect — единственная, которую пользователь видит в UI
    /// и про которую читает в документации. Остальные записи `supportedSchemes`
    /// — молчаливые aliases, работают, но в списке не фигурируют.
    static let publicScheme: String = "sharx"

    /// Быстрая проверка: относится ли URL к одной из поддерживаемых схем.
    static func isSupportedScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return supportedSchemes.contains(scheme)
    }

    enum TunnelCommand: String, Sendable {
        case connect
        case disconnect
        case toggle
    }

    /// `<scheme>://{connect|open|start|disconnect|stop|close|toggle}` — управление
    /// туннелем. `open`/`start` трактуются как `connect`, `stop`/`close` как
    /// `disconnect`, чтобы шорткаты и автоматизации переживали разные
    /// формулировки со стороны пользователя.
    static func parseTunnelCommand(_ url: URL) -> TunnelCommand? {
        guard isSupportedScheme(url) else { return nil }
        guard let host = url.host?.lowercased() else { return nil }
        switch host {
        case "connect", "open", "start":
            return .connect
        case "disconnect", "stop", "close":
            return .disconnect
        case "toggle":
            return .toggle
        default:
            return nil
        }
    }

    /// `<scheme>://add?url=...&name=...`
    static func parseAddSubscription(_ url: URL) -> (url: URL, name: String?)? {
        guard isSupportedScheme(url) else { return nil }
        guard url.host?.lowercased() == "add" else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems
        else {
            return nil
        }
        var dict: [String: String] = [:]
        for item in items {
            if let v = item.value {
                dict[item.name.lowercased()] = v
            }
        }
        guard let urlString = dict["url"],
              let subURL = URL(string: urlString)
        else {
            return nil
        }
        let name = dict["name"].flatMap { $0.removingPercentEncoding }
        return (subURL, name)
    }

    /// `<scheme>://routing/add/<base64(JSON)>` — сегмент после `add/`.
    static func parseRoutingAddPayload(_ url: URL) -> String? {
        guard isSupportedScheme(url) else { return nil }
        guard url.host?.lowercased() == "routing" else { return nil }
        let comps = url.pathComponents
        guard comps.count >= 3,
              comps[1].lowercased() == "add"
        else {
            return nil
        }
        return comps.dropFirst(2).joined(separator: "/")
    }
}
