import Foundation
import SwiftData

@MainActor
public final class SubscriptionRefreshService {
    private let fetcher = SubscriptionFetcher()

    public init() {}

    public func refresh(_ entity: SubscriptionEntity, context: ModelContext) async throws {
        guard let url = URL(string: entity.sourceURLString) else {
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

        // Routing profile packaged inside subscription JSON (SharX-native extension).
        if var routing = SubscriptionRoutingExtractor.extract(from: text) {
            if routing.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                routing.name = entity.effectiveDisplayName
            }
            try? RoutingProfileStore.upsert(routing)
        }

        // Apply global routing toggle AFTER the routing profile has been upserted so
        // the `routing-enable: 0` switch immediately reflects in the next connect.
        if let routingEnabled = SubscriptionBodyDirectives.parseBool(merged["routing-enable"]) {
            try? RoutingProfileStore.setRoutingEnabled(routingEnabled)
        }

        try context.save()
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
    }
}
