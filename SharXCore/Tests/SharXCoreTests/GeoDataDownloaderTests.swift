import Foundation
import Testing

@testable import SharXCore

@Suite("GeoDataDownloader")
struct GeoDataDownloaderTests {
    @Test("isNewerThan treats empty strings as: empty new = not newer, empty old = newer")
    func emptyNewOrOldHandling() {
        #expect(GeoDataDownloader.isNewerThan("", than: "123") == false)
        #expect(GeoDataDownloader.isNewerThan("123", than: "") == true)
        #expect(GeoDataDownloader.isNewerThan("", than: "") == false)
    }

    @Test("isNewerThan compares numeric unix timestamps by value")
    func numericTimestamps() {
        #expect(GeoDataDownloader.isNewerThan("1712345679", than: "1712345678") == true)
        #expect(GeoDataDownloader.isNewerThan("1712345678", than: "1712345678") == false)
        #expect(GeoDataDownloader.isNewerThan("1712345677", than: "1712345678") == false)
        // Works for floats too — some panels send fractional seconds.
        #expect(GeoDataDownloader.isNewerThan("10.5", than: "10") == true)
    }

    @Test("isNewerThan compares ISO-8601 timestamps by date")
    func isoTimestamps() {
        #expect(
            GeoDataDownloader.isNewerThan(
                "2025-05-01T00:00:00Z",
                than: "2025-04-30T23:59:59Z"
            ) == true
        )
        #expect(
            GeoDataDownloader.isNewerThan(
                "2025-04-30T23:59:59Z",
                than: "2025-05-01T00:00:00Z"
            ) == false
        )
    }

    @Test("Metadata roundtrips through JSONCoder")
    func metadataCodable() throws {
        var metadata = GeoDataDownloader.Metadata()
        metadata.entries["abc"] = GeoDataDownloader.Metadata.Entry(
            geoipURL: "https://example.com/geoip.dat",
            geositeURL: "https://example.com/geosite.dat",
            lastUpdated: "1712345678"
        )
        let data = try JSONEncoder().encode(metadata)
        let decoded = try JSONDecoder().decode(GeoDataDownloader.Metadata.self, from: data)
        #expect(decoded == metadata)
        #expect(decoded.entries["abc"]?.geoipURL == "https://example.com/geoip.dat")
    }
}
