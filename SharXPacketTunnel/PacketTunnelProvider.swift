import Foundation
import NetworkExtension
import SharXCore

final class PacketTunnelProvider: NEPacketTunnelProvider {
    /// Все вызовы Run/Stop LibXray — в одной очереди, иначе гонка с `Task.detached` даёт «invalid reuse after initialization failure».
    private static let libxrayQueue = DispatchQueue(label: "sharx.packet-tunnel.libxray")

    private let iso8601 = ISO8601DateFormatter()

    private func log(_ message: String) {
        let line = "[\(iso8601.string(from: Date()))] \(message)"
        NSLog("SharX: %@", line)
        guard let url = AppGroupPaths.tunnelExtensionLogURL else { return }
        do {
            _ = try AppGroupPaths.ensureContainer()
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                if let data = (line + "\n").data(using: .utf8) {
                    try handle.write(contentsOf: data)
                }
            } else {
                try (line + "\n").write(to: url, atomically: true, encoding: .utf8)
            }
        } catch {
            NSLog("SharX: tunnel log write error: %@", String(describing: error))
        }
    }

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        /// Система ждёт ответ по XPC; хэндлер и `completionHandler` старта — на main (иначе часто NEConfigurationErrorDomain 11 «IPC failed»).
        let finishStart: (Error?) -> Void = { error in
            DispatchQueue.main.async {
                completionHandler(error)
            }
        }

        let remote = "198.18.0.1"
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: remote)
        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.2"], subnetMasks: ["255.255.255.252"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4
        settings.mtu = 9000
        let dnsServers = RoutingProfileStore.load()?.tunnelNEDNSServerAddresses() ?? ["1.1.1.1", "8.8.8.8"]
        settings.dnsSettings = NEDNSSettings(servers: dnsServers)

        // Callback-API вместо `Task` + async: меньше задержка до ответа IPC после `setTunnelNetworkSettings`.
        setTunnelNetworkSettings(settings) { settingsError in
            if let settingsError {
                self.log("setTunnelNetworkSettings failed: \(settingsError.localizedDescription)")
                finishStart(settingsError)
                return
            }
            guard let utun = TunnelFileDescriptor.resolveUtunDevice(from: self.packetFlow) else {
                self.log("utun fd not found")
                finishStart(
                    NSError(
                        domain: "SharXPacketTunnel",
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "utun file descriptor not found"]
                    )
                )
                return
            }
            LibXrayTunnel.setTunFileDescriptor(utun.fd)
            LibXrayTunnel.setTunInterfaceName(utun.name)
            self.log("utun fd \(utun.fd), interface \(utun.name)")

            // НЕ сообщаем iOS `.connected` до фактического старта LibXray. Старая
            // реализация вызывала `finishStart(nil)` ДО запуска ядра, iOS сразу же
            // маркировал сессию как активную и заворачивал трафик в utun, пока xray
            // ещё не слушал — это и было «первое подключение после перезагрузки не
            // работает, только второе сразу взлетает» (на холодном Go-рантайме старт
            // занимает ~1–3 с, и за это время iOS/приложения успевают срубиться
            // по таймаутам DNS/TCP). Время на `startTunnel`-хэндлер у iOS щедрое
            // (~60 с), поэтому дождаться успешного запуска безопасно.
            Self.libxrayQueue.async {
                LibXrayTunnel.stopBestEffort()
                do {
                    try LibXrayTunnel.runFromAppGroup()
                    if let path = AppGroupPaths.xrayConfigURL?.path {
                        self.log("LibXray started, config \(path)")
                    }
                    finishStart(nil)
                } catch {
                    self.log("LibXray start error: \(error.localizedDescription) [\(String(describing: error))]")
                    if let cfgURL = AppGroupPaths.xrayConfigURL,
                       let raw = try? String(contentsOf: cfgURL, encoding: .utf8)
                    {
                        let preview = raw.count > 4000 ? String(raw.prefix(4000)) + "…(truncated)" : raw
                        self.log("xray.json (effective): \(preview)")
                    }
                    // Возвращаем ошибку именно через `completionHandler` старта: тогда
                    // iOS корректно пометит сессию как «не поднялась» и НЕ будет
                    // держать её в состоянии «.connected без трафика».
                    finishStart(error)
                }
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        log("stopTunnel reason \(reason.rawValue)")
        Self.libxrayQueue.async {
            LibXrayTunnel.stopBestEffort()
            self.log("LibXray stopped")
            DispatchQueue.main.async {
                completionHandler()
            }
        }
    }
}
