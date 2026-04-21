import Foundation

/// Приводит outbound из JSON подписки к виду, ожидаемому Xray (LibXray): уже xray-совместимые объекты не трогаем; sing-box (`type`, `server`, `transport`, …) конвертируем.
enum OutboundJSONToXray: Sendable {
    static func proxyOutbound(from raw: [String: Any]) throws -> [String: Any] {
        let tag = ((raw["protocol"] as? String) ?? (raw["type"] as? String))?.lowercased() ?? ""

        if tag == "trojan" {
            if let flattened = flattenTrojanServersToFlatSettings(raw) {
                return withProxyTag(flattened)
            }
            if let settings = raw["settings"] as? [String: Any], settings["address"] is String {
                return withProxyTag(raw)
            }
            if raw["server"] is String {
                return try singBoxTrojanToXray(raw)
            }
        }

        if tag == "vless" || tag == "vmess" {
            if let normalized = normalizeVlessVmessSettings(raw) {
                return withProxyTag(normalized)
            }
        }

        // Остальные протоколы: если есть xray-стиль `protocol` + `settings`, передаём как есть.
        if raw["protocol"] != nil, raw["settings"] != nil {
            return withProxyTag(raw)
        }

        throw OutboundJSONToXrayError.unsupportedShape(tag: tag)
    }

    /// Панели (3x-ui, marzban) экспортируют vless/vmess с плоскими `settings.address/port/id` вместо
    /// канонического Xray `settings.vnext[0]`. LibXray понимает только vnext — нормализуем.
    private static func normalizeVlessVmessSettings(_ raw: [String: Any]) -> [String: Any]? {
        guard let settings = raw["settings"] as? [String: Any] else { return nil }

        // Already canonical — has vnext.
        if settings["vnext"] != nil { return raw }

        guard let address = settings["address"] as? String, !address.isEmpty,
              let port = intFromAny(settings["port"]), port > 0, port <= 65535
        else { return nil }

        let proto = ((raw["protocol"] as? String) ?? "").lowercased()

        var user: [String: Any] = [:]
        if let id = settings["id"] as? String { user["id"] = id }
        if proto == "vless" {
            user["encryption"] = (settings["encryption"] as? String) ?? "none"
            if let flow = settings["flow"] as? String, !flow.isEmpty { user["flow"] = flow }
        } else {
            // vmess: alterId
            user["alterId"] = settings["alterId"] ?? settings["aid"] ?? 0
            if let security = settings["security"] as? String { user["security"] = security }
        }

        var normalized = raw
        normalized["settings"] = [
            "vnext": [[
                "address": address,
                "port": port,
                "users": [user],
            ] as [String: Any]],
        ]
        return normalized
    }

    private static func withProxyTag(_ o: [String: Any]) -> [String: Any] {
        var x = o
        x["tag"] = "proxy"
        return x
    }

    /// Панели (Remnawave и др.) отдают Trojan как в документации Xray: `settings.servers: [{ address, port, password }]`.
    /// Приводим к плоскому `address` / `port` / `password`, как у `trojan://` → тот же вид, что и ``XrayTunnelOutboundFactory/trojanFromURI``.
    private static func flattenTrojanServersToFlatSettings(_ raw: [String: Any]) -> [String: Any]? {
        guard var settings = raw["settings"] as? [String: Any],
              settings["address"] == nil,
              let servers = settings["servers"] as? [[String: Any]],
              let first = servers.first,
              let address = first["address"] as? String,
              !address.isEmpty,
              let port = intFromAny(first["port"]),
              port > 0, port <= 65535,
              let password = first["password"] as? String
        else {
            return nil
        }
        settings = [
            "address": address,
            "port": port,
            "password": password,
        ]
        var o = raw
        o["settings"] = settings
        return o
    }

    // MARK: - sing-box Trojan → Xray

