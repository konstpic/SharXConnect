import Foundation

/// Собирает outbound с тегом `proxy` для `XrayConfigBuilder`: passthrough JSON, `vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://` / `hysteria2://`.
enum XrayTunnelOutboundFactory: Sendable {
    static func makeProxyOutbound(node: ProxyNode, dialThroughFragment: Bool) throws -> [String: Any] {
        if node.rawLink.hasPrefix(PassthroughXrayOutbound.schemePrefix) {
            var outbound = try PassthroughXrayOutbound.decode(node.rawLink)
            applyDialerProxy(to: &outbound, dialThroughFragment: dialThroughFragment)
            return outbound
        }
        let outbound: [String: Any]
        switch node.kind {
        case .vless:
            outbound = try vlessFromURI(node.rawLink, dialThroughFragment: dialThroughFragment)
        case .vmess:
            outbound = try vmessFromURI(node.rawLink, dialThroughFragment: dialThroughFragment)
        case .trojan:
            outbound = try trojanFromURI(node.rawLink, dialThroughFragment: dialThroughFragment)
        case .shadowsocks:
            outbound = try shadowsocksFromURI(node.rawLink)
        case .hysteria2:
            outbound = try hysteria2FromURI(node.rawLink)
        case .unknown:
            throw XrayConfigError.unsupportedProtocol(.unknown)
        }
        return outbound
    }

    /// TLS-фрагментация — только для TCP-подобных транспортов; QUIC/Hysteria не трогаем.
    static func shouldOfferFragmentDialer(for node: ProxyNode) -> Bool {
        if node.kind == .hysteria2 { return false }
        if node.rawLink.hasPrefix(PassthroughXrayOutbound.schemePrefix),
           let o = try? PassthroughXrayOutbound.decode(node.rawLink),
           let ss = o["streamSettings"] as? [String: Any],
           (ss["network"] as? String)?.lowercased() == "hysteria"
        {
            return false
        }
        return true
    }

    private static func applyDialerProxy(to outbound: inout [String: Any], dialThroughFragment: Bool) {
        guard dialThroughFragment else { return }
        var stream = outbound["streamSettings"] as? [String: Any] ?? [:]
        let net = (stream["network"] as? String)?.lowercased() ?? "tcp"
        if net == "hysteria" { return }
        var sockopt = stream["sockopt"] as? [String: Any] ?? [:]
        sockopt["dialerProxy"] = XrayConfigBuilder.fragmentDialerTag
        // Авторы freedom-фрагментатора в XTLS/Xray-core #2021 явно требуют
        // включать `tcpNoDelay`: без него Nagle-алгоритм ядра склеивает
        // исходящие фрагменты обратно в один сегмент и вся затея с
        // обходом DPI теряет смысл. При `dialerProxy` это особенно
        // критично — иначе получается «прокси включён, но трафик идёт
        // как будто фрагментации нет», DPI блокирует SNI на первом же
        // хэндшейке и соединение рвётся.
        sockopt["tcpNoDelay"] = true
        stream["sockopt"] = sockopt
        outbound["streamSettings"] = stream
    }

    // MARK: - VLESS

    private static func vlessFromURI(_ rawLink: String, dialThroughFragment: Bool) throws -> [String: Any] {
        guard let url = URL(string: rawLink),
              let host = url.host
        else {
            throw XrayConfigError.malformedLink
        }
        let port = url.port ?? 443
        let uuid = url.user ?? ""
        var query: [String: String] = [:]
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .forEach { query[$0.name.lowercased()] = $0.value }

        let security = query["security"] ?? "none"
        let sni = query["sni"] ?? host
        let fp = query["fp"] ?? "chrome"
        let network = (query["type"] ?? "tcp").lowercased()

        let streamSettings = streamSettingsForCommonTransports(
            network: network,
            security: security,
            sni: sni,
            fp: fp,
            host: host,
            query: query,
            dialThroughFragment: dialThroughFragment
        )

        var user: [String: Any] = [
            "id": uuid,
            "encryption": "none",
        ]
        if let flow = query["flow"], !flow.isEmpty {
            user["flow"] = flow
        }

        return [
            "tag": "proxy",
            "protocol": "vless",
            "settings": [
                "vnext": [
                    [
                        "address": host,
                        "port": port,
                        "users": [user],
                    ],
                ],
            ],
            "streamSettings": streamSettings,
        ]
    }

