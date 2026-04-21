import Foundation

enum DeepLinkParser {
    /// URL-схемы, на которые откликается приложение (должны совпадать с
    /// `CFBundleURLSchemes` в `AppInfo.plist`). Держим в одном месте, чтобы
    /// парсер, экран настроек «Supported URL schemes» и документация всегда
    /// жили в синхроне и не расходились руками.
    ///
    /// - `sharx` — собственная схема приложения, на ней строятся все
    ///   внутренние QR-коды и шаблоны в документации.
    /// - `happ`, `incy` — community-совместимые aliases: в русскоязычных
    ///   каналах многие распространяют подписочные QR-коды именно с этими
    ///   схемами. SharX умеет их открывать, чтобы юзеру не нужно было
    ///   переклеивать ссылку вручную.
    static let supportedSchemes: [String] = [
        "sharx",
        "happ",
        "incy",
    ]

    /// Быстрая проверка: относится ли URL к одной из поддерживаемых схем.
    static func isSupportedScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return supportedSchemes.contains(scheme)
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
