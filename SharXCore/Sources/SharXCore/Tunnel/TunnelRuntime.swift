import Foundation

/// Implemented by the Packet Tunnel target (LibXray / xray-core or another core).
public protocol TunnelRuntime: Sendable {
    func start(configURL: URL) async throws
    func stop() async throws
}
