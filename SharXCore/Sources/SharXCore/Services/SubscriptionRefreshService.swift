import Foundation
import SwiftData

/// Результат обновления подписки для вывода на UI («успех», «добавился профиль X» и т. п.).
public struct SubscriptionRefreshOutcome: Sendable, Equatable {
    public enum RoutingChange: Sendable, Equatable {
        case added
        case updated
    }

    public struct RoutingImport: Sendable, Equatable {
        public let profileName: String
        public let change: RoutingChange
        public let mode: RoutingSubscriptionImportMode
        public let becameActive: Bool
    }

    public var nodeCount: Int
    public var routingImport: RoutingImport?
    public var geoUpdate: GeoDataDownloader.Update?

    public init(
        nodeCount: Int,
        routingImport: RoutingImport? = nil,
        geoUpdate: GeoDataDownloader.Update? = nil
    ) {
        self.nodeCount = nodeCount
        self.routingImport = routingImport
        self.geoUpdate = geoUpdate
    }
}

/// События, которые `refresh` эмитит по ходу работы. UI использует их для
/// последовательной очереди баннеров: «Обновление подписки…» → «Подписка
/// обновлена» → «Профиль маршрутизации…» → «Обновление геофайлов…» →
/// «Гео-файлы обновлены».
public enum SubscriptionRefreshEvent: Sendable {
    case routingImported(
        profileName: String,
        change: SubscriptionRefreshOutcome.RoutingChange,
        becameActive: Bool
    )
    case geoDownloadStarted
    case geoDownloadFinished(GeoDataDownloader.Update)
}

@MainActor
public final class SubscriptionRefreshService {
    private let fetcher = SubscriptionFetcher()

    public init() {}

    @discardableResult
    public func refresh(
        _ entity: SubscriptionEntity,
        context: ModelContext,
        onEvent: @MainActor (SubscriptionRefreshEvent) -> Void = { _ in }
    ) async throws -> SubscriptionRefreshOutcome {
        // Inline-подписка: в `sourceURLString` лежит не HTTP-адрес, а сам
        // share-body (одна или несколько `vless://` / `vmess://` / `trojan://`
        // / `ss://` / `hy2://` ссылок, возможно в base64). Такие подписки
        // добавляются при вставке share-link'ов из буфера обмена — сетевого
        // запроса тут делать не надо, просто парсим тело локально.
        // Детектор: если `SubscriptionParser.parse(plaintext:)` вытаскивает
        // хотя бы один узел, а префикс строки не `http://` / `https://`,
        // считаем подписку inline и возвращаем результат без fetch'а.
        let rawSource = entity.sourceURLString
        let lowerSource = rawSource.lowercased()
        if !lowerSource.hasPrefix("http://"), !lowerSource.hasPrefix("https://"),
           let inlineNodes = try? SubscriptionParser.parse(plaintext: rawSource),
           !inlineNodes.isEmpty
        {
            let normalizedInline = SubscriptionParser.normalizedPlaintext(rawSource)
            let inlineDirectives = SubscriptionBodyDirectives.parse(from: normalizedInline)
            SubscriptionPanelThemeDirectives.applyFromMergedDirectives(inlineDirectives)

            entity.nodes = inlineNodes
            entity.lastFetched = Date()
            if entity.selectedNodeIndex >= inlineNodes.count {
                entity.selectedNodeIndex = 0
            }
            // Inline-подписка не имеет «видимого» URL для пользователя: в
            // настройках бессмысленно показывать сырой `vless://…#хвост`
            // в поле «источник подписки». Ставим флаг hide, если админ
            // панели ещё не успел этого сделать явно.
            entity.hideSourceURL = true
            try context.save()
            return SubscriptionRefreshOutcome(
                nodeCount: inlineNodes.count,
                routingImport: nil,
                geoUpdate: nil
            )
        }

        guard let url = URL(string: rawSource) else {
            throw SubscriptionFetchError.invalidURL
        }
        var extra: [String: String] = [:]
        if entity.autoRefreshEnabled {
            extra["X-SharX-Refresh-Planned-Seconds"] = "\(entity.autoRefreshIntervalSeconds)"
        }
        let details = try await fetcher.fetchDetails(url: url, extraHeaders: extra)

        let text = String(decoding: details.body, as: UTF8.self)
        let probe = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if probe.hasPrefix("<!DOCTYPE") || probe.hasPrefix("<!doctype")
            || probe.hasPrefix("<html") || probe.hasPrefix("<HTML")
        {
            throw SubscriptionParseError.receivedMarkupInsteadOfSubscription
        }

        // Parse Happ / Incy `#key: value` directives at the top of the **decoded** plaintext.
        // Base64-packed subscriptions must be unpacked first, otherwise directives hide behind base64.
        let normalized = SubscriptionParser.normalizedPlaintext(text)
        let bodyDirectives = SubscriptionBodyDirectives.parse(from: normalized)

        // Header wins over body directive when both are present (HTTP headers are more authoritative).
        let merged = bodyDirectives.merging(details.headerDirectives) { _, headerValue in headerValue }

        applyDirectives(merged, to: entity)

        let nodes = try SubscriptionParser.parse(plaintext: text)
        entity.nodes = nodes
        entity.lastFetched = Date()
        if entity.selectedNodeIndex >= nodes.count {
            entity.selectedNodeIndex = 0
        }

        var routingImport: SubscriptionRefreshOutcome.RoutingImport?
        var geoUpdate: GeoDataDownloader.Update?
        // Routing: `routing` header / `#routing` (Happ / Incy), else last `*://routing/{add|onadd}/…` in plaintext, else JSON body.
        if let resolved = Self.resolveSubscriptionRouting(merged: merged, plaintext: text) {
            var routing = resolved.profile
            if routing.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                routing.name = entity.effectiveDisplayName
            }
            let existed = Self.routingProfileExists(matching: routing)
            if let savedId = try? RoutingProfileStore.upsert(routing) {
                var becameActive = false
                if resolved.mode == .onadd {
                    try? RoutingProfileStore.setActiveProfile(id: savedId)
                    try? RoutingProfileStore.setRoutingEnabled(true)
                    becameActive = true
                }
                let change: SubscriptionRefreshOutcome.RoutingChange = existed ? .updated : .added
                routingImport = SubscriptionRefreshOutcome.RoutingImport(
                    profileName: routing.name,
                    change: change,
                    mode: resolved.mode,
                    becameActive: becameActive
                )
                onEvent(
                    .routingImported(
                        profileName: routing.name,
                        change: change,
                        becameActive: becameActive
                    )
                )
                let hasGeoSource = !routing.geoipURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || !routing.geositeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if hasGeoSource {
                    onEvent(.geoDownloadStarted)
                    let update = await GeoDataDownloader.update(for: routing)
                    geoUpdate = update
                    onEvent(.geoDownloadFinished(update))
                }
            }
        }

