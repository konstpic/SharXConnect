import Foundation
import Testing

@testable import SharXCore

@Suite("CountryFlagResolver")
struct CountryFlagResolverTests {
    @Test("Existing emoji flag in the string is returned as-is")
    func existingEmojiFlag() {
        #expect(CountryFlagResolver.resolve(from: "🇩🇪 Germany · Frankfurt") == "🇩🇪")
        #expect(CountryFlagResolver.resolve(from: "prefix 🇯🇵 suffix") == "🇯🇵")
    }

    @Test("ISO-3166-1 alpha-2 code is detected at the start / in brackets / between delimiters")
    func isoCodeExtraction() {
        #expect(CountryFlagResolver.resolve(from: "DE-Berlin-01") == "🇩🇪")
        #expect(CountryFlagResolver.resolve(from: "[NL] Premium") == "🇳🇱")
        #expect(CountryFlagResolver.resolve(from: "Frankfurt-DE-1") == "🇩🇪")
        // Conservative filter: two-letter tokens are matched only against the
        // curated `knownISOCodes` set, so random three-letter / long prefixes
        // (XY-…) are rejected.
        #expect(CountryFlagResolver.resolve(from: "XY-Service Desk") == nil)
    }

    @Test("Country name and city name lookups (English + Russian)")
    func nameLookups() {
        #expect(CountryFlagResolver.resolve(from: "Russia 1") == "🇷🇺")
        #expect(CountryFlagResolver.resolve(from: "Россия · Москва") == "🇷🇺")
        #expect(CountryFlagResolver.resolve(from: "Netherlands Amsterdam") == "🇳🇱")
        #expect(CountryFlagResolver.resolve(from: "Амстердам #3") == "🇳🇱")
        #expect(CountryFlagResolver.resolve(from: "Tokyo Premium") == "🇯🇵")
    }

    @Test("Empty / unrecognized name returns nil (caller falls back to status glyph)")
    func nilForUnrecognized() {
        #expect(CountryFlagResolver.resolve(from: nil) == nil)
        #expect(CountryFlagResolver.resolve(from: "") == nil)
        #expect(CountryFlagResolver.resolve(from: "   ") == nil)
        // Plain `nodeXXX` — no ISO code or country name anywhere.
        #expect(CountryFlagResolver.resolve(from: "node-12345") == nil)
    }
}
