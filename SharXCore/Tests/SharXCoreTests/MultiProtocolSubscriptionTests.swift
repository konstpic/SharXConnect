import Foundation
@testable import SharXCore
import Testing

@Suite("Multi-protocol subscription and outbound")
struct MultiProtocolSubscriptionTests {
    /// Remnawave-подобный JSON: один outbound hysteria2 без потери полей (passthrough).
    private static let remnawaveHysteriaJSON = """
    {
      "remarks": "HY2 node",
      "outbounds": [
        {
          "tag": "proxy",
          "protocol": "hysteria",
          "settings": {
            "version": 2,
            "address": "hy.example.com",
            "port": 8443
          },
          "streamSettings": {
            "network": "hysteria",
            "security": "tls",
            "tlsSettings": {
              "serverName": "hy.example.com",
              "allowInsecure": false,
              "alpn": ["h3"]
            },
            "hysteriaSettings": {
              "version": 2,
              "auth": "test-auth"
            }
          }
        }
      ]
    }
    """

    @Test("JSON hysteria outbound becomes passthrough ProxyNode")
    func jsonHysteriaNode() throws {
        let data = Self.remnawaveHysteriaJSON.data(using: .utf8)!
        let json = try JSONSerialization.jsonObject(with: data)
        let nodes = try #require(SubscriptionJSONNodeBuilder.nodes(from: json))
        #expect(nodes.count == 1)
        #expect(nodes[0].kind == .hysteria2)
        #expect(nodes[0].rawLink.hasPrefix(PassthroughXrayOutbound.schemePrefix))
        let outbound = try PassthroughXrayOutbound.decode(nodes[0].rawLink)
        #expect((outbound["protocol"] as? String)?.lowercased() == "hysteria")
    }

    @Test("SubscriptionParser recognizes hy2 share link")
    func parseHy2Line() throws {
        let text = "hy2://secret@hy.example.com:8443/?insecure=0&sni=hy.example.com#TestHY2"
        let nodes = try SubscriptionParser.parse(plaintext: text)
        #expect(nodes.count == 1)
        #expect(nodes[0].kind == .hysteria2)
    }