        // Apply global routing toggle AFTER the routing profile has been upserted so
        // the `routing-enable: 0` switch immediately reflects in the next connect.
        if let routingEnabled = SubscriptionBodyDirectives.parseBool(merged["routing-enable"]) {
            try? RoutingProfileStore.setRoutingEnabled(routingEnabled)
        }

        try context.save()

        return SubscriptionRefreshOutcome(
            nodeCount: nodes.count,
            routingImport: routingImport,
            geoUpdate: geoUpdate
        )
    }

    private static func resolveSubscriptionRouting(
        merged: [String: String],
        plaintext: String
    ) -> (profile: RoutingProfile, mode: RoutingSubscriptionImportMode)? {
        if let raw = merged["routing"],
           let parsed = RoutingSubscriptionAnnouncementParser.parse(raw),
           let profile = try? RoutingAnnounceDecoder.decodeProfile(base64Payload: parsed.payload)
        {
            return (profile, parsed.mode)
        }
        if let parsed = RoutingSubscriptionAnnouncementParser.parseLastLink(fromPlaintext: plaintext),
           let profile = try? RoutingAnnounceDecoder.decodeProfile(base64Payload: parsed.payload)
        {
            return (profile, parsed.mode)
        }
        if let profile = SubscriptionRoutingExtractor.extract(from: plaintext) {
            return (profile, .add)
        }
        return nil
    }

    /// Матчится так же, как `RoutingProfileStore.upsert`: по id или по непустому имени.
    private static func routingProfileExists(matching profile: RoutingProfile) -> Bool {
        let doc = RoutingProfileStore.loadDocument()
        if doc.profiles.contains(where: { $0.id == profile.id }) { return true }
        let nameTrim = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nameTrim.isEmpty else { return false }
        return doc.profiles.contains {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(nameTrim) == .orderedSame
        }
    }

    private func applyDirectives(_ merged: [String: String], to entity: SubscriptionEntity) {
        if let decoded = SubscriptionBodyDirectives.decodeMaybeBase64(merged["profile-title"]),
           !decoded.isEmpty
        {
            entity.remoteDisplayName = decoded
        }
        if let userInfo = merged["subscription-userinfo"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !userInfo.isEmpty
        {
            entity.subscriptionUserInfoRaw = userInfo
        }
        if let h = SubscriptionFetcher.parseProfileUpdateIntervalHours(merged["profile-update-interval"]) {
            entity.panelProfileUpdateIntervalHours = h
        }
        entity.supportURLString = merged["support-url"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        entity.webPageURLString = merged["profile-web-page-url"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        // Announce max 200 chars per Happ docs; truncate defensively.
        if let announce = SubscriptionBodyDirectives.decodeMaybeBase64(merged["announce"]) {
            entity.announceText = String(announce.prefix(200))
        } else {
            entity.announceText = nil
        }
        entity.panelRoutingEnabled = SubscriptionBodyDirectives.parseBool(merged["routing-enable"])
        // Panel-driven opt-in: hide the subscription source URL in the detail screen.
        // Absent directive is treated as "no change" so a user-configured hide is not wiped
        // by a subsequent refresh from a panel that doesn't advertise the key.
        if let hide = SubscriptionBodyDirectives.parseBool(merged["hide-source-url"]) {
            entity.hideSourceURL = hide
        }
        SubscriptionPanelThemeDirectives.applyFromMergedDirectives(merged)
    }
}
