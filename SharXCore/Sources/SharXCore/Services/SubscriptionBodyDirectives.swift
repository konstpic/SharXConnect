import Foundation

/// Happ / Incy in-body directives: leading lines like `#key: value` or `#key value`
/// placed at the top of the subscription body, before any share links.
///
/// The panel docs (Happ `app-management`, Incy `management`) treat the same set of
/// parameters interchangeably between HTTP headers and these inline comments.
/// Example body:
///
/// ```text
/// #profile-title: My VPN
/// #support-url: https://t.me/support
/// #announce: base64:SGVsbG8=
/// vless://…
/// vmess://…
/// ```
///
/// We scan only the *leading* block of `#`-lines and stop at the first non-directive line:
/// share links or base64 blobs must not be treated as directive keys.
public enum SubscriptionBodyDirectives: Sendable {
    /// All directive keys we currently read. Lowercase canonical form.
    public static let knownKeys: Set<String> = [
        "profile-update-interval",
        "profile-title",
        "subscription-userinfo",
        "support-url",
        "profile-web-page-url",
        "announce",
        "routing-enable",
        "hide-source-url",
        // SharX: панель задаёт оформление клиента (см. `SubscriptionPanelThemeDirectives`).
        "sharx-color-scheme",
        "sharx-accent-palette",
        // Happ / Incy: raw Base64 or `*://routing/{add|onadd}/<base64>` (see `RoutingSubscriptionAnnouncementParser`).
        "routing",
    ]

    /// Parses leading `#key: value` / `#key value` lines from plaintext.
    /// Returns a dictionary keyed by lowercased directive name. Unknown keys are kept
    /// so downstream code can look them up, but we do not stop on them.
    public static func parse(from plaintext: String) -> [String: String] {
        var result: [String: String] = [:]
        for rawLine in plaintext.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            guard line.hasPrefix("#") else { break }
            let tail = line.dropFirst().trimmingCharacters(in: .whitespaces)
            guard let (key, value) = splitKeyValue(tail) else { continue }
            let k = key.lowercased()
            if result[k] == nil {
                result[k] = value
            }
        }
        return result
    }

    /// Strips optional `base64:` prefix and surrounding whitespace; returns the **raw Base64 string**
    /// for `RoutingAnnounceDecoder` (payload is JSON bytes, not UTF-8 text like `profile-title`).
    public static func routingAnnouncePayloadString(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.lowercased().hasPrefix("base64:") {
            s = String(s.dropFirst(7)).trimmingCharacters(in: .whitespaces)
        }
        return s.isEmpty ? nil : s
    }

    /// Strips optional `base64:` prefix; returns UTF-8 decoded text, otherwise the raw value.
    /// Mirrors how panels advertise free-form text fields (`profile-title`, `announce`).
    public static func decodeMaybeBase64(_ raw: String?) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if s.lowercased().hasPrefix("base64:") {
            s = String(s.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            guard let data = Data(base64Encoded: s, options: [.ignoreUnknownCharacters]),
                  let decoded = String(data: data, encoding: .utf8)
            else {
                return nil
            }
            return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    /// Interprets panel boolean values. Panels send `true` / `1` for ON and any other
    /// non-empty token for OFF (per Happ docs). Nil input → nil.
    public static func parseBool(_ raw: String?) -> Bool? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        let lower = s.lowercased()
        if lower == "true" || lower == "1" || lower == "yes" || lower == "on" {
            return true
        }
        return false
    }

    private static func splitKeyValue(_ raw: String) -> (String, String)? {
        if let colon = raw.firstIndex(of: ":") {
            let k = String(raw[..<colon]).trimmingCharacters(in: .whitespaces)
            let v = String(raw[raw.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            guard !k.isEmpty, !v.isEmpty else { return nil }
            return (k, v)
        }
        let parts = raw.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        return (parts[0], parts[1])
    }
}
