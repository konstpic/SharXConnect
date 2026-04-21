import Foundation

/// Извлекает вложенный профиль маршрутизации из JSON-тела подписки (без изменения парсера узлов).
public enum SubscriptionRoutingExtractor: Sendable {
    /// Ключи верхнего уровня, под которыми панель может положить анонс (регистр имени ключа не важен).
    private static let nestedKeyCandidates: [String] = [
        "routing", "routingProfile", "Routing", "routing_profile",
        "announce", "routing_announce", "routingAnnounce",
    ]

    public static func extract(from plaintext: String) -> RoutingProfile? {
        let t = plaintext.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.first == "{" || t.first == "[" else { return nil }
        guard let data = t.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data)
        else {
            return nil
        }

        if let dict = json as? [String: Any] {
            if let p = extractFromDictionary(dict) { return p }
        }
        if let arr = json as? [Any], let first = arr.first as? [String: Any] {
            return extractFromDictionary(first)
        }
        return nil
    }

    private static func extractFromDictionary(_ dict: [String: Any]) -> RoutingProfile? {
        for key in dict.keys {
            guard nestedKeyCandidates.contains(where: { $0.caseInsensitiveCompare(key) == .orderedSame }) else {
                continue
            }
            guard let value = dict[key] else { continue }
            if let p = decodeRoutingValue(value) { return p }
        }
        if dict["GlobalProxy"] != nil || dict["globalProxy"] != nil {
            return decodeRoutingDictionary(dict)
        }
        return nil
    }

    private static func decodeRoutingValue(_ value: Any) -> RoutingProfile? {
        if let s = value as? String {
            if let parsed = RoutingSubscriptionAnnouncementParser.parse(s),
               let p = try? RoutingAnnounceDecoder.decodeProfile(base64Payload: parsed.payload)
            {
                return p
            }
            return try? RoutingAnnounceDecoder.decodeProfile(base64Payload: s)
        }
        if let nested = value as? [String: Any] {
            return decodeRoutingDictionary(nested)
        }
        return nil
    }

    private static func decodeRoutingDictionary(_ dict: [String: Any]) -> RoutingProfile? {
        guard JSONSerialization.isValidJSONObject(dict),
              let data = try? JSONSerialization.data(withJSONObject: dict, options: [])
        else {
            return nil
        }
        return try? JSONDecoder().decode(RoutingProfile.self, from: data)
    }
}
