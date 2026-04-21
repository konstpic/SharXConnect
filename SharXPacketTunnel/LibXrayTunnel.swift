import Darwin
import Foundation
import LibXray
import SharXCore

/// Bridges XTLS/libXray (`RunXrayFromJSON`, `StopXray`) for the packet tunnel.
/// TUN fd is passed via `xray.tun.fd` (see Xray-core `platform.TunFdKey`) before starting Xray.
enum LibXrayTunnel {
    static func setTunFileDescriptor(_ fd: Int32) {
        // Official LibXray API: must be called BEFORE RunXrayFromJSON.
        LibXraySetTunFd(fd)
        // Keep env var as backwards-compat for older builds.
        let value = "\(fd)"
        _ = value.withCString { setenv("xray.tun.fd", $0, 1) }
    }

    static func setTunInterfaceName(_ name: String) {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        _ = value.withCString { setenv("xray.tun.name", $0, 1) }
    }

    static func runFromAppGroup() throws {
        prepareProcessEnvironment()
        guard let container = AppGroupPaths.containerURL else {
            throw LibXrayTunnelError.noAppGroupContainer(suite: AppGroupPaths.suiteName)
        }
        let datDir = AppGroupPaths.geoDataDirectoryURL?.path ?? container.path
        guard let cfgURL = AppGroupPaths.xrayConfigURL else {
            throw LibXrayTunnelError.missingConfig(path: "nil")
        }
        guard FileManager.default.fileExists(atPath: cfgURL.path)
        else {
            throw LibXrayTunnelError.missingConfig(path: cfgURL.path)
        }
        rotateXrayErrorLogIfNeeded()
        let rawJSON = try String(contentsOf: cfgURL, encoding: .utf8)
        let json = try injectingTunInterfaceNameIfNeeded(rawJSON)
        do {
            try run(configJSON: json, datDir: datDir)
        } catch let LibXrayTunnelError.libError(message) {
            // xray-core после любого провала инициализации ядра оставляет у себя
            // флаг «initialized once», и следующий `RunXrayFromJSON` в том же
            // процессе сразу падает с «invalid reuse after initialization
            // failure». Поэтому перед ЛЮБОЙ повторной попыткой обязательно
            // зовём `StopXray` — только так core отдаёт свой `app.Lifecycle` и
            // становится пригодным для нового старта.
            let lower = message.lowercased()
            let isEPERM = lower.contains("operation not permitted")
            let isDirtyInit = lower.contains("invalid reuse after initialization failure")
            guard isEPERM || isDirtyInit else {
                throw LibXrayTunnelError.libError(message)
            }
            stopBestEffort()
            if isEPERM {
                // gVisor-стек упал с EPERM → пробуем system-стек.
                let fallbackJSON = try rewritingTunStack(json, stack: "system")
                NSLog("SharX: LibXray fallback to tun stack system after EPERM on gvisor")
                try run(configJSON: fallbackJSON, datDir: datDir)
            } else {
                // Грязный повторный старт: конфиг тот же, просто нужно было
                // сначала корректно снести ядро. Один ретрай.
                NSLog("SharX: LibXray retry after dirty-init error: \(message)")
                try run(configJSON: json, datDir: datDir)
            }
        }
    }

    /// Перед очередным стартом ядра обрезаем xray-лог, чтобы он не рос
    /// бесконечно между сессиями. Приложение успевает импортировать
    /// содержимое при открытии экрана логов; после ротации пользователь
    /// видит журнал только текущей сессии.
    private static func rotateXrayErrorLogIfNeeded() {
        guard let url = AppGroupPaths.xrayErrorLogURL else { return }
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) { return }
        let maxBytes: UInt64 = 256 * 1024
        let attrs = (try? fm.attributesOfItem(atPath: url.path)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        guard size > maxBytes else { return }
        try? Data().write(to: url, options: .atomic)
    }

