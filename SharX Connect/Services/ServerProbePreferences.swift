import Foundation

enum ServerProbeDisplayStyle: String, CaseIterable, Sendable {
    case latency
    case statusIcons
}

enum ServerProbePreferences: Sendable {
    static let methodKey = "serverProbeMethod"
    static let displayStyleKey = "serverProbeDisplayStyle"
}
