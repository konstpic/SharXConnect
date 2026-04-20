import Foundation

public enum SubscriptionParser: Sendable {
    /// Returns the human-readable plaintext form of a subscription body: if the body is a single
    /// base64 blob with share links inside, the decoded content is returned; otherwise the trimmed
    /// input is returned unchanged. Used by both node parsing and Happ/Incy `#directive` scanning.
    public static func normalizedPlaintext(_ plaintext: String) -> String {
        let trimmed = plaintext.trimmingCharacters(in: .whitespacesAndNewlines)
        if let decoded = decodePossibleBase64List(trimmed) {
            return decoded
        }
        return trimmed
    }

    /// Parses subscription body: newline links, base64 list, JSON with links, or free text with embedded `vless://` / `vmess://` / etc.
    public static func parse(plaintext: String) throws -> [ProxyNode] {
        let trimmed = plaintext.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SubscriptionParseError.emptyPayload
        }

        if let decoded = decodePossibleBase64List(trimmed) {
            if let jsonNodes = tryParseJSONNodes(decoded), !jsonNodes.isEmpty {
                return jsonNodes
            }
            let nodes = try parseLinesOrExtract(decoded)
            if !nodes.isEmpty { return nodes }
        }

        if let jsonNodes = tryParseJSONNodes(trimmed), !jsonNodes.isEmpty {
            return jsonNodes
        }

        return try parseLinesOrExtract(trimmed)
    }

    /// Панели часто отдают JSON: `{ "links": [...] }`, массив строк, sing-box-подобные деревья — собираем все строковые листья и вытаскиваем share-ссылки.
    private static func tryParseJSONNodes(_ text: String) -> [ProxyNode]? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.first == "{" || t.first == "[" else { return nil }
        guard let data = t.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data)
        else {
            return nil
        }
        if let fromConfigs = SubscriptionJSONNodeBuilder.nodes(from: json), !fromConfigs.isEmpty {
            return fromConfigs
        }
        let strings = collectJSONStringLeaves(json)
        var seen = Set<String>()
        var nodes: [ProxyNode] = []
        var idx = 0
        for s in strings {
            let line = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if let node = parseSingleLink(line, fallbackIndex: idx), node.kind != .unknown {
                if seen.insert(node.rawLink).inserted {
                    nodes.append(node)
                    idx += 1
                }
            } else {
                for node in extractLinksWithRegex(line) {
                    if seen.insert(node.rawLink).inserted {
                        nodes.append(node)
                        idx += 1
                    }
                }
            }
        }
        return nodes.isEmpty ? nil : nodes
    }

    private static func collectJSONStringLeaves(_ json: Any) -> [String] {
        switch json {
        case let s as String:
            return [s]
        case let arr as [Any]:
            return arr.flatMap { collectJSONStringLeaves($0) }
        case let dict as [String: Any]:
            return dict.values.flatMap { collectJSONStringLeaves($0) }
        default:
            return []
        }
    }

    private static func parseLinesOrExtract(_ text: String) throws -> [ProxyNode] {
        var nodes = try parseLinesStrict(text)
        if nodes.isEmpty {
            nodes = extractLinksWithRegex(text)
        }
        guard !nodes.isEmpty else {
            throw SubscriptionParseError.noRecognizedLinks
        }
        return nodes
    }

    /// Only lines that look like share links (not arbitrary garbage lines).
    private static func parseLinesStrict(_ text: String) throws -> [ProxyNode] {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        var nodes: [ProxyNode] = []
        for (index, line) in lines.enumerated() {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            guard let node = parseSingleLink(line, fallbackIndex: index), node.kind != .unknown else { continue }
            nodes.append(node)
        }
        return nodes
    }

    private static func decodePossibleBase64List(_ s: String) -> String? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "+/=\n\r "))
        guard s.unicodeScalars.allSatisfy({ allowed.contains($0) || $0 == "\t" }) else {
            return nil
        }
        let cleaned = s.replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard let data = Data(base64Encoded: cleaned, options: [.ignoreUnknownCharacters]) else {
            return nil
        }
        guard let text = String(data: data, encoding: .utf8), text.contains("://") else {
            return nil
        }
        return text
    }

    private static func extractLinksWithRegex(_ text: String) -> [ProxyNode] {
        let patterns = [
            #"vless://[^\s"'<>]+"#,
            #"vmess://[^\s"'<>]+"#,
            #"trojan://[^\s"'<>]+"#,
            #"ss://[^\s"'<>]+"#,
            #"hysteria2://[^\s"'<>]+"#,
            #"hy2://[^\s"'<>]+"#,
        ]
        var seen = Set<String>()
        var nodes: [ProxyNode] = []
        var index = 0
        for pattern in patterns {
            guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            re.enumerateMatches(in: text, options: [], range: range) { match, _, _ in
                guard let match, match.numberOfRanges >= 1,
                      let r = Range(match.range(at: 0), in: text)
                else { return }
                let link = String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !link.isEmpty, !seen.contains(link) else { return }
                seen.insert(link)
                if let node = parseSingleLink(link, fallbackIndex: index), node.kind != .unknown {
                    nodes.append(node)
                    index += 1
                }
            }
        }
        return nodes
    }

    private static func parseSingleLink(_ line: String, fallbackIndex: Int) -> ProxyNode? {
        let lower = line.lowercased()
        let kind: ProxyKind
        if lower.hasPrefix("vless://") {
            kind = .vless
        } else if lower.hasPrefix("vmess://") {
            kind = .vmess
        } else if lower.hasPrefix("trojan://") {
            kind = .trojan
        } else if lower.hasPrefix("ss://") {
            kind = .shadowsocks
        } else if lower.hasPrefix("hy2://") || lower.hasPrefix("hysteria2://") {
            kind = .hysteria2
        } else {
            return nil
        }
        let name = extractName(from: line) ?? "Server \(fallbackIndex + 1)"
        return ProxyNode(name: name, rawLink: line, kind: kind)
    }

    private static func extractName(from link: String) -> String? {
        guard let hash = link.split(separator: "#", maxSplits: 1).last else { return nil }
        return String(hash).removingPercentEncoding ?? String(hash)
    }
}

public enum SubscriptionParseError: Error, Sendable, LocalizedError {
    case emptyPayload
    case noRecognizedLinks
    /// Вместо списка узлов пришла HTML-страница (часто правило «Browser» на панели).
    case receivedMarkupInsteadOfSubscription

    public var errorDescription: String? {
        switch self {
        case .emptyPayload:
            return "Empty server response after download or decryption."
        case .noRecognizedLinks:
            return "No vless://, vmess://, trojan://, ss://, or hy2:// links found. Check the subscription format, or turn off “Encrypted with public key” if the URL returns plain text without RSA."
        case .receivedMarkupInsteadOfSubscription:
            return "Received an HTML page instead of a subscription. The panel returned a browser SPA. SharX does not request HTML (Accept: */*). Configure the node to serve a raw list (Fallback / base64) for clients without Accept: text/html."
        }
    }
}
