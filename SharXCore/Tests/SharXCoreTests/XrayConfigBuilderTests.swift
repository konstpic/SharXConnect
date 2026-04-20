import Foundation
@testable import SharXCore
import Testing

@Suite("XrayConfigBuilder")
struct XrayConfigBuilderTests {
    private static let sampleVLESS = """
    vless://550e8400-e29b-41d4-a716-446655440000@vpn.example.com:443?encryption=none&security=tls&sni=vpn.example.com&type=tcp#Test
    """

    @Test("buildJSON produces single tun inbound and passes validator")
    func validConfig() throws {
        let node = ProxyNode(name: "Test", rawLink: Self.sampleVLESS, kind: .vless)
        let data = try XrayConfigBuilder.buildJSON(nodes: [node], selectedIndex: 0, routingProfile: nil)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)

        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let inbounds = try #require(root["inbounds"] as? [[String: Any]])
        #expect(inbounds.count == 1)
        #expect(inbounds[0]["tag"] as? String == "tun-in")
        #expect((inbounds[0]["protocol"] as? String)?.lowercased() == "tun")
        #expect(root["api"] == nil)
    }

    @Test("validator rejects top-level api")
    func rejectsAPIKey() throws {
        let node = ProxyNode(name: "Test", rawLink: Self.sampleVLESS, kind: .vless)
        var data = try XrayConfigBuilder.buildJSON(nodes: [node], selectedIndex: 0, routingProfile: nil)
        var root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        root["api"] = ["tag": "api", "services": ["HandlerService"]]
        data = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        #expect(throws: XrayConfigValidationError.self) {
            try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
        }
    }

    @Test("TLS fragment adds freedom dialer and sockopt on proxy")
    func tlsFragmentOutbounds() throws {
        let node = ProxyNode(name: "Test", rawLink: Self.sampleVLESS, kind: .vless)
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
        let data = try XrayConfigBuilder.buildJSON(nodes: [node], selectedIndex: 0, routingProfile: nil, tlsFragment: frag)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let outbounds = try #require(root["outbounds"] as? [[String: Any]])
        #expect(outbounds.count == 4)
        #expect(outbounds[0]["tag"] as? String == XrayConfigBuilder.fragmentDialerTag)
        #expect((outbounds[0]["protocol"] as? String)?.lowercased() == "freedom")
        let proxy = try #require(outbounds.first { ($0["tag"] as? String) == "proxy" })
        let stream = try #require(proxy["streamSettings"] as? [String: Any])
        let sock = try #require(stream["sockopt"] as? [String: Any])
        #expect(sock["dialerProxy"] as? String == XrayConfigBuilder.fragmentDialerTag)
    }

    @Test("TLS fragment with noise includes noises array on freedom outbound")
    func tlsFragmentNoise() throws {
        let node = ProxyNode(name: "Test", rawLink: Self.sampleVLESS, kind: .vless)
        let frag = TunnelTLSFragmentSettings(
            enabled: true,
            packets: "tlshello",
            lengthFrom: 100,
            lengthTo: 200,
            intervalFrom: 10,
            intervalTo: 20,
            maxSplitFrom: 1,
            maxSplitTo: 3,
            noiseEnabled: true,
            noisePacketFrom: 40,
            noisePacketTo: 80,
            noiseDelayFrom: 5,
            noiseDelayTo: 15
        )
        let data = try XrayConfigBuilder.buildJSON(nodes: [node], selectedIndex: 0, routingProfile: nil, tlsFragment: frag)
        try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let outbounds = try #require(root["outbounds"] as? [[String: Any]])
        let fragOutbound = try #require(outbounds.first { ($0["tag"] as? String) == XrayConfigBuilder.fragmentDialerTag })
        let settings = try #require(fragOutbound["settings"] as? [String: Any])
        let noises = try #require(settings["noises"] as? [[String: Any]])
        #expect(noises.count == 1)
        #expect((noises[0]["type"] as? String)?.lowercased() == "rand")
    }

    @Test("validator rejects extra socks inbound")
    func rejectsExtraInbound() throws {
        let node = ProxyNode(name: "Test", rawLink: Self.sampleVLESS, kind: .vless)
        var data = try XrayConfigBuilder.buildJSON(nodes: [node], selectedIndex: 0, routingProfile: nil)
        var root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let tun = try #require((root["inbounds"] as? [[String: Any]])?.first)
        root["inbounds"] = [
            tun,
            ["tag": "socks-in", "protocol": "socks", "listen": "127.0.0.1", "port": 1080, "settings": ["udp": true]],
        ]
        data = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        #expect(throws: XrayConfigValidationError.self) {
            try XrayGeneratedConfigValidator.validateSharXTunnelConfigJSON(data)
        }
    }
}
