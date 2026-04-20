import Foundation

/// Builds xray-core JSON for TUN + proxy outbound (LibXray / `RunXrayFromJSON`).
public enum XrayConfigBuilder: Sendable {
    public static let fragmentDialerTag = "sharx-frag-dial"

    public static func buildJSON(
        nodes: [ProxyNode],
        selectedIndex: Int,
        routingProfile: RoutingProfile? = nil,
        tlsFragment: TunnelTLSFragmentSettings? = nil
    ) throws -> Data {
        guard selectedIndex >= 0, selectedIndex < nodes.count else {
            throw XrayConfigError.invalidSelection
        }
        let node = nodes[selectedIndex]
        let useFragment = (tlsFragment?.enabled == true) && XrayTunnelOutboundFactory.shouldOfferFragmentDialer(for: node)
        var outbounds: [[String: Any]] = []
        if useFragment, let frag = tlsFragment {
            outbounds.append(freedomFragmentOutbound(frag))
        }
        outbounds.append(try XrayTunnelOutboundFactory.makeProxyOutbound(node: node, dialThroughFragment: useFragment))
        outbounds.append(contentsOf: [
            [
                "tag": "direct",
                "protocol": "freedom",
                "settings": [:],
            ],
            [
                "tag": "block",
                "protocol": "blackhole",
                "settings": [:],
            ],
        ])
        let dns = buildDNSConfig(routingProfile)
        let (domainStrategy, rules) = buildRoutingBlock(routingProfile)
        // Пишем stderr-журнал ядра в файл в App Group, чтобы основное
        // приложение могло отобразить последние записи в разделе «Логи и
        // статистика». access-лог намеренно оставляем `"none"` — при
        // обычной работе туннеля он разрастается быстрее всего и полезен
        // только для узкой диагностики.
        var logSection: [String: Any] = ["loglevel": "warning"]
        if let errorURL = AppGroupPaths.xrayErrorLogURL {
            logSection["error"] = errorURL.path
        }
        logSection["access"] = "none"

        var json: [String: Any] = [
            "log": logSection,
            "dns": dns,
            "inbounds": [
                [
                    "tag": "tun-in",
                    "protocol": "tun",
                    // Минимальные settings: интерфейс уже сконфигурирован NEPacketTunnelNetworkSettings (IP/MTU/routes),
                    // fd передаётся через LibXraySetTunFd + env. Лишние поля заставляют sing-tun дёргать ioctl поверх
                    // уже настроенного utun, что даёт EPERM в песочнице extension.
                    "settings": [
                        "stack": "gvisor",
                    ],
                ],
            ],
            "outbounds": outbounds,
            "routing": [
                "domainStrategy": domainStrategy,
                "rules": rules,
            ],
        ]
        if let p = routingProfile, p.fakeDNS {
            json["fakedns"] = [
                ["ipPool": "198.18.0.0/15", "poolSize": 65535],
            ]
        }
        if let geo = geoAssetPathsIfPresent(routingProfile: routingProfile) {
            for (k, v) in geo {
                json[k] = v
            }
        }
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
        return data
    }

    private static func geoAssetPathsIfPresent(routingProfile: RoutingProfile?) -> [String: String]? {
        guard let p = routingProfile, p.useChunkFiles else { return nil }
        guard let base = AppGroupPaths.geoDataDirectoryURL else { return nil }
        var out: [String: String] = [:]
        let geoip = base.appendingPathComponent("geoip.dat", isDirectory: false)
        let geosite = base.appendingPathComponent("geosite.dat", isDirectory: false)
        if FileManager.default.fileExists(atPath: geoip.path) {
            out["geoip"] = geoip.path
        }
        if FileManager.default.fileExists(atPath: geosite.path) {
            out["geosite"] = geosite.path
        }
        return out.isEmpty ? nil : out
    }

    private static func buildDNSConfig(_ routing: RoutingProfile?) -> [String: Any] {
        guard let r = routing else {
            return ["servers": ["1.1.1.1", "8.8.8.8"]]
        }
        var servers: [Any] = []
        if let s = makeDNSServer(remote: true, profile: r) { servers.append(s) }
        if let s = makeDNSServer(remote: false, profile: r) { servers.append(s) }
        if r.fakeDNS {
            servers.insert(["address": "fakedns"], at: 0)
        }
        if servers.isEmpty {
            servers = ["1.1.1.1", "8.8.8.8"]
        }
        var dns: [String: Any] = ["servers": servers]
        if !r.dnsHosts.isEmpty {
            dns["hosts"] = r.dnsHosts
        }
        return dns
    }

