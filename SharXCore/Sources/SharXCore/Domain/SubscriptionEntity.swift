import Foundation
import SwiftData

@Model
public final class SubscriptionEntity {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var sourceURLString: String
    public var lastFetched: Date?
    public var selectedNodeIndex: Int
    public var nodesJSON: Data?
    /// Заголовок с панели (`profile-title`, часто `base64:…`).
    public var remoteDisplayName: String?
    /// Сырой `subscription-userinfo` с панели (трафик, срок).
    public var subscriptionUserInfoRaw: String?
    /// Автообновление подписки в фоне (пока приложение активно).
    public var autoRefreshEnabled: Bool
    /// Интервал автообновления, секунды (пользователь).
    public var autoRefreshIntervalSeconds: Int
    /// Значение заголовка `Profile-Update-Interval` с панели (часы), если приходило.
    public var panelProfileUpdateIntervalHours: Int?
    /// Happ/Incy `support-url` (HTTP header or `#support-url` body directive).
    public var supportURLString: String?
    /// Happ/Incy `profile-web-page-url` (website button on the card).
    public var webPageURLString: String?
    /// Happ/Incy `announce` message (plain text, already decoded from optional `base64:` prefix).
    public var announceText: String?
    /// Happ/Incy `routing-enable` (nil = not announced; false = panel disables app-side routing).
    public var panelRoutingEnabled: Bool?
    /// Panel-set `hide-source-url` (default false). When true the app hides the subscription URL
    /// in settings (read-only and not displayed) — the panel considers the URL sensitive.
    public var hideSourceURL: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        sourceURLString: String,
        lastFetched: Date? = nil,
        selectedNodeIndex: Int = 0,
        nodesJSON: Data? = nil,
        remoteDisplayName: String? = nil,
        subscriptionUserInfoRaw: String? = nil,
        autoRefreshEnabled: Bool = true,
        autoRefreshIntervalSeconds: Int = 3600,
        panelProfileUpdateIntervalHours: Int? = nil,
        supportURLString: String? = nil,
        webPageURLString: String? = nil,
        announceText: String? = nil,
        panelRoutingEnabled: Bool? = nil,
        hideSourceURL: Bool = false
    ) {
        self.id = id
        self.name = name
        self.sourceURLString = sourceURLString
        self.lastFetched = lastFetched
        self.selectedNodeIndex = selectedNodeIndex
        self.nodesJSON = nodesJSON
        self.remoteDisplayName = remoteDisplayName
        self.subscriptionUserInfoRaw = subscriptionUserInfoRaw
        self.autoRefreshEnabled = autoRefreshEnabled
        self.autoRefreshIntervalSeconds = autoRefreshIntervalSeconds
        self.panelProfileUpdateIntervalHours = panelProfileUpdateIntervalHours
        self.supportURLString = supportURLString
        self.webPageURLString = webPageURLString
        self.announceText = announceText
        self.panelRoutingEnabled = panelRoutingEnabled
        self.hideSourceURL = hideSourceURL
    }

    /// Parsed support URL, trimmed; only http(s) and common deeplink schemes are returned.
    public var supportURL: URL? { Self.sanitizeURL(supportURLString) }
    /// Parsed website URL.
    public var webPageURL: URL? { Self.sanitizeURL(webPageURLString) }

    private static func sanitizeURL(_ raw: String?) -> URL? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        guard let url = URL(string: s), let scheme = url.scheme?.lowercased(), !scheme.isEmpty else { return nil }
        return url
    }

    /// Интервал автообновления с учётом рекомендации панели (часы → секунды).
    public var effectiveAutoRefreshIntervalSeconds: Int {
        let user = max(300, max(1, autoRefreshIntervalSeconds))
        if let h = panelProfileUpdateIntervalHours, h > 0 {
            let panelSeconds = h * 3600
            return max(user, panelSeconds)
        }
        return user
    }

    /// Имя для UI: с сервера, иначе локальное имя подписки.
    public var effectiveDisplayName: String {
        if let r = remoteDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty {
            return r
        }
        return name
    }

    public var nodes: [ProxyNode] {
        get {
            guard let nodesJSON else { return [] }
            return (try? JSONDecoder().decode([ProxyNode].self, from: nodesJSON)) ?? []
        }
        set {
            nodesJSON = try? JSONEncoder().encode(newValue)
        }
    }
}
