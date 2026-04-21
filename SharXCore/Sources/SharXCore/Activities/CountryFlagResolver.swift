import Foundation

/// Extracts a country flag emoji from a free-form server/subscription name.
///
/// Typical inputs users see on panels:
/// - `"🇩🇪 Germany · Frankfurt"`         — already has an emoji flag.
/// - `"[DE] Premium"` / `"(DE) Premium"` — ISO-3166-1 alpha-2 code in brackets.
/// - `"DE-Berlin-01"` / `"de_amsterdam"` — ISO-2 code as prefix segment.
/// - `"Germany Frankfurt #3"`            — English country name.
/// - `"Нидерланды · Амстердам"`          — Russian country name.
///
/// The resolver tries these in order and returns the first match. If nothing
/// reasonable is found, returns `nil` — caller shows the existing UI without
/// a flag instead of e.g. a placeholder globe glyph.
public enum CountryFlagResolver: Sendable {
    public static func resolve(from name: String?) -> String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        if let existing = extractExistingFlag(in: trimmed) { return existing }
        if let iso = extractISOCode(in: trimmed) { return flag(fromISO2: iso) }
        if let byName = flag(fromCountryName: trimmed) { return byName }
        return nil
    }

    /// Returns the name with a leading emoji country flag (pair of Regional
    /// Indicator Symbols, possibly followed by a space / `·` / `-` / `|`
    /// separator) stripped off. Used by UI that already renders a floating
    /// flag somewhere — without this, Dynamic Island expanded view ends up
    /// with two or three flags: one floating in `ExpandedLeading`, one more
    /// floating in `ExpandedBottom`, and the third one inlined inside the
    /// server/subscription name that the panel itself formatted as
    /// `"🇩🇪 Frankfurt 1"`. If no leading flag is present, the original
    /// string is returned unchanged.
    public static func stripLeadingFlag(from name: String) -> String {
        let scanView = name.drop(while: { $0.isWhitespace })
        guard let first = scanView.first else { return name }
        let scalars = first.unicodeScalars
        guard scalars.count == 2 else { return name }
        let a = scalars[scalars.startIndex]
        let b = scalars[scalars.index(after: scalars.startIndex)]
        guard isRegionalIndicator(a), isRegionalIndicator(b) else {
            return name
        }
        var remaining = String(scanView.dropFirst())
        // Typical separator after a flag emoji: space, `·`, `-`, `|`, `:`, `,`.
        // We eat at most one separator + trailing spaces so that
        // "🇩🇪 Frankfurt" → "Frankfurt" and "🇩🇪·Frankfurt" → "Frankfurt"
        // both come out clean.
        let separators: Set<Character> = [" ", "\u{00A0}", "·", "•", "|", "-", "—", "–", ":", ","]
        while let head = remaining.first, head.isWhitespace || separators.contains(head) {
            remaining.removeFirst()
        }
        return remaining.isEmpty ? name : remaining
    }

    // MARK: - Existing emoji flag

    /// Walks the string looking for a pair of Regional Indicator Symbols
    /// (`U+1F1E6`..`U+1F1FF`) — that's what makes up an emoji country flag.
    /// The grapheme cluster may also have a variation selector or trailing
    /// modifier; returning the cluster avoids breaking the code-point pair.
    private static func extractExistingFlag(in string: String) -> String? {
        for ch in string {
            let scalars = ch.unicodeScalars
            guard scalars.count == 2 else { continue }
            let a = scalars[scalars.startIndex]
            let b = scalars[scalars.index(after: scalars.startIndex)]
            if isRegionalIndicator(a), isRegionalIndicator(b) {
                return String(ch)
            }
        }
        return nil
    }

    private static func isRegionalIndicator(_ s: Unicode.Scalar) -> Bool {
        s.value >= 0x1F1E6 && s.value <= 0x1F1FF
    }

    // MARK: - ISO 3166-1 alpha-2

    /// Looks for a two-letter country code delimited by `[]`, `()`, `{}` or by
    /// non-alphabetical boundaries (`-`, `_`, space, end-of-string). Returns
    /// uppercase ASCII letters or `nil`.
    private static func extractISOCode(in string: String) -> String? {
        let pattern = #"(?:^|[\s\[\(\{\-_\.,|•·])([A-Za-z]{2})(?:$|[\s\]\)\}\-_\.,|•·])"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let range = NSRange(string.startIndex..<string.endIndex, in: string)
        let matches = regex.matches(in: string, options: [], range: range)
        for m in matches where m.numberOfRanges > 1 {
            guard let r = Range(m.range(at: 1), in: string) else { continue }
            let candidate = String(string[r]).uppercased()
            if knownISOCodes.contains(candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func flag(fromISO2 iso: String) -> String? {
        guard iso.count == 2 else { return nil }
        var result = ""
        for letter in iso.uppercased().unicodeScalars {
            guard letter.value >= 0x41, letter.value <= 0x5A else { return nil }
            let scalarValue = 0x1F1E6 + (letter.value - 0x41)
            guard let s = Unicode.Scalar(scalarValue) else { return nil }
            result.unicodeScalars.append(s)
        }
        return result
    }

    // MARK: - Country name lookup

    /// Walks the string word-by-word looking for a known country name (case-
    /// insensitive, English + Russian). Longest match wins so "Netherlands"
    /// beats "the" even when the string is "In the Netherlands".
    private static func flag(fromCountryName string: String) -> String? {
        let lowered = string.lowercased()
        var bestISO: String?
        var bestLength = 0
        for (needle, iso) in nameToISO {
            if needle.count > bestLength, lowered.contains(needle) {
                bestISO = iso
                bestLength = needle.count
            }
        }
        guard let bestISO else { return nil }
        return flag(fromISO2: bestISO)
    }

    /// Small curated set of ISO-3166-1 alpha-2 codes most commonly used in
    /// server panel names. Intentionally not a comprehensive dictionary — it's
    /// a conservative filter to avoid random two-letter words (`"IT"` in
    /// `"IT-support"` shouldn't become Italy's flag unless we're confident).
    /// Add codes here as users report missing flags.
    private static let knownISOCodes: Set<String> = Set(nameToISO.map(\.1))

    private static let nameToISO: [(String, String)] = [
        ("russia", "RU"), ("россия", "RU"), ("russian federation", "RU"),
        ("united states", "US"), ("usa", "US"), ("u.s.a", "US"), ("america", "US"),
        ("соединённые штаты", "US"), ("сша", "US"),
        ("united kingdom", "GB"), ("great britain", "GB"), ("britain", "GB"),
        ("england", "GB"), ("англия", "GB"), ("великобритания", "GB"),
        ("germany", "DE"), ("германия", "DE"), ("deutschland", "DE"),
        ("france", "FR"), ("франция", "FR"),
        ("netherlands", "NL"), ("holland", "NL"), ("нидерланды", "NL"),
        ("amsterdam", "NL"), ("амстердам", "NL"), ("frankfurt", "DE"), ("франкфурт", "DE"),
        ("berlin", "DE"), ("берлин", "DE"), ("paris", "FR"), ("париж", "FR"),
        ("london", "GB"), ("лондон", "GB"), ("stockholm", "SE"), ("стокгольм", "SE"),
        ("sweden", "SE"), ("швеция", "SE"), ("finland", "FI"), ("финляндия", "FI"),
        ("helsinki", "FI"), ("хельсинки", "FI"), ("norway", "NO"), ("норвегия", "NO"),
        ("denmark", "DK"), ("дания", "DK"), ("poland", "PL"), ("польша", "PL"),
        ("warsaw", "PL"), ("варшава", "PL"), ("czech", "CZ"), ("чехия", "CZ"),
        ("prague", "CZ"), ("прага", "CZ"), ("austria", "AT"), ("австрия", "AT"),
        ("vienna", "AT"), ("вена", "AT"), ("switzerland", "CH"), ("швейцария", "CH"),
        ("zurich", "CH"), ("цюрих", "CH"), ("italy", "IT"), ("италия", "IT"),
        ("milan", "IT"), ("милан", "IT"), ("rome", "IT"), ("рим", "IT"),
        ("spain", "ES"), ("испания", "ES"), ("madrid", "ES"), ("мадрид", "ES"),
        ("portugal", "PT"), ("португалия", "PT"), ("lisbon", "PT"), ("лиссабон", "PT"),
        ("canada", "CA"), ("канада", "CA"), ("toronto", "CA"), ("торонто", "CA"),
        ("mexico", "MX"), ("мексика", "MX"),
        ("brazil", "BR"), ("бразилия", "BR"), ("são paulo", "BR"), ("сан-паулу", "BR"),
        ("argentina", "AR"), ("аргентина", "AR"),
        ("japan", "JP"), ("япония", "JP"), ("tokyo", "JP"), ("токио", "JP"),
        ("china", "CN"), ("китай", "CN"), ("hong kong", "HK"), ("гонконг", "HK"),
        ("singapore", "SG"), ("сингапур", "SG"),
        ("taiwan", "TW"), ("тайвань", "TW"),
        ("korea", "KR"), ("корея", "KR"), ("seoul", "KR"), ("сеул", "KR"),
        ("india", "IN"), ("индия", "IN"), ("mumbai", "IN"), ("мумбаи", "IN"),
        ("turkey", "TR"), ("турция", "TR"), ("istanbul", "TR"), ("стамбул", "TR"),
        ("kazakhstan", "KZ"), ("казахстан", "KZ"),
        ("ukraine", "UA"), ("украина", "UA"),
        ("belarus", "BY"), ("беларусь", "BY"),
        ("armenia", "AM"), ("армения", "AM"),
        ("georgia", "GE"), ("грузия", "GE"),
        ("israel", "IL"), ("израиль", "IL"),
        ("uae", "AE"), ("emirates", "AE"), ("оаэ", "AE"), ("эмираты", "AE"), ("dubai", "AE"), ("дубай", "AE"),
        ("australia", "AU"), ("австралия", "AU"), ("sydney", "AU"), ("сидней", "AU"),
        ("new zealand", "NZ"), ("новая зеландия", "NZ"),
        ("south africa", "ZA"), ("юар", "ZA"), ("южная африка", "ZA"),
        ("vietnam", "VN"), ("вьетнам", "VN"),
        ("thailand", "TH"), ("таиланд", "TH"), ("bangkok", "TH"), ("бангкок", "TH"),
        ("indonesia", "ID"), ("индонезия", "ID"),
        ("malaysia", "MY"), ("малайзия", "MY"),
        ("philippines", "PH"), ("филиппины", "PH"),
        ("latvia", "LV"), ("латвия", "LV"),
        ("lithuania", "LT"), ("литва", "LT"),
        ("estonia", "EE"), ("эстония", "EE"),
        ("romania", "RO"), ("румыния", "RO"),
        ("bulgaria", "BG"), ("болгария", "BG"),
        ("greece", "GR"), ("греция", "GR"),
        ("hungary", "HU"), ("венгрия", "HU"),
        ("ireland", "IE"), ("ирландия", "IE"),
        ("iceland", "IS"), ("исландия", "IS"),
        ("serbia", "RS"), ("сербия", "RS"),
        ("croatia", "HR"), ("хорватия", "HR"),
        ("slovakia", "SK"), ("словакия", "SK"),
        ("slovenia", "SI"), ("словения", "SI"),
        ("moldova", "MD"), ("молдова", "MD"),
        ("belgium", "BE"), ("бельгия", "BE"),
        ("luxembourg", "LU"), ("люксембург", "LU"),
        ("chile", "CL"), ("чили", "CL"),
        ("colombia", "CO"), ("колумбия", "CO"),
        ("peru", "PE"), ("перу", "PE"),
        ("egypt", "EG"), ("египет", "EG"),
        ("morocco", "MA"), ("марокко", "MA"),
    ]
}