    @Test("Hysteria2 ignores TLS fragment dialer (no extra freedom outbound)")
    func hy2SkipsFragment() throws {
        let text = "hy2://secret@hy.example.com:8443/?sni=hy.example.com#H"
        let nodes = try SubscriptionParser.parse(plaintext: text)
        let frag = TunnelTLSFragmentSettings(
            enabled: true,
            packets: "tlshello",
            lengthFrom: 100,
            lengthTo: 200,
            intervalFrom: 10,
            intervalTo: 20,
            maxSplitFrom: 1,
            maxSplitTo: 3,
            noiseEnabled: false,
            noisePacketFrom: 32,
            noisePacketTo: 128,
            noiseDelayFrom: 5,
            noiseDelayTo: 25
        )
        let data = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil, tlsFragment: frag)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let outbounds = try #require(root["outbounds"] as? [[String: Any]])
        #expect(outbounds.count == 3)
        #expect(outbounds.contains { ($0["tag"] as? String) == "proxy" })
        #expect(!outbounds.contains { ($0["tag"] as? String) == XrayConfigBuilder.fragmentDialerTag })
    }

    @Test("buildJSON hysteria2 from URI passes validator")
    func hy2ConfigValid() throws {
        let text = "hy2://p@example.com:443/?sni=example.com#x"
        let nodes = try SubscriptionParser.parse(plaintext: text)
        let data = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
    }

    /// Пароль со сложными символами; при необходимости срабатывает ручной разбор (если `URL` не подходит).
    @Test("Trojan with slash in password builds valid Xray config")
    func trojanSlashInPassword() throws {
        let line = "trojan://part1/part2@vpn.example.com:443?sni=vpn.example.com#T"
        let nodes = try SubscriptionParser.parse(plaintext: line)
        #expect(nodes.count == 1)
        #expect(nodes[0].kind == .trojan)
        let data = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let proxy = try #require((root["outbounds"] as? [[String: Any]])?.first { ($0["tag"] as? String) == "proxy" })
        let settings = try #require(proxy["settings"] as? [String: Any])
        #expect(settings["password"] as? String == "part1/part2")
        #expect(settings["address"] as? String == "vpn.example.com")
    }

    @Test("TCP probe host:port for Trojan without valid Foundation URL")
    func trojanProbeWithSlashPassword() {
        let line = "trojan://a/b@host.example:8443"
        let node = ProxyNode(name: "t", rawLink: line, kind: .trojan)
        let ep = ProxyTCPProbeEndpoint.resolve(node)
        #expect(ep?.0 == "host.example")
        #expect(ep?.1 == 8443)
    }

    /// sing-box JSON (`type`, `server`, `transport`) — раньше игнорировался из‑за отсутствия `protocol`.
    @Test("sing-box Trojan JSON converts to Xray passthrough")
    func singBoxTrojanJSON() throws {
        let jsonText = """
        {
          "remarks": "NL",
          "outbounds": [
            {
              "type": "trojan",
              "tag": "proxy",
              "server": "panel.konstpic.ru",
              "server_port": 10003,
              "password": "nnZBYRvRxto1k_powoVf1DBqkdmqGZ",
              "tls": { "enabled": false },
              "transport": { "type": "ws", "path": "/trojanws" }
            }
          ]
        }
        """
        let data = jsonText.data(using: .utf8)!
        let json = try JSONSerialization.jsonObject(with: data)
        let nodes = try #require(SubscriptionJSONNodeBuilder.nodes(from: json))
        #expect(nodes.count == 1)
        #expect(nodes[0].kind == .trojan)
        let cfg = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(cfg)
    }

    /// JSON подписка Remnawave: Trojan как в Xray — `settings.servers[]`, без плоского `address` (раньше ломали TCP-probe и passthrough-сравнение).
    @Test("Panel Trojan JSON with settings.servers flattens and probes")
    func panelTrojanJSONServersArray() throws {
        let jsonText = """
        {
          "remarks": "Trojan WS",
          "outbounds": [
            {
              "tag": "proxy",
              "protocol": "trojan",
              "settings": {
                "servers": [
                  {
                    "address": "panel.konstpic.ru",
                    "port": 10003,
                    "password": "nnZBYRvRxto1k_powoVf1DBqkdmqGZ"
                  }
                ]
              },
              "streamSettings": {
                "network": "ws",
                "wsSettings": { "path": "/trojanws", "headers": { "Host": "" } },
                "security": "none"
              }
            }
          ]
        }
        """
        let data = jsonText.data(using: .utf8)!
        let json = try JSONSerialization.jsonObject(with: data)
        let nodes = try #require(SubscriptionJSONNodeBuilder.nodes(from: json))
        #expect(nodes.count == 1)
        #expect(nodes[0].kind == .trojan)
        let outbound = try PassthroughXrayOutbound.decode(nodes[0].rawLink)
        let settings = try #require(outbound["settings"] as? [String: Any])
        #expect(settings["address"] as? String == "panel.konstpic.ru")
        #expect(settings["port"] as? Int == 10003)
        let ep = ProxyTCPProbeEndpoint.resolve(nodes[0])
        #expect(ep?.0 == "panel.konstpic.ru")
        #expect(ep?.1 == 10003)
        let cfg = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(cfg)
    }

    /// Реальная ссылка с панели: `type=ws`, `security=none`, длинный фрагмент с emoji.
    @Test("Panel Trojan WS security=none parses and builds config")
    func panelTrojanWSKonstpic() throws {
        let line =
            "trojan://nnZBYRvRxto1k_powoVf1DBqkdmqGZ@panel.konstpic.ru:10003?type=ws&path=%2Ftrojanws&security=none#%F0%9F%87%B3%F0%9F%87%B1%D0%9F%D1%80%D1%8F%D0%BC%D0%BE%D0%B9%20%D0%B4%D0%BE%D1%81%D1%82%D1%83%D0%BF%202"
        let nodes = try SubscriptionParser.parse(plaintext: line)
        #expect(nodes.count == 1)
        #expect(nodes[0].kind == .trojan)
        let data = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
        let ep = ProxyTCPProbeEndpoint.resolve(nodes[0])
        #expect(ep?.0 == "panel.konstpic.ru")
        #expect(ep?.1 == 10003)
    }

    /// Ровно те три ссылки, которые пользователь пытался вставить из буфера в
    /// 1.2-билде (`vless://…ws`, `trojan://…ws`, `vless://…grpc`), с длинным
    /// fragment'ом, содержащим emoji-флаг и кириллицу. Проверяем, что:
    /// 1. одиночный share-link парсится в ровно один узел ожидаемого типа;
    /// 2. все три ссылки, склеенные через перевод строки (как было в буфере),
    ///    дают три узла — именно так их увидит `SubscriptionRefreshService`,
    ///    когда отработает новая inline-ветка refresh для
    ///    «не-HTTP» `sourceURLString`.
    @Test("Clipboard paste: single and multi-link plaintext with emoji fragment")
    func clipboardPlaintextWithEmojiFragment() throws {
        let vlessWS =
            "vless://4618ca64-f0f7-4f09-b485-d583b0cb31e6@panel.konstpic.ru:10002?encryption=none&type=ws&path=%2Fvlessws&security=none#%F0%9F%87%B3%F0%9F%87%B1%D0%9F%D1%80%D1%8F%D0%BC%D0%BE%D0%B9%20%D0%B4%D0%BE%D1%81%D1%82%D1%83%D0%BF%201"
        let trojanWS =
            "trojan://nnZBYRvRxto1k_powoVf1DBqkdmqGZ@panel.konstpic.ru:10003?type=ws&path=%2Ftrojanws&security=none#%F0%9F%87%B3%F0%9F%87%B1%D0%9F%D1%80%D1%8F%D0%BC%D0%BE%D0%B9%20%D0%B4%D0%BE%D1%81%D1%82%D1%83%D0%BF%202"
        let vlessGRPC =
            "vless://4618ca64-f0f7-4f09-b485-d583b0cb31e6@fin.konstpic.ru:10012?encryption=none&type=grpc&serviceName=vlessgrpc&mode=gun&security=none#%F0%9F%87%AB%F0%9F%87%AE%D0%9F%D1%80%D1%8F%D0%BC%D0%BE%D0%B9%20%D0%B4%D0%BE%D1%81%D1%82%D1%83%D0%BF%206%20"

        let vlessWSNodes = try SubscriptionParser.parse(plaintext: vlessWS)
        #expect(vlessWSNodes.count == 1)
        #expect(vlessWSNodes[0].kind == .vless)

        let trojanWSNodes = try SubscriptionParser.parse(plaintext: trojanWS)
        #expect(trojanWSNodes.count == 1)
        #expect(trojanWSNodes[0].kind == .trojan)

        let vlessGRPCNodes = try SubscriptionParser.parse(plaintext: vlessGRPC)
        #expect(vlessGRPCNodes.count == 1)
        #expect(vlessGRPCNodes[0].kind == .vless)

        let joined = [vlessWS, trojanWS, vlessGRPC].joined(separator: "\n\n")
        let all = try SubscriptionParser.parse(plaintext: joined)
        #expect(all.count == 3)
        #expect(Set(all.map(\.kind)) == Set([.vless, .trojan]))

        // Каждая ссылка должна давать валидный Xray-конфиг через обычный pipeline —
        // inline-refresh использует тот же самый `XrayConfigBuilder.buildJSON`.
        for nodes in [vlessWSNodes, trojanWSNodes, vlessGRPCNodes, all] {
            let cfg = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil)
            try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(cfg)
        }
    }

    @Test("Trojan with space in password parses and validates")
    func trojanSpaceInPasswordManualParse() throws {
        let line = "trojan://sec ret@trojan.example.org:443?sni=trojan.example.org"
        let parsed = try TrojanShareURI.parse(line)
        #expect(parsed.password == "sec ret")
        #expect(parsed.host == "trojan.example.org")
        #expect(parsed.port == 443)
        let nodes = try SubscriptionParser.parse(plaintext: line)
        #expect(nodes.count == 1)
        let data = try XrayConfigBuilder.buildJSON(nodes: nodes, selectedIndex: 0, routingProfile: nil)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
    }
}