    private static func singBoxTrojanToXray(_ o: [String: Any]) throws -> [String: Any] {
        guard let server = o["server"] as? String, !server.isEmpty else {
            throw OutboundJSONToXrayError.missingField("server")
        }
        guard let port = intFromAny(o["server_port"]), port > 0, port <= 65535 else {
            throw OutboundJSONToXrayError.missingField("server_port")
        }
        guard let password = o["password"] as? String else {
            throw OutboundJSONToXrayError.missingField("password")
        }

        var streamSettings: [String: Any] = [
            "network": "raw",
        ]

        if let transport = o["transport"] as? [String: Any] {
            let tType = (transport["type"] as? String)?.lowercased() ?? ""
            switch tType {
            case "ws":
                let path = transport["path"] as? String ?? "/"
                let hostHeader = headerHost(from: transport) ?? server
                streamSettings["network"] = "ws"
                streamSettings["wsSettings"] = [
                    "path": path,
                    "headers": ["Host": hostHeader],
                ]
            case "grpc":
                let svc = (transport["service_name"] as? String) ?? (transport["serviceName"] as? String) ?? ""
                streamSettings["network"] = "grpc"
                streamSettings["grpcSettings"] = ["serviceName": svc]
            case "http":
                streamSettings["network"] = "http"
                let path = transport["path"] as? String ?? "/"
                let host = headerHost(from: transport) ?? server
                streamSettings["httpSettings"] = [
                    "path": path,
                    "host": [host],
                ]
            default:
                break
            }
        }

        applySingBoxTLS(o["tls"] as? [String: Any], server: server, streamSettings: &streamSettings)

        return [
            "tag": "proxy",
            "protocol": "trojan",
            "settings": [
                "address": server,
                "port": port,
                "password": password,
            ],
            "streamSettings": streamSettings,
        ]
    }

    private static func headerHost(from transport: [String: Any]) -> String? {
        guard let h = transport["headers"] else { return nil }
        if let dict = h as? [String: String] {
            return dict["Host"] ?? dict["host"]
        }
        if let dict = h as? [String: Any] {
            if let v = dict["Host"] as? String { return v }
            if let v = dict["host"] as? String { return v }
        }
        return nil
    }

    /// TLS в sing-box: `enabled`, `server_name`, `insecure`, `alpn`, …
    private static func applySingBoxTLS(_ tls: [String: Any]?, server: String, streamSettings: inout [String: Any]) {
        let net = (streamSettings["network"] as? String) ?? "raw"
        guard let tls, !tls.isEmpty else {
            if net == "ws" || net == "http" {
                streamSettings["security"] = "none"
            } else {
                streamSettings["security"] = "tls"
                streamSettings["tlsSettings"] = [
                    "serverName": server,
                    "allowInsecure": false,
                    "alpn": ["http/1.1", "h2"],
                ]
            }
            return
        }

        let enabled = tls["enabled"] as? Bool ?? true
        if !enabled {
            streamSettings["security"] = "none"
            return
        }

        let sni = (tls["server_name"] as? String) ?? (tls["serverName"] as? String) ?? server
        let insecure = tls["insecure"] as? Bool ?? false
        var ts: [String: Any] = [
            "serverName": sni,
            "allowInsecure": insecure,
        ]
        if let alpn = tls["alpn"] as? [String] {
            ts["alpn"] = alpn
        } else if net == "ws" {
            ts["alpn"] = ["http/1.1"]
        } else {
            ts["alpn"] = ["http/1.1", "h2"]
        }
        if let fp = tls["utls"] as? [String: Any], let f = fp["fingerprint"] as? String {
            ts["fingerprint"] = f
        }
        streamSettings["security"] = "tls"
        streamSettings["tlsSettings"] = ts
    }

    private static func intFromAny(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let s = v as? String { return Int(s) }
        if let d = v as? Double { return Int(d) }
        return nil
    }
}

enum OutboundJSONToXrayError: Error, Sendable {
    case unsupportedShape(tag: String)
    case missingField(String)
}
