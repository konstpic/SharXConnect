import Foundation
@testable import SharXCore
import Testing

@Suite("Subscription body directives")
struct SubscriptionBodyDirectivesTests {
    @Test("known keys include hide-source-url so the fetcher captures it from HTTP headers")
    func knownKeysIncludeHideSourceURL() {
        #expect(SubscriptionBodyDirectives.knownKeys.contains("hide-source-url"))
    }

    @Test("parseBool maps documented true tokens to true")
    func parseBoolTrueTokens() {
        for token in ["true", "True", "1", "yes", "on", "  TRUE  "] {
            #expect(SubscriptionBodyDirectives.parseBool(token) == true, "token \(token)")
        }
    }

    @Test("parseBool maps any other non-empty value to false (Happ semantics)")
    func parseBoolFalseTokens() {
        for token in ["false", "0", "no", "off", "disabled"] {
            #expect(SubscriptionBodyDirectives.parseBool(token) == false, "token \(token)")
        }
    }

    @Test("parseBool returns nil for nil/empty/whitespace input (directive absent)")
    func parseBoolAbsent() {
        #expect(SubscriptionBodyDirectives.parseBool(nil) == nil)
        #expect(SubscriptionBodyDirectives.parseBool("") == nil)
        #expect(SubscriptionBodyDirectives.parseBool("   ") == nil)
    }

    @Test("parse captures leading #hide-source-url directive and stops at the first share link")
    func parseLeadingHideDirective() {
        let body = """
        #profile-title: My VPN
        #hide-source-url: true
        vless://uuid@example.com:443?type=tcp#node1
        #announce: this-should-be-ignored-after-body-starts
        """
        let dict = SubscriptionBodyDirectives.parse(from: body)
        #expect(dict["profile-title"] == "My VPN")
        #expect(dict["hide-source-url"] == "true")
        // We only scan the leading directive block; anything after the first non-# line is ignored.
        #expect(dict["announce"] == nil)
    }

    @Test("parse accepts space-separated form without colon")
    func parseSpaceSeparated() {
        let body = """
        #hide-source-url true
        vless://uuid@example.com:443#n
        """
        let dict = SubscriptionBodyDirectives.parse(from: body)
        #expect(dict["hide-source-url"] == "true")
    }

    @Test("decodeMaybeBase64 decodes base64: prefixed values and passes through plain strings")
    func decodeMaybeBase64Roundtrip() {
        let encoded = Data("Hello".utf8).base64EncodedString()
        #expect(SubscriptionBodyDirectives.decodeMaybeBase64("base64:\(encoded)") == "Hello")
        #expect(SubscriptionBodyDirectives.decodeMaybeBase64("Plain text") == "Plain text")
        #expect(SubscriptionBodyDirectives.decodeMaybeBase64(nil) == nil)
    }

    @Test("routingAnnouncePayloadString strips optional base64: prefix for routing directives")
    func routingAnnouncePayloadString() {
        let raw = Data("{}".utf8).base64EncodedString()
        #expect(SubscriptionBodyDirectives.routingAnnouncePayloadString("  base64:  \(raw)  ") == raw)
        #expect(SubscriptionBodyDirectives.routingAnnouncePayloadString(raw) == raw)
        #expect(SubscriptionBodyDirectives.routingAnnouncePayloadString("   ") == nil)
    }

    @Test("known keys include routing for HTTP header extraction")
    func knownKeysIncludeRouting() {
        #expect(SubscriptionBodyDirectives.knownKeys.contains("routing"))
    }
}
