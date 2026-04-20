import Foundation

public struct ProxyNode: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var name: String
    public var rawLink: String
    public var kind: ProxyKind

    public init(id: UUID = UUID(), name: String, rawLink: String, kind: ProxyKind) {
        self.id = id
        self.name = name
        self.rawLink = rawLink
        self.kind = kind
    }
}

public enum ProxyKind: String, Sendable, Codable {
    case vless
    case vmess
    case trojan
    case shadowsocks
    /// Hysteria2 (Xray `protocol`: `hysteria`, `version`: 2).
    case hysteria2
    case unknown

    /// Maps Xray outbound `protocol` field (lowercased).
    public static func fromXrayOutboundProtocol(_ proto: String) -> ProxyKind {
        switch proto.lowercased() {
        case "vless": return .vless
        case "vmess": return .vmess
        case "trojan": return .trojan
        case "shadowsocks": return .shadowsocks
        case "hysteria": return .hysteria2
        default: return .unknown
        }
    }
}