    // MARK: - VMess

    private static func vmessFromURI(_ rawLink: String, dialThroughFragment: Bool) throws -> [String: Any] {
        guard rawLink.lowercased().hasPrefix("vmess://") else {
            throw XrayConfigError.malformedLink
        }
        let b64 = String(rawLink.dropFirst("vmess://".count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: padBase64(b64), options: [.ignoreUnknownCharacters]),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw XrayConfigError.malformedLink
        }

        let address = jsonString(obj, "add") ?? ""
        guard !address.isEmpty,
              let port = intFromJson(obj["port"]),
              let id = jsonString(obj, "id"), !id.isEmpty
        else {
            throw XrayConfigError.malformedLink
        }

        let security = jsonString(obj, "scy") ?? "auto"
        let net = (jsonString(obj, "net") ?? "tcp").lowercased()
        let tls = (jsonString(obj, "tls") ?? "").lowercased()
        let host = jsonString(obj, "host") ?? ""
        let path = jsonString(obj, "path") ?? "/"
        let sni = jsonString(obj, "sni") ?? address
        let fp = jsonString(obj, "fp") ?? "chrome"

        let securityMode: String
        if tls == "tls" || tls == "true" || tls == "1" {
            securityMode = "tls"
        } else {
            securityMode = "none"
        }

        var q: [String: String] = [:]
        q["type"] = net
        if securityMode == "tls" {
            q["security"] = "tls"
            q["sni"] = sni
            q["fp"] = fp
        }
        if net == "ws" {
            q["path"] = path
            q["host"] = host.isEmpty ? sni : host
        }
        if net == "grpc" {
            q["servicename"] = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        if net == "xhttp" {
            q["path"] = path
            q["host"] = host.isEmpty ? sni : host
            if let mode = jsonString(obj, "mode"), !mode.isEmpty {
                q["mode"] = mode
            }
        }

        let streamSettings = streamSettingsForCommonTransports(
            network: mapVmessNetToXray(net),
            security: securityMode,
            sni: sni,
            fp: fp,
            host: address,
            query: q,
            dialThroughFragment: dialThroughFragment
        )

        return [
            "tag": "proxy",
            "protocol": "vmess",
            "settings": [
                "address": address,
                "port": port,
                "id": id,
                "security": security,
            ],
            "streamSettings": streamSettings,
        ]
    }

    private static func mapVmessNetToXray(_ net: String) -> String {
        switch net.lowercased() {
        case "tcp": return "raw"
        case "h2", "http": return "http"
        default: return net.lowercased()
        }
    }

    // MARK: - Trojan

    private static func trojanFromURI(_ rawLink: String, dialThroughFragment: Bool) throws -> [String: Any] {
        let parsed = try TrojanShareURI.parse(rawLink)
        let security = parsed.query["security"] ?? "tls"
        let sni = parsed.query["sni"] ?? parsed.host
        let fp = parsed.query["fp"] ?? "chrome"
        let network = (parsed.query["type"] ?? "tcp").lowercased()

        let streamSettings = streamSettingsForCommonTransports(
            network: network,
            security: security,
            sni: sni,
            fp: fp,
            host: parsed.host,
            query: parsed.query,
            dialThroughFragment: dialThroughFragment
        )

        return [
            "tag": "proxy",
            "protocol": "trojan",
            "settings": [
                "address": parsed.host,
                "port": parsed.port,
                "password": parsed.password,
            ],
            "streamSettings": streamSettings,
        ]
    }

    // MARK: - Shadowsocks

    private static func shadowsocksFromURI(_ rawLink: String) throws -> [String: Any] {
        let parsed = try ShadowsocksURI.parse(rawLink)
        return [
            "tag": "proxy",
            "protocol": "shadowsocks",
            "settings": [
                "address": parsed.host,
                "port": parsed.port,
                "method": parsed.method,
                "password": parsed.password,
            ],
        ]
    }

    // MARK: - Hysteria2 (hy2 / hysteria2 URI)

    private static func hysteria2FromURI(_ rawLink: String) throws -> [String: Any] {
        let lower = rawLink.lowercased()
        guard lower.hasPrefix("hy2://") || lower.hasPrefix("hysteria2://") else {
            throw XrayConfigError.malformedLink
        }
        let normalized: String
        if lower.hasPrefix("hysteria2://") {
            normalized = "hy2://" + rawLink.dropFirst("hysteria2://".count)
        } else {
            normalized = rawLink
        }
        guard let comps = URLComponents(string: normalized), let host = comps.host else {
            throw XrayConfigError.malformedLink
        }
        let port = comps.port ?? 443
        let auth = comps.user?.removingPercentEncoding ?? ""

        var query: [String: String] = [:]
        comps.queryItems?.forEach { query[$0.name.lowercased()] = $0.value }

        let sni = query["sni"] ?? query["peer"] ?? host
        let insecure = ["1", "true", "yes"].contains((query["insecure"] ?? "").lowercased())

        let tlsSettings: [String: Any] = [
            "serverName": sni,
            "allowInsecure": insecure,
            "alpn": alpnList(from: query["alpn"]),
        ]

        let hysteriaSettings: [String: Any] = [
            "version": 2,
            "auth": auth,
        ]

        let streamSettings: [String: Any] = [
            "network": "hysteria",
            "security": "tls",
            "tlsSettings": tlsSettings,
            "hysteriaSettings": hysteriaSettings,
        ]

        return [
            "tag": "proxy",
            "protocol": "hysteria",
            "settings": [
                "version": 2,
                "address": host,
                "port": port,
            ],
            "streamSettings": streamSettings,
        ]
    }

    private static func alpnList(from raw: String?) -> [String] {
        guard let raw, !raw.isEmpty else { return ["h3"] }
        return raw.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    // MARK: - Shared stream settings (TLS / REALITY / WS / gRPC / xhttp)

    private static func streamSettingsForCommonTransports(
        network: String,
        security: String,
        sni: String,
        fp: String,
        host: String,
        query: [String: String],
        dialThroughFragment: Bool
    ) -> [String: Any] {
        let net = network.lowercased()
        var streamSettings: [String: Any] = [
            "network": net == "tcp" ? "raw" : net,
        ]

        let sec = security.lowercased()
        if sec == "tls" {
            streamSettings["security"] = "tls"
            streamSettings["tlsSettings"] = [
                "serverName": sni,
                "fingerprint": fp,
                "alpn": ["h2", "http/1.1"],
            ]
        } else if sec == "reality" {
            let pbk = query["pbk"] ?? ""
            let sid = query["sid"] ?? ""
            streamSettings["security"] = "reality"
            streamSettings["realitySettings"] = [
                "show": false,
                "fingerprint": fp,
                "serverName": sni,
                "publicKey": pbk,
                "shortId": sid,
                "spiderX": query["spx"] ?? "/",
            ]
        } else {
            streamSettings["security"] = "none"
        }

        if net == "ws" {
            let path = query["path"] ?? "/"
            let wsHost = query["host"] ?? sni
            streamSettings["wsSettings"] = [
                "path": path,
                "headers": ["Host": wsHost],
            ]
        }

        if net == "grpc" {
            streamSettings["grpcSettings"] = [
                "serviceName": query["servicename"] ?? "",
            ]
        }

        if net == "xhttp" {
            var xs: [String: Any] = [
                "path": query["path"] ?? "/",
                "host": query["host"] ?? sni,
            ]
            if let mode = query["mode"], !mode.isEmpty {
                xs["mode"] = mode
            }
            if let extra = query["extra"], !extra.isEmpty,
               let decoded = extra.removingPercentEncoding,
               let data = decoded.data(using: .utf8),
               let extraObj = try? JSONSerialization.jsonObject(with: data)
            {
                xs["extra"] = extraObj
            }
            streamSettings["xhttpSettings"] = xs
        }

        if net == "http" {
            streamSettings["httpSettings"] = [
                "path": query["path"] ?? "/",
                "host": [query["host"] ?? sni],
            ]
        }

        if dialThroughFragment {
            // См. комментарий к `applyDialerProxy` — `tcpNoDelay: true`
            // критичен, иначе ядро Linux/Darwin склеит фрагменты и DPI
            // снова увидит целый ClientHello.
            streamSettings["sockopt"] = [
                "dialerProxy": XrayConfigBuilder.fragmentDialerTag,
                "tcpNoDelay": true,
            ]
        }

        return streamSettings
    }

    private static func padBase64(_ s: String) -> String {
        let m = s.count % 4
        if m == 0 { return s }
        return s + String(repeating: "=", count: 4 - m)
    }

    private static func jsonString(_ d: [String: Any], _ key: String) -> String? {
        if let s = d[key] as? String { return s }
        if let i = d[key] as? Int { return String(i) }
        if let dbl = d[key] as? Double { return String(Int(dbl)) }
        return nil
    }

    private static func intFromJson(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let s = v as? String { return Int(s) }
        if let d = v as? Double { return Int(d) }
        return nil
    }
}

// MARK: - Shadowsocks URI

private enum ShadowsocksURI: Sendable {
    struct Parsed: Sendable {
        let method: String
        let password: String
        let host: String
        let port: Int
    }

    static func parse(_ rawLink: String) throws -> Parsed {
        guard let url = URL(string: rawLink) else {
            throw XrayConfigError.malformedLink
        }
        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == "ss" else {
            throw XrayConfigError.malformedLink
        }

        if let host = url.host, let userPart = url.user {
            guard let decodedData = Data(base64Encoded: padBase64(userPart)),
                  let decoded = String(data: decodedData, encoding: .utf8)
            else {
                throw XrayConfigError.malformedLink
            }
            let methodPassword = decoded.split(separator: ":", maxSplits: 1)
            guard methodPassword.count == 2 else { throw XrayConfigError.malformedLink }
            let port = url.port ?? 8388
            return Parsed(
                method: String(methodPassword[0]),
                password: String(methodPassword[1]),
                host: host,
                port: port
            )
        }

        let remainder = rawLink.dropFirst("ss://".count).split(separator: "#", maxSplits: 1).first.map(String.init) ?? ""
        let main = remainder.split(separator: "?").first.map(String.init) ?? remainder
        guard let data = Data(base64Encoded: padBase64(main.trimmingCharacters(in: .whitespaces)), options: [.ignoreUnknownCharacters]),
              let decoded = String(data: data, encoding: .utf8)
        else {
            throw XrayConfigError.malformedLink
        }

        if let atRange = decoded.range(of: "@", options: .backwards) {
            let mp = String(decoded[..<atRange.lowerBound])
            let hostPort = String(decoded[atRange.upperBound...])
            let methodPassword = mp.split(separator: ":", maxSplits: 1)
            guard methodPassword.count == 2 else { throw XrayConfigError.malformedLink }
            let hp = hostPort.split(separator: ":")
            guard hp.count >= 2, let port = Int(hp.last!) else { throw XrayConfigError.malformedLink }
            let h = hp.dropLast().joined(separator: ":").trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            return Parsed(
                method: String(methodPassword[0]),
                password: String(methodPassword[1]),
                host: h,
                port: port
            )
        }

        throw XrayConfigError.malformedLink
    }

    private static func padBase64(_ s: String) -> String {
        let m = s.count % 4
        if m == 0 { return s }
        return s + String(repeating: "=", count: 4 - m)
    }
}
