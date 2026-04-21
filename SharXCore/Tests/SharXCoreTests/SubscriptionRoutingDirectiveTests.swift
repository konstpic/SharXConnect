import Foundation
@testable import SharXCore
import Testing

@Suite("Happ / Incy routing header and body links")
struct SubscriptionRoutingDirectiveTests {
    @Test("parse detects happ://routing/onadd/ base64")
    func parseHappOnAddLink() throws {
        let profile = RoutingProfile.newTemplate(name: "OnAddHeader")
        let b64 = try JSONEncoder().encode(profile).base64EncodedString()
        let raw = "happ://routing/onadd/\(b64)"
        let parsed = RoutingSubscriptionAnnouncementParser.parse(raw)
        #expect(parsed?.mode == .onadd)
        let decoded = try RoutingAnnounceDecoder.decodeProfile(base64Payload: parsed!.payload)
        #expect(decoded.name == "OnAddHeader")
    }

    @Test("parse detects schemeless ://routing/add/ link")
    func parseSchemelessAdd() throws {
        let profile = RoutingProfile.newTemplate(name: "AddOnly")
        let b64 = try JSONEncoder().encode(profile).base64EncodedString()
        let raw = "://routing/add/\(b64)"
        let parsed = RoutingSubscriptionAnnouncementParser.parse(raw)
        #expect(parsed?.mode == .add)
        let decoded = try RoutingAnnounceDecoder.decodeProfile(base64Payload: parsed!.payload)
        #expect(decoded.name == "AddOnly")
    }

    @Test("bare base64 in routing value uses onadd mode")
    func parseBareBase64IsOnAdd() throws {
        let profile = RoutingProfile.newTemplate(name: "Bare")
        let b64 = try JSONEncoder().encode(profile).base64EncodedString()
        let parsed = RoutingSubscriptionAnnouncementParser.parse(b64)
        #expect(parsed?.mode == .onadd)
        #expect(parsed?.payload == b64)
    }

    @Test("parseLastLink prefers last occurrence in file order")
    func parseLastLinkOrder() throws {
        let first = RoutingProfile.newTemplate(name: "First")
        let second = RoutingProfile.newTemplate(name: "Second")
        let b64First = try JSONEncoder().encode(first).base64EncodedString()
        let b64Second = try JSONEncoder().encode(second).base64EncodedString()
        let text = """
        vless://x@y:443#n
        incy://routing/onadd/\(b64First)
        happ://routing/add/\(b64Second)
        """
        let parsed = RoutingSubscriptionAnnouncementParser.parseLastLink(fromPlaintext: text)
        #expect(parsed?.mode == .add)
        let decoded = try RoutingAnnounceDecoder.decodeProfile(base64Payload: parsed!.payload)
        #expect(decoded.name == "Second")
    }

    @Test("JSON routing string value decodes via parser in extractor")
    func jsonStringRoutingLink() throws {
        let profile = RoutingProfile.newTemplate(name: "InJSON")
        let b64 = try JSONEncoder().encode(profile).base64EncodedString()
        let obj: [String: Any] = ["routing": "happ://routing/onadd/\(b64)"]
        let data = try JSONSerialization.data(withJSONObject: obj)
        let json = String(decoding: data, as: UTF8.self)
        let extracted = SubscriptionRoutingExtractor.extract(from: json)
        #expect(extracted?.name == "InJSON")
    }
}
