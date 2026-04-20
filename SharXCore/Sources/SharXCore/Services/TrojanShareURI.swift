import Foundation

/// Разбор `trojan://` share-ссылки. `URL(string:)` часто даёт `nil` или неверный host, если в пароле есть `/`, `:`, пробелы без percent-encoding.
enum TrojanShareURI: Sendable {
    struct Parsed: Sendable {
        let password: String
        let host: String
        let port: Int
        let query: [String: String]
    }

    static func parse(_ rawLink: String) throws -> Parsed {
        let trimmed = rawLink.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("trojan://") else {
            throw XrayConfigError.malformedLink
        }

        if let url = URL(string: trimmed),
           url.scheme?.lowercased() == "trojan",
           let host = url.host
        {
            let rawUserinfo = url.password ?? url.user
            if let rawUserinfo {
                let decoded = rawUserinfo.removingPercentEncoding ?? rawUserinfo
                if !decoded.isEmpty {
                    var q: [String: String] = [:]
                    URLComponents(url: url, resolvingAgainstBaseURL: false)?
                        .queryItems?
                        .forEach { q[$0.name.lowercased()] = $0.value }
                    return Parsed(
                        password: decoded,
                        host: host,
                        port: url.port ?? 443,
                        query: q
                    )
                }
            }
        }

        return try parseManually(trimmed)
    }

    private static func parseManually(_ trimmed: String) throws -> Parsed {
        var rest = String(trimmed.dropFirst("trojan://".count))
        if let hash = rest.firstIndex(of: "#") {
            rest = String(rest[..<hash])
        }
        var query: [String: String] = [:]
        if let q = rest.firstIndex(of: "?") {
            let qs = String(rest[rest.index(after: q)...])
            rest = String(rest[..<q])
            query = parseQueryString(qs)
        }
        rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let at = rest.firstIndex(of: "@") else {
            throw XrayConfigError.malformedLink
        }
        let userinfo = String(rest[..<at])
        let authority = String(rest[rest.index(after: at)...])
        guard !userinfo.isEmpty else {
            throw XrayConfigError.malformedLink
        }
        let password = userinfo.removingPercentEncoding ?? userinfo
        guard !password.isEmpty else {
            throw XrayConfigError.malformedLink
        }
        let (host, port) = try parseHostPort(authority)
        return Parsed(password: password, host: host, port: port, query: query)
    }

    private static func parseHostPort(_ authority: String) throws -> (String, Int) {
        let t = authority.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw XrayConfigError.malformedLink }
        if t.hasPrefix("[") {
            guard let close = t.firstIndex(of: "]") else {
                throw XrayConfigError.malformedLink
            }
            let hostBrackets = String(t[...close])
            let after = t.index(after: close)
            if after < t.endIndex, t[after] == ":" {
                let portStr = String(t[t.index(after: after)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard let p = Int(portStr), p > 0, p <= 65535 else {
                    throw XrayConfigError.malformedLink
                }
                return (hostBrackets, p)
            }
            return (hostBrackets, 443)
        }
        let parts = t.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count >= 2, let p = Int(String(parts.last!)), p > 0, p <= 65535 {
            let hostPart = parts.dropLast().joined(separator: ":")
            guard !hostPart.isEmpty else { throw XrayConfigError.malformedLink }
            return (hostPart, p)
        }
        return (t, 443)
    }

    private static func parseQueryString(_ qs: String) -> [String: String] {
        var out: [String: String] = [:]
        for pair in qs.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let name = parts.first else { continue }
            let keyRaw = String(name)
            let key = (keyRaw.removingPercentEncoding ?? keyRaw).lowercased()
            let rawVal = parts.count > 1 ? String(parts[1]) : ""
            let val = rawVal.removingPercentEncoding ?? rawVal
            out[key] = val
        }
        return out
    }
}
