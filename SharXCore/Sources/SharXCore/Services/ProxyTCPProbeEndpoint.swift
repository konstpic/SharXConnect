import Foundation

/// Хост:порт для TCP-«пинга» до прокси (без VPN): из share-ссылки или из passthrough outbound.
public enum ProxyTCPProbeEndpoint: Sendable {
    public static func resolve(_ node: ProxyNode) -> (host: String, port: UInt16)? {
        if node.rawLink.hasPrefix(PassthroughXrayOutbound.schemePrefix) {
            guard let o = try? PassthroughXrayOutbound.decode(node.rawLink) else { return nil }
            return fromOutbound(o)
        }
        if node.rawLink.lowercased().hasPrefix("trojan://"),
           let parsed = try? TrojanShareURI.parse(node.rawLink)
        {
            return (parsed.host, UInt16(clamping: parsed.port))
        }
        guard let url = URL(string: node.rawLink), let host = url.host else { return nil }
        let p = url.port.map { UInt16($0) } ?? defaultPort(for: node.kind)
        guard p > 0 else { return nil }
        return (host, p)
    }

    private static func defaultPort(for kind: ProxyKind) -> UInt16 {
        switch kind {
        case .shadowsocks: return 8388
        default: return 443
        }
    }

    private static func fromOutbound(_ o: [String: Any]) -> (host: String, port: UInt16)? {
        let proto = (o["protocol"] as? String)?.lowercased() ?? ""
        switch proto {
        case "vless":
            guard let settings = o["settings"] as? [String: Any] else { return nil }
            // Canonical Xray format: settings.vnext[0]
            if let vnext = settings["vnext"] as? [[String: Any]],
               let first = vnext.first,
               let address = first["address"] as? String,
               let port = first["port"] as? Int {
                return (address, UInt16(clamping: port))
            }
            // Flat panel format (3x-ui / marzban): settings.address + settings.port
            if let address = settings["address"] as? String,
               let port = intFromAny(settings["port"]) {
                return (address, UInt16(clamping: port))
            }
            return nil
        case "trojan":
            return trojanProbeEndpoint(settings: o["settings"] as? [String: Any])
        case "vmess", "shadowsocks":
            guard let settings = o["settings"] as? [String: Any],
                  let address = settings["address"] as? String,
                  let port = intFromAny(settings["port"])
            else { return nil }
            return (address, UInt16(clamping: port))
        case "hysteria":
            guard let settings = o["settings"] as? [String: Any],
                  let address = settings["address"] as? String,
                  let port = intFromAny(settings["port"])
            else { return nil }
            return (address, UInt16(clamping: port))
        default:
            return nil
        }
    }

    /// `trojan://` и плоский JSON: `settings.address` / `settings.port`; полный Xray-вид: `settings.servers[]`.
    private static func trojanProbeEndpoint(settings: [String: Any]?) -> (host: String, port: UInt16)? {
        guard let settings else { return nil }
        if let address = settings["address"] as? String,
           let port = intFromAny(settings["port"]),
           port > 0
        {
            return (address, UInt16(clamping: port))
        }
        if let servers = settings["servers"] as? [[String: Any]],
           let first = servers.first,
           let address = first["address"] as? String,
           let port = intFromAny(first["port"]),
           port > 0
        {
            return (address, UInt16(clamping: port))
        }
        return nil
    }

    private static func intFromAny(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let s = v as? String { return Int(s) }
        if let d = v as? Double { return Int(d) }
        return nil
    }
}
