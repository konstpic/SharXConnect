import Foundation
import SharXCore
import SwiftUI

enum TunnelConfigWriter {
    static func writeXrayConfig(for entity: SubscriptionEntity) throws {
        _ = try AppGroupPaths.ensureContainer()
        if let geo = AppGroupPaths.geoDataDirectoryURL {
            try? FileManager.default.createDirectory(at: geo, withIntermediateDirectories: true)
        }
        guard let url = AppGroupPaths.xrayConfigURL else {
            throw AppGroupError.noContainer
        }
        let nodes = entity.nodes
        guard !nodes.isEmpty else {
            throw TunnelConfigError.noNodes
        }
        let routing = RoutingProfileStore.load()
        let frag = TunnelTLSFragmentSettings.load()
        let logLevel = XrayLogLevelPreference.load()
        let data = try XrayConfigBuilder.buildJSON(
            nodes: nodes,
            selectedIndex: entity.selectedNodeIndex,
            routingProfile: routing,
            tlsFragment: frag.enabled ? frag : nil,
            logLevel: logLevel
        )
        try data.write(to: url, options: [.atomic])
    }
}

enum TunnelConfigError: Error {
    case noNodes
}

extension TunnelConfigError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .noNodes: String(localized: "tunnel.error.no_nodes")
        }
    }
}
