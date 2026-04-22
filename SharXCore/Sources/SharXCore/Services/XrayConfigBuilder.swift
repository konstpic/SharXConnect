import Foundation

/// Builds xray-core JSON for TUN + proxy outbound (LibXray / `RunXrayFromJSON`).
public enum XrayConfigBuilder: Sendable {
    public static let fragmentDialerTag = "sharx-frag-dial"

    public static func buildJSON(
        nodes: [ProxyNode],
        selectedIndex: Int,
        routingProfile: RoutingProfile? = nil,
        tlsFragment: TunnelTLSFragmentSettings? = nil,
        logLevel: XrayLogLevelPreference = .default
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
        // только для узкой диагностики. При `loglevel: none` ядро само
        // подменяет тип лога на `LogType_None` (infra/conf/log.go), поэтому
        // путь к файлу передавать бессмысленно — просто не задаём его.
        var logSection: [String: Any] = ["loglevel": logLevel.rawValue]
        if logLevel.writesErrorLogFile, let errorURL = AppGroupPaths.xrayErrorLogURL {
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

    /// Формирует freedom-outbound для TLS/TCP фрагментации.
    ///
    /// Важный нюанс сериализации: xray-core (`infra/conf/common.go`,
    /// `Int32Range.UnmarshalJSON`) принимает `length` / `interval` /
    /// `maxSplit` / `delay` **только** как строку вида `"A-B"` или как
    /// целое число. Если отдать объект `{"from": A, "to": B}` — парсер
    /// возвращает `Invalid integer range…`, весь freedom-outbound не
    /// инициализируется, dialerProxy цепочка ломается и прокси-outbound
    /// не может установить соединение. Поэтому все диапазоны
    /// сериализуем именно строками.
    ///
    /// Поле `noises.applyTo` отсутствует в xray-core (это sing-box'овая
    /// опция); оставлять его нельзя — в строгих режимах
    /// (`disallowUnknownFields`) это тоже приводит к ошибке.
    private static func freedomFragmentOutbound(_ frag: TunnelTLSFragmentSettings) -> [String: Any] {
        let lengthFrom = max(1, min(frag.lengthFrom, frag.lengthTo))
        let lengthTo = max(lengthFrom, max(frag.lengthFrom, frag.lengthTo))
        let intervalFrom = max(0, min(frag.intervalFrom, frag.intervalTo))
        let intervalTo = max(intervalFrom, max(frag.intervalFrom, frag.intervalTo))
        let maxSplitFrom = max(1, min(frag.maxSplitFrom, frag.maxSplitTo))
        let maxSplitTo = max(maxSplitFrom, max(frag.maxSplitFrom, frag.maxSplitTo))

        var fragment: [String: Any] = [
            "length": rangeString(lengthFrom, lengthTo),
            "interval": rangeString(intervalFrom, intervalTo),
            "maxSplit": rangeString(maxSplitFrom, maxSplitTo),
        ]
        // Xray ветвится по `packets`: "tlshello" / "N-M" / "" (весь поток).
        // Пустое значение у нас никогда не приходит, но на всякий случай
        // отдаём поле только если строка непустая — иначе parser может
        // вернуть `PacketsFrom can't be 0` на ровном месте.
        let packets = frag.packets.trimmingCharacters(in: .whitespaces)
        if !packets.isEmpty {
            fragment["packets"] = packets
        }

        var settings: [String: Any] = [
            "fragment": fragment,
        ]
        if frag.noiseEnabled {
            let noiseFrom = max(1, min(frag.noisePacketFrom, frag.noisePacketTo))
            let noiseTo = max(noiseFrom, max(frag.noisePacketFrom, frag.noisePacketTo))
            let delayFrom = max(0, min(frag.noiseDelayFrom, frag.noiseDelayTo))
            let delayTo = max(delayFrom, max(frag.noiseDelayFrom, frag.noiseDelayTo))
            settings["noises"] = [
                [
                    "type": "rand",
                    "packet": rangeString(noiseFrom, noiseTo),
                    "delay": rangeString(delayFrom, delayTo),
                ],
            ]
        }
        return [
            "tag": Self.fragmentDialerTag,
            "protocol": "freedom",
            "settings": settings,
        ]
    }

    /// Возвращает `"A"` если `from == to` и `"A-B"` в противном случае —
    /// так xray-core принимает оба варианта через одну и ту же
    /// `Int32Range`. Одиночное число как строку парсер тоже понимает
    /// (внутри вызывается `strconv.Atoi`).
    private static func rangeString(_ from: Int, _ to: Int) -> String {
        from == to ? "\(from)" : "\(from)-\(to)"
    }
}

public enum XrayConfigError: Error, Sendable {
    case invalidSelection
    case unsupportedProtocol(ProxyKind)
    case malformedLink
}
