import Foundation

/// Встраивает готовый JSON одного outbound Xray в `ProxyNode.rawLink`, чтобы не терять поля при конвертации панели → URI.
public enum PassthroughXrayOutbound: Sendable {
    public static let schemePrefix = "sharx-xray-outbound:"

    public static func encode(_ outbound: [String: Any]) throws -> String {
        var o = outbound
        o["tag"] = "proxy"
        let data = try JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])
        return schemePrefix + data.base64EncodedString()
    }

    public static func decode(_ rawLink: String) throws -> [String: Any] {
        guard rawLink.hasPrefix(schemePrefix) else {
            throw PassthroughXrayOutboundError.notPassthrough
        }
        let b64 = String(rawLink.dropFirst(schemePrefix.count))
        guard let data = Data(base64Encoded: b64),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw PassthroughXrayOutboundError.invalidPayload
        }
        return obj
    }
}

public enum PassthroughXrayOutboundError: Error, Sendable {
    case notPassthrough
    case invalidPayload
}
