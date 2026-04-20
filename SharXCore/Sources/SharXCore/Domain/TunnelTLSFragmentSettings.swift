import Foundation

/// Параметры фрагментации TLS / TCP (outbound `freedom` + `sockopt.dialerProxy` в Xray), опционально шумы `noises`.
public struct TunnelTLSFragmentSettings: Sendable, Equatable {
    public static let userDefaultsEnabledKey = "sharxTLSFragmentEnabled"
    public static let userDefaultsPacketsKey = "sharxTLSFragmentPackets"
    public static let userDefaultsLengthKey = "sharxTLSFragmentLengthRange"
    public static let userDefaultsIntervalKey = "sharxTLSFragmentIntervalRange"
    public static let userDefaultsMaxSplitKey = "sharxTLSFragmentMaxSplitRange"
    public static let userDefaultsNoiseEnabledKey = "sharxTLSFragmentNoiseEnabled"
    public static let userDefaultsNoisePacketRangeKey = "sharxTLSFragmentNoisePacketRange"
    public static let userDefaultsNoiseDelayRangeKey = "sharxTLSFragmentNoiseDelayRange"

    public var enabled: Bool
    /// Xray `fragment.packets`: `tlshello` или диапазон TCP-пакетов (`1-3`).
    public var packets: String
    public var lengthFrom: Int
    public var lengthTo: Int
    public var intervalFrom: Int
    public var intervalTo: Int
    public var maxSplitFrom: Int
    public var maxSplitTo: Int
    public var noiseEnabled: Bool
    public var noisePacketFrom: Int
    public var noisePacketTo: Int
    public var noiseDelayFrom: Int
    public var noiseDelayTo: Int

    public init(
        enabled: Bool,
        packets: String = "tlshello",
        lengthFrom: Int = 100,
        lengthTo: Int = 200,
        intervalFrom: Int = 10,
        intervalTo: Int = 20,
        maxSplitFrom: Int = 1,
        maxSplitTo: Int = 3,
        noiseEnabled: Bool = false,
        noisePacketFrom: Int = 32,
        noisePacketTo: Int = 128,
        noiseDelayFrom: Int = 5,
        noiseDelayTo: Int = 25
    ) {
        self.enabled = enabled
        self.packets = packets
        self.lengthFrom = lengthFrom
        self.lengthTo = lengthTo
        self.intervalFrom = intervalFrom
        self.intervalTo = intervalTo
        self.maxSplitFrom = maxSplitFrom
        self.maxSplitTo = maxSplitTo
        self.noiseEnabled = noiseEnabled
        self.noisePacketFrom = noisePacketFrom
        self.noisePacketTo = noisePacketTo
        self.noiseDelayFrom = noiseDelayFrom
        self.noiseDelayTo = noiseDelayTo
    }

    public static func load(from defaults: UserDefaults = .standard) -> TunnelTLSFragmentSettings {
        let enabled = defaults.bool(forKey: Self.userDefaultsEnabledKey)
        let packetsRaw = (defaults.string(forKey: Self.userDefaultsPacketsKey) ?? "tlshello").trimmingCharacters(in: .whitespacesAndNewlines)
        let packets = packetsRaw.isEmpty ? "tlshello" : packetsRaw
        let len = Self.parseRange(defaults.string(forKey: Self.userDefaultsLengthKey), defaultFrom: 100, defaultTo: 200)
        let intv = Self.parseRange(defaults.string(forKey: Self.userDefaultsIntervalKey), defaultFrom: 10, defaultTo: 20)
        let maxSp = Self.parseRange(defaults.string(forKey: Self.userDefaultsMaxSplitKey), defaultFrom: 1, defaultTo: 3)
        let noise = defaults.bool(forKey: Self.userDefaultsNoiseEnabledKey)
        let np = Self.parseRange(defaults.string(forKey: Self.userDefaultsNoisePacketRangeKey), defaultFrom: 32, defaultTo: 128)
        let nd = Self.parseRange(defaults.string(forKey: Self.userDefaultsNoiseDelayRangeKey), defaultFrom: 5, defaultTo: 25)
        return TunnelTLSFragmentSettings(
            enabled: enabled,
            packets: packets,
            lengthFrom: len.from,
            lengthTo: len.to,
            intervalFrom: intv.from,
            intervalTo: intv.to,
            maxSplitFrom: maxSp.from,
            maxSplitTo: maxSp.to,
            noiseEnabled: noise,
            noisePacketFrom: np.from,
            noisePacketTo: np.to,
            noiseDelayFrom: nd.from,
            noiseDelayTo: nd.to
        )
    }

    private static func parseRange(_ raw: String?, defaultFrom: Int, defaultTo: Int) -> (from: Int, to: Int) {
        guard let raw, let pair = parsePair(raw) else { return (defaultFrom, defaultTo) }
        let a = max(1, pair.0)
        let b = max(1, pair.1)
        return (min(a, b), max(a, b))
    }

    private static func parsePair(_ raw: String) -> (Int, Int)? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        let lower = t.lowercased()
        if lower == "tlshello" { return nil }
        let parts = t.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        if parts.count == 2, let a = Int(parts[0].trimmingCharacters(in: .whitespaces)), let b = Int(parts[1].trimmingCharacters(in: .whitespaces)) {
            return (a, b)
        }
        if let single = Int(t) { return (single, single) }
        return nil
    }
}
