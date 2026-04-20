import Darwin
import NetworkExtension

/// Best-effort discovery of a `utun` file descriptor for LibXray `SetTunFd`.
/// iOS Network Extension does not document a stable fd API; this scans open descriptors (common community approach).
enum TunnelFileDescriptor {
    struct UtunDevice: Sendable {
        let fd: Int32
        let name: String
    }

    static func resolveUtunDevice(from packetFlow: NEPacketTunnelFlow) -> UtunDevice? {
        // Preferred source: fd used by current packet tunnel flow.
        if let fd = packetFlow.value(forKeyPath: "socket.fileDescriptor") as? Int32,
           let name = interfaceName(for: fd),
           name.hasPrefix("utun")
        {
            return UtunDevice(fd: fd, name: name)
        }
        if let number = packetFlow.value(forKeyPath: "socket.fileDescriptor") as? NSNumber {
            let fd = Int32(truncating: number)
            if let name = interfaceName(for: fd), name.hasPrefix("utun") {
                return UtunDevice(fd: fd, name: name)
            }
        }
        // Fallback for environments where KVC path is unavailable.
        return findUtunDevice()
    }

    static func findUtunDevice() -> UtunDevice? {
        // На новых iOS дескриптор utun может быть выше 256; без fd LibXray/xray не поднимет TUN.
        for fd: Int32 in 0 ... 2_048 {
            if let interfaceName = interfaceName(for: fd), interfaceName.hasPrefix("utun") {
                return UtunDevice(fd: fd, name: interfaceName)
            }
        }
        return nil
    }

    private static func interfaceName(for fd: Int32) -> String? {
        var name = [CChar](repeating: 0, count: Int(IFNAMSIZ))
        var len = socklen_t(name.count)
        guard getsockopt(fd, 2, 2, &name, &len) == 0 else { return nil }
        return String(cString: name)
    }
}
