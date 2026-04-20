import Foundation

/// Разбор заголовков ответа подписки (Remnawave / панели).
public enum SubscriptionPanelMetadata: Sendable {
    /// Декодирует `profile-title`: обычный текст или префикс `base64:`.
    public static func decodeProfileTitle(_ raw: String?) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        let lower = s.lowercased()
        if lower.hasPrefix("base64:") {
            s = String(s.dropFirst(7))
            guard let data = Data(base64Encoded: s),
                  let decoded = String(data: data, encoding: .utf8)
            else {
                return nil
            }
            return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }
}
