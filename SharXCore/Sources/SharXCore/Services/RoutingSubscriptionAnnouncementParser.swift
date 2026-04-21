import Foundation

/// Happ / Incy semantics for routing payloads on subscription refresh (`routing` header, `#routing`, or a line in the body).
public enum RoutingSubscriptionImportMode: Sendable, Equatable {
    /// `…/routing/add/…` — upsert only; active profile unchanged unless the list was empty.
    case add
    /// Raw Base64 or `…/routing/onadd/…` — upsert, set active profile, enable routing.
    case onadd
}

/// Parses `routing` HTTP / `#routing` values and plaintext `*://routing/{add|onadd}/<base64>` links (Happ / Incy).
public enum RoutingSubscriptionAnnouncementParser: Sendable {
    /// Parses a single `routing` header or directive string.
    public static func parse(_ raw: String?) -> (payload: String, mode: RoutingSubscriptionImportMode)? {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if let r = lower.range(of: "/routing/onadd/") {
            let token = firstPayloadToken(from: trimmed[r.upperBound...])
            return token.isEmpty ? nil : (token, .onadd)
        }
        if let r = lower.range(of: "/routing/add/") {
            let token = firstPayloadToken(from: trimmed[r.upperBound...])
            return token.isEmpty ? nil : (token, .add)
        }

        guard let payload = SubscriptionBodyDirectives.routingAnnouncePayloadString(trimmed), !payload.isEmpty else {
            return nil
        }
        // Bare Base64 (Happ format 1) — treat like `onadd` (apply immediately).
        return (payload, .onadd)
    }

    /// Scans subscription plaintext; the **last** parsable `/routing/add/` or `/routing/onadd/` occurrence wins (panel lines after nodes).
    public static func parseLastLink(fromPlaintext text: String) -> (payload: String, mode: RoutingSubscriptionImportMode)? {
        let lower = text.lowercased()
        struct Hit {
            let index: String.Index
            let payload: String
            let mode: RoutingSubscriptionImportMode
        }
        var hits: [Hit] = []
        var idx = lower.startIndex
        while let r = lower.range(of: "/routing/onadd/", range: idx ..< lower.endIndex) {
            let token = firstPayloadToken(from: text[r.upperBound...])
            if !token.isEmpty { hits.append(Hit(index: r.lowerBound, payload: token, mode: .onadd)) }
            idx = r.upperBound
        }
        idx = lower.startIndex
        while let r = lower.range(of: "/routing/add/", range: idx ..< lower.endIndex) {
            let token = firstPayloadToken(from: text[r.upperBound...])
            if !token.isEmpty { hits.append(Hit(index: r.lowerBound, payload: token, mode: .add)) }
            idx = r.upperBound
        }
        return hits.max(by: { $0.index < $1.index }).map { ($0.payload, $0.mode) }
    }

    private static func firstPayloadToken(from suffix: Substring) -> String {
        var s = suffix.trimmingCharacters(in: .whitespacesAndNewlines)
        if let i = s.firstIndex(where: { $0.isWhitespace || $0 == "#" }) {
            s = String(s[..<i])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
