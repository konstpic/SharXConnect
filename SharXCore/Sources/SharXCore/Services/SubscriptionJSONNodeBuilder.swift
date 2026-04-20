import Foundation

/// Узлы из JSON подписки (sing-box / xray): берём основной `outbounds` и сериализуем outbound целиком — поддерживаются все протоколы, которые умеет текущий Xray в LibXray.
enum SubscriptionJSONNodeBuilder: Sendable {
    private static let proxyProtocols: Set<String> = ["vless", "vmess", "trojan", "shadowsocks", "hysteria"]

    static func nodes(from json: Any) -> [ProxyNode]? {
        let configs: [[String: Any]]
        if let arr = json as? [Any] {
            let dicts = arr.compactMap { $0 as? [String: Any] }
            guard !dicts.isEmpty else { return nil }
            configs = dicts
        } else if let dict = json as? [String: Any] {
            configs = [dict]
        } else {
            return nil
        }
        var nodes: [ProxyNode] = []
        for (idx, cfg) in configs.enumerated() {
            guard let outbound = selectProxyOutbound(cfg) else { continue }
            let proto = outboundTag(outbound)
            guard let kind = supportedKind(for: proto) else { continue }
            let remark = (cfg["remarks"] as? String) ?? (cfg["remark"] as? String)
            let nameFromOutbound = (outbound["tag"] as? String).flatMap { $0 == "proxy" ? nil : $0 }
            let defaultName = remark?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? nameFromOutbound?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? "Server \(idx + 1)"
            do {
                let xrayOutbound = try OutboundJSONToXray.proxyOutbound(from: outbound)
                let link = try PassthroughXrayOutbound.encode(xrayOutbound)
                nodes.append(ProxyNode(name: defaultName, rawLink: link, kind: kind))
            } catch {
                continue
            }
        }
        return nodes.isEmpty ? nil : nodes
    }

    private static func supportedKind(for proto: String) -> ProxyKind? {
        let k = ProxyKind.fromXrayOutboundProtocol(proto)
        return k == .unknown ? nil : k
    }

    private static func outboundTag(_ o: [String: Any]) -> String {
        ((o["protocol"] as? String) ?? (o["type"] as? String))?.lowercased() ?? ""
    }

    private static func selectProxyOutbound(_ cfg: [String: Any]) -> [String: Any]? {
        guard let outbounds = cfg["outbounds"] as? [[String: Any]] else { return nil }
        if let tagged = outbounds.first(where: {
            ($0["tag"] as? String) == "proxy" && proxyProtocols.contains(outboundTag($0))
        }) {
            return tagged
        }
        return outbounds.first { proxyProtocols.contains(outboundTag($0)) }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
