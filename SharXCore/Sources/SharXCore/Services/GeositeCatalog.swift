import Foundation

/// Подсказки для правил `geosite:тег` (v2fly / Xray). Полный набор тегов зашит в `geosite.dat`; здесь — частые категории и эвристика по загруженному файлу.
public enum GeositeCatalog: Sendable {
    /// Распространённые теги из domain-list-community (имена списков).
    public static let bundledTagHints: [String] = [
        "cn", "private", "google", "geolocation-!cn", "geolocation-cn", "category-ads-all", "category-ads",
        "category-porn", "category-games", "category-dev", "category-media", "category-news",
        "category-social-media-!cn", "category-public-tracker", "category-vpnservices", "category-crypto",
        "category-bank", "category-orgs", "category-gov", "category-ecommerce-cn", "category-dev-cn",
        "category-game-console-cn", "category-collaborate-cn", "category-scholar-!cn", "category-scholar-cn",
        "category-entertainment", "category-forums", "category-speedtest", "category-enhance-mode",
        "openai", "anthropic", "apple", "microsoft", "facebook", "instagram", "twitter", "telegram", "signal",
        "whatsapp", "line", "discord", "zoom", "slack", "github", "gitlab", "docker", "cloudflare", "amazon", "aws",
        "netflix", "spotify", "youtube", "tiktok", "bilibili", "iqiyi", "steam", "epicgames", "paypal",
        "tor", "category-pt", "philosophical-ads", "geolocation-!ru", "category-antichina", "tiktok-by",
        "baidu", "qq", "wechat", "sina", "sohu", "163", "jd", "taobao", "alibaba", "douyin", "youku",
        "naver", "daum", "kakao", "yahoo", "linkedin", "reddit", "medium", "wikipedia", "wikimedia",
        "mozilla", "ubuntu", "debian", "android", "flutter", "jetbrains", "npm", "pypi", "golang", "rust",
        "category-ai-!cn", "category-ipfs", "category-dns", "category-mail", "category-remote-control",
    ]

    /// Теги для пикера: подсказки + кандидаты, найденные в `geosite.dat` (ASCII-эвристика).
    public static func tagsForPicker(geositeFileURL: URL?) -> [String] {
        var set = Set(bundledTagHints)
        if let url = geositeFileURL,
           FileManager.default.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url, options: [.mappedIfSafe])
        {
            for tag in extractTagCandidates(from: data) {
                set.insert(tag)
            }
        }
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Ищет короткие ASCII-идентификаторы, похожие на имена списков geosite (много шума отсекается фильтром).
    private static func extractTagCandidates(from data: Data) -> [String] {
        guard data.count > 64 else { return [] }
        var found = Set<String>()
        let bytes = [UInt8](data)
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            guard isTagChar(b) else {
                i += 1
                continue
            }
            let start = i
            while i < bytes.count, isTagChar(bytes[i]) {
                i += 1
            }
            let len = i - start
            guard len >= 2, len <= 48 else { continue }
            guard let s = String(bytes: bytes[start ..< i], encoding: .ascii) else { continue }
            guard isPlausibleGeositeTag(s) else { continue }
            found.insert(s)
            if found.count >= 400 { break }
        }
        return Array(found)
    }

    private static func isTagChar(_ b: UInt8) -> Bool {
        (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b == 45
    }

    private static func isPlausibleGeositeTag(_ s: String) -> Bool {
        guard let first = s.first, first.isLetter else { return false }
        if s.contains(".") { return false }
        if s.hasPrefix("xn--") { return false }
        if s.allSatisfy({ $0.isNumber }) { return false }
        if s.count >= 4, !s.contains("-"), Int(s) != nil { return false }
        return true
    }
}
