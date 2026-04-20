import Foundation

public enum SubscriptionFetchError: Error, Sendable, LocalizedError {
    case invalidURL
    case httpFailure(Int)
    /// HTTP 200, но тело пустое (часто пустой шаблон на панели или блокировка HWID).
    case emptyResponseBody
    /// Remnawave-панель явно сообщила, что HWID-лимит устройств исчерпан.
    /// Распознаётся по заголовкам `x-hwid-max-devices-reached: true` или
    /// `x-hwid-limit: true` (последний — для обратной совместимости
    /// v2RayTun). См. https://docs.rw/docs/features/hwid-device-limit/.
    case deviceLimitReached
    case network(Error)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid subscription URL."
        case .httpFailure(let code):
            return "HTTP error: \(code)."
        case .emptyResponseBody:
            return """
            The server returned a successful response, but the body is empty (0 bytes). Panels often behave this way: for clients with a regular User-Agent the template is not filled (for example Fallback / XRAY_BASE64), or a HWID limit is triggered. The “Browser” rule with Accept: text/html returns an HTML page without raw links in the body — SharX does not request HTML. Check the templates and limits on the subscription node.
            """
        case .deviceLimitReached:
            return "The subscription has reached its device limit. Remove an old device on the panel or ask the administrator to raise the limit for this account, then refresh the subscription again."
        case .network(let error):
            return error.localizedDescription
        }
    }
}

public struct SubscriptionFetchDetails: Sendable {
    public let body: Data
    /// Panel-style metadata extracted from HTTP response headers (Happ / Incy convention).
    /// Same keys appear as `#key: value` directives in the body; see `SubscriptionBodyDirectives`.
    public let headerDirectives: [String: String]

    /// `subscription-userinfo` header.
    public var subscriptionUserInfo: String? { headerDirectives["subscription-userinfo"] }
    /// `profile-title` header (plain or `base64:`).
    public var profileTitleRaw: String? { headerDirectives["profile-title"] }
    /// `profile-update-interval` header in hours.
    public var profileUpdateIntervalHours: Int? {
        SubscriptionFetcher.parseProfileUpdateIntervalHours(headerDirectives["profile-update-interval"])
    }
    /// `support-url` header.
    public var supportURLRaw: String? { headerDirectives["support-url"] }
    /// `profile-web-page-url` header.
    public var profileWebPageURLRaw: String? { headerDirectives["profile-web-page-url"] }
    /// `announce` header (plain or `base64:`).
    public var announceRaw: String? { headerDirectives["announce"] }
    /// `routing-enable` header (`true` / `1` enable, any other non-empty value disables).
    public var routingEnable: Bool? { SubscriptionBodyDirectives.parseBool(headerDirectives["routing-enable"]) }
    /// `hide-source-url` header (`true` / `1` hide, any other non-empty value shows).
    /// Panels opt into this when the subscription URL is sensitive and the user should not see
    /// or copy it from the app UI.
    public var hideSourceURL: Bool? { SubscriptionBodyDirectives.parseBool(headerDirectives["hide-source-url"]) }

    public init(body: Data, headerDirectives: [String: String]) {
        self.body = body
        self.headerDirectives = headerDirectives
    }
}

public struct SubscriptionFetcher: Sendable {
    /// SharX Connect branded User-Agent: `SharXConnect/<shortVersion>/<platform>/<build>`.
    /// Version and build are read from the hosting bundle at startup; platform is `ios` or `macos`.
    /// Panel admins can key on the `SharXConnect/` prefix to return a template for this client.
    public static let defaultUserAgent: String = Self.buildDefaultUserAgent()

    private static func buildDefaultUserAgent() -> String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = (info["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespaces)
        let build = (info["CFBundleVersion"] as? String)?.trimmingCharacters(in: .whitespaces)
        #if os(iOS)
        let platform = "ios"
        #elseif os(macOS)
        let platform = "macos"
        #elseif os(tvOS)
        let platform = "tvos"
        #elseif os(watchOS)
        let platform = "watchos"
        #else
        let platform = "apple"
        #endif
        let v = (version?.isEmpty == false) ? version! : "1.0"
        let b = (build?.isEmpty == false) ? build! : "1"
        return "SharXConnect/\(v)/\(platform)/\(b)"
    }

    public init() {}

    public func fetch(url: URL) async throws -> Data {
        try await fetchDetails(url: url).body
    }

    /// Тело ответа и типичные заголовки панели (`subscription-userinfo`, `profile-title`).
    public func fetchDetails(url: URL, extraHeaders: [String: String] = [:]) async throws -> SubscriptionFetchDetails {
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        // Не просим text/html: иначе многие панели отдают SPA без списка ссылок в теле.
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue(Self.defaultUserAgent, forHTTPHeaderField: "User-Agent")
        for (name, value) in SubscriptionDeviceHeaders.remnawaveHeaderFields() {
            request.setValue(value, forHTTPHeaderField: name)
        }
        for (name, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: name)
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw SubscriptionFetchError.httpFailure(-1)
            }
            // HWID-лимит имеет смысл проверять до кода ответа: даже при 2xx
            // Remnawave честно выставляет флаг «достигнут лимит» в заголовках,
            // но тело может быть либо пустым (`XRAY_BASE64` шаблон не
            // отрендерился), либо содержать «заглушечный» конфиг. Вытаскивая
            // ошибку сразу, пользователь увидит понятное сообщение, а не
            // «пустое тело»/«не распарсилось».
            if Self.parseBoolHeader(http, name: "x-hwid-max-devices-reached")
                || Self.parseBoolHeader(http, name: "x-hwid-limit")
            {
                throw SubscriptionFetchError.deviceLimitReached
            }
            guard (200 ... 299).contains(http.statusCode) else {
                throw SubscriptionFetchError.httpFailure(http.statusCode)
            }
            guard !data.isEmpty else {
                throw SubscriptionFetchError.emptyResponseBody
            }
            var directives: [String: String] = [:]
            for key in SubscriptionBodyDirectives.knownKeys {
                if let v = Self.headerValue(http, name: key), !v.isEmpty {
                    directives[key] = v
                }
            }
            return SubscriptionFetchDetails(body: data, headerDirectives: directives)
        } catch let e as SubscriptionFetchError {
            throw e
        } catch {
            throw SubscriptionFetchError.network(error)
        }
    }

    private static func headerValue(_ response: HTTPURLResponse, name: String) -> String? {
        for (key, value) in response.allHeaderFields {
            guard let ks = key as? String, let vs = value as? String else { continue }
            if ks.lowercased() == name.lowercased() {
                return vs
            }
        }
        return nil
    }

    /// `true` если заголовок присутствует и его значение — `true`/`1`/`yes`.
    /// Используется для флагов Remnawave (`x-hwid-max-devices-reached`,
    /// `x-hwid-limit`, `x-hwid-not-supported` и т. п.).
    private static func parseBoolHeader(_ response: HTTPURLResponse, name: String) -> Bool {
        guard let raw = headerValue(response, name: name)?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return false
        }
        switch raw.lowercased() {
        case "1", "true", "yes", "on": return true
        default: return false
        }
    }

    /// Типичный `Profile-Update-Interval`: целое число **часов** между обновлениями.
    static func parseProfileUpdateIntervalHours(_ raw: String?) -> Int? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        guard let n = Int(raw), n > 0 else { return nil }
        return n
    }
}