    /// Some libxray/cgo builds expect a valid cwd and may break on encoded (%20) bundle paths.
    private static func prepareProcessEnvironment() {
        let bundlePath = Bundle.main.bundlePath
        _ = FileManager.default.changeCurrentDirectoryPath(bundlePath)
        _ = bundlePath.withCString { setenv("PWD", $0, 1) }
    }

    static func stop() throws {
        let responseB64 = LibXrayStopXray()
        try throwIfLibXrayError(responseB64)
    }

    /// Сброс ядра без исключений: перед повторным `runFromAppGroup()` после ошибки, иначе LibXray может дать «invalid reuse after initialization failure».
    static func stopBestEffort() {
        let responseB64 = LibXrayStopXray()
        try? throwIfLibXrayError(responseB64)
    }

    private static func throwIfLibXrayError(_ responseB64: String) throws {
        guard !responseB64.isEmpty else {
            throw LibXrayTunnelError.libError("LibXray returned empty response payload")
        }
        guard !responseB64.isEmpty,
              let data = Data(base64Encoded: responseB64),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw LibXrayTunnelError.libError("LibXray returned non-JSON base64 payload")
        }
        if (obj["success"] as? Bool) == false,
           let err = obj["error"] as? String, !err.isEmpty
        {
            throw LibXrayTunnelError.libError(err)
        }
        if let ok = obj["success"] as? Bool, ok {
            return
        }
        let raw = (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? String(describing: obj)
        throw LibXrayTunnelError.libError("Unexpected LibXray response: \(raw)")
    }

    private static func run(configJSON: String, datDir: String) throws {
        let payload: [String: Any] = [
            "datDir": datDir,
            "mphCachePath": "",
            "configJSON": configJSON,
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        let b64 = body.base64EncodedString()
        let responseB64 = LibXrayRunXrayFromJSON(b64)
        try throwIfLibXrayError(responseB64)
    }

    private static func injectingTunInterfaceNameIfNeeded(_ rawJSON: String) throws -> String {
        guard let rawName = ProcessInfo.processInfo.environment["xray.tun.name"] else {
            return rawJSON
        }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.hasPrefix("utun") else { return rawJSON }

        let data = Data(rawJSON.utf8)
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var inbounds = root["inbounds"] as? [[String: Any]]
        else {
            return rawJSON
        }
        var changed = false
        for i in inbounds.indices {
            guard let proto = inbounds[i]["protocol"] as? String, proto == "tun" else { continue }
            var settings = inbounds[i]["settings"] as? [String: Any] ?? [:]
            settings["name"] = name
            inbounds[i]["settings"] = settings
            changed = true
        }
        guard changed else { return rawJSON }
        root["inbounds"] = inbounds
        let encoded = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        return String(data: encoded, encoding: .utf8) ?? rawJSON
    }

    private static func rewritingTunStack(_ rawJSON: String, stack: String) throws -> String {
        let data = Data(rawJSON.utf8)
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var inbounds = root["inbounds"] as? [[String: Any]]
        else {
            return rawJSON
        }
        var changed = false
        for i in inbounds.indices {
            guard let proto = inbounds[i]["protocol"] as? String, proto == "tun" else { continue }
            var settings = inbounds[i]["settings"] as? [String: Any] ?? [:]
            settings["stack"] = stack
            inbounds[i]["settings"] = settings
            changed = true
        }
        guard changed else { return rawJSON }
        root["inbounds"] = inbounds
        let encoded = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        return String(data: encoded, encoding: .utf8) ?? rawJSON
    }
}

enum LibXrayTunnelError: Error {
    case noAppGroupContainer(suite: String)
    case missingConfig(path: String)
    case libError(String)
}

extension LibXrayTunnelError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .noAppGroupContainer(let suite):
            return "App Group container is unavailable for suite \(suite)"
        case .missingConfig(let path):
            return "Missing xray config file at \(path)"
        case .libError(let message):
            return message
        }
    }
}