    private static func makeDNSServer(remote: Bool, profile r: RoutingProfile) -> Any? {
        let type = remote ? r.remoteDNSType : r.domesticDNSType
        let domain = remote ? r.remoteDNSDomain : r.domesticDNSDomain
        let ip = remote ? r.remoteDNSIP : r.domesticDNSIP
        let t = type.uppercased()
        if t == "DOH" {
            let address: String?
            if domain.lowercased().hasPrefix("http") {
                address = domain
            } else if !ip.isEmpty {
                address = "https://\(ip)/dns-query"
            } else {
                address = nil
            }
            guard let addr = address else { return nil }
            return ["address": addr]
        }
        if !ip.isEmpty {
            return ip
        }
        return nil
    }

    private static func buildRoutingBlock(_ routing: RoutingProfile?) -> (String, [[String: Any]]) {
        guard let p = routing else {
            return ("AsIs", [["type": "field", "network": "tcp,udp", "outboundTag": "proxy"]])
        }
        let domainStrategy = p.domainStrategy.isEmpty ? "IPIfNonMatch" : p.domainStrategy
        var rules: [[String: Any]] = []

        func appendField(sites: [String], ips: [String], tag: String) {
            let domains = normalizedDomainList(sites)
            let ipList = normalizedIPList(ips)
            if !domains.isEmpty {
                rules.append(["type": "field", "domain": domains, "outboundTag": tag])
            }
            if !ipList.isEmpty {
                rules.append(["type": "field", "ip": ipList, "outboundTag": tag])
            }
        }

        // Порядок block → proxy → direct (Happ: block-proxy-direct).
        appendField(sites: p.blockSites, ips: p.blockIP, tag: "block")
        appendField(sites: p.proxySites, ips: p.proxyIP, tag: "proxy")
        appendField(sites: p.directSites, ips: p.directIP, tag: "direct")

        let hasExplicitRules = !p.blockSites.isEmpty || !p.blockIP.isEmpty
            || !p.proxySites.isEmpty || !p.proxyIP.isEmpty
            || !p.directSites.isEmpty || !p.directIP.isEmpty
        // Если профиль включён, но списки правил пустые, безопаснее не обходить туннель.
        let fallback = (p.globalProxy || !hasExplicitRules) ? "proxy" : "direct"
        rules.append(["type": "field", "network": "tcp,udp", "outboundTag": fallback])
        return (domainStrategy, rules)
    }

    private static func normalizedDomainList(_ items: [String]) -> [String] {
        items.compactMap { normalizedDomainMatcher($0) }
    }

    private static func normalizedDomainMatcher(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        let lower = t.lowercased()
        if lower.hasPrefix("full:") || lower.hasPrefix("domain:") || lower.hasPrefix("regexp:")
            || lower.hasPrefix("geosite:")
        {
            return t
        }
        return "domain:\(t)"
    }

    private static func normalizedIPList(_ items: [String]) -> [String] {
        items.map { normalizedIPRuleEntry($0) }.filter { !$0.isEmpty }
    }

    private static func normalizedIPRuleEntry(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.lowercased().hasPrefix("geoip:") {
            return t
        }
        return t
    }

    private static func freedomFragmentOutbound(_ frag: TunnelTLSFragmentSettings) -> [String: Any] {
        let fragment: [String: Any] = [
            "packets": frag.packets,
            "length": [
                "from": frag.lengthFrom,
                "to": frag.lengthTo,
            ],
            "interval": [
                "from": frag.intervalFrom,
                "to": frag.intervalTo,
            ],
            "maxSplit": [
                "from": min(frag.maxSplitFrom, frag.maxSplitTo),
                "to": max(frag.maxSplitFrom, frag.maxSplitTo),
            ],
        ]
        var settings: [String: Any] = [
            "fragment": fragment,
        ]
        if frag.noiseEnabled {
            settings["noises"] = [
                [
                    "type": "rand",
                    "packet": "\(min(frag.noisePacketFrom, frag.noisePacketTo))-\(max(frag.noisePacketFrom, frag.noisePacketTo))",
                    "delay": [
                        "from": min(frag.noiseDelayFrom, frag.noiseDelayTo),
                        "to": max(frag.noiseDelayFrom, frag.noiseDelayTo),
                    ],
                    "applyTo": "ip",
                ],
            ]
        }
        return [
            "tag": Self.fragmentDialerTag,
            "protocol": "freedom",
            "settings": settings,
        ]
    }
}

public enum XrayConfigError: Error, Sendable {
    case invalidSelection
    case unsupportedProtocol(ProxyKind)
    case malformedLink
}
