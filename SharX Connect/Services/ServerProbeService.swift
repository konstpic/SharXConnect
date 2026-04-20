import Foundation
import Network
import SwiftUI
import SharXCore
import Darwin

/// Сеть и фоновые задачи — не привязываем к MainActor (в таргете включён default actor isolation).
enum ServerProbeService: Sendable {
    enum ProbeMethod: String, CaseIterable, Sendable {
        case tcpConnect
        case icmp
    }

    struct LineResult: Identifiable, Sendable {
        var id: String { "\(name)|\(host)|\(port)" }
        let name: String
        let host: String
        let port: Int
        /// Миллисекунды до TCP `ready`, либо `nil` при ошибке.
        let latencyMs: Double?
        let errorMessage: String?
    }

    nonisolated static func measure(host: String, port: UInt16, method: ProbeMethod, timeout: TimeInterval = 5) async -> (Double?, String?) {
        switch method {
        case .tcpConnect:
            return await measureTCP(host: host, port: port, timeout: timeout)
        case .icmp:
            return await measureICMP(host: host, timeout: timeout)
        }
    }

    /// TCP-handshake до хоста:порт (как «пинг» до прокси без VPN). Возвращает `(мс, nil)` или `(nil, текст ошибки)`.
    nonisolated static func measureTCP(host: String, port: UInt16, timeout: TimeInterval = 5) async -> (Double?, String?) {
        await withCheckedContinuation { cont in
            final class Once: @unchecked Sendable {
                var done = false
                let lock = NSLock()
                func finish(_ body: () -> Void) {
                    lock.lock()
                    defer { lock.unlock() }
                    guard !done else { return }
                    done = true
                    body()
                }
            }
            let once = Once()

            let complete: @Sendable (Double?, String?) -> Void = { ms, err in
                once.finish {
                    cont.resume(returning: (ms, err))
                }
            }

            guard let nwPort = NWEndpoint.Port(rawValue: port) else {
                complete(nil, String(localized: "probe.error.port"))
                return
            }

            let connection = NWConnection(
                host: NWEndpoint.Host(host),
                port: nwPort,
                using: .tcp
            )
            let start = Date()
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let ms = Date().timeIntervalSince(start) * 1000
                    connection.cancel()
                    complete(ms, nil)
                case .failed(let err):
                    connection.cancel()
                    complete(nil, err.localizedDescription)
                case .cancelled:
                    break
                default:
                    break
                }
            }
            connection.start(queue: .global(qos: .userInitiated))

            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                connection.cancel()
                complete(nil, String(localized: "probe.error.timeout"))
            }
        }
    }

    nonisolated static func probeAll(nodes: [ProxyNode], method: ProbeMethod = .tcpConnect) async -> [LineResult] {
        await withTaskGroup(of: (Int, LineResult).self, returning: [LineResult].self) { group in
            for (index, node) in nodes.enumerated() {
                group.addTask {
                    guard let (host, port) = ProxyTCPProbeEndpoint.resolve(node) else {
                        return (
                            index,
                            LineResult(name: node.name, host: "", port: 0, latencyMs: nil, errorMessage: String(localized: "probe.error.bad_url"))
                        )
                    }
                    let (ms, err) = await measure(host: host, port: port, method: method)
                    return (
                        index,
                        LineResult(name: node.name, host: host, port: Int(port), latencyMs: ms, errorMessage: err)
                    )
                }
            }
            var pairs: [(Int, LineResult)] = []
            for await pair in group {
                pairs.append(pair)
            }
            pairs.sort { $0.0 < $1.0 }
            return pairs.map(\.1)
        }
    }

    /// ICMP Echo latency (best-effort): IPv4 или IPv6. Ошибка DNS — отдельная строка, не `probe.error.bad_url`.
    nonisolated private static func measureICMP(host: String, timeout: TimeInterval) async -> (Double?, String?) {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = measureICMPSync(host: host, timeout: timeout)
                cont.resume(returning: result)
            }
        }
    }

    nonisolated private static func measureICMPSync(host: String, timeout: TimeInterval) -> (Double?, String?) {
        let h = normalizeProbeHost(host)
        if let addr = resolveSockaddrIn(host: h) {
            return pingICMPv4(to: addr, timeout: timeout)
        }
        if let addr = resolveSockaddrIn6(host: h) {
            return pingICMPv6(to: addr, timeout: timeout)
        }
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: AF_UNSPEC,
            ai_socktype: SOCK_STREAM,
            ai_protocol: IPPROTO_TCP,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var infoPtr: UnsafeMutablePointer<addrinfo>?
        let err = getaddrinfo(h, nil, &hints, &infoPtr)
        if err != 0 {
            let sys = String(cString: gai_strerror(err))
            return (nil, String(format: String(localized: "probe.error.icmp_resolve_fmt"), sys))
        }
        if infoPtr != nil { freeaddrinfo(infoPtr) }
        return (nil, String(localized: "probe.error.icmp_no_address"))
    }

    /// Убираем обрамление `[…]` у IPv6 из URL.
    nonisolated private static func normalizeProbeHost(_ host: String) -> String {
        var h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.hasPrefix("["), h.hasSuffix("]"), h.count > 2 {
            h.removeFirst()
            h.removeLast()
        }
        return h
    }

    nonisolated private static func resolveSockaddrIn(host: String) -> sockaddr_in? {
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: AF_INET,
            ai_socktype: 0,
            ai_protocol: 0,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var infoPtr: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &infoPtr) == 0, let base = infoPtr else { return nil }
        defer { freeaddrinfo(base) }
        var p: UnsafeMutablePointer<addrinfo>? = base
        while let cur = p {
            defer { p = cur.pointee.ai_next }
            guard let raw = cur.pointee.ai_addr, cur.pointee.ai_family == AF_INET else { continue }
            return raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
        }
        return nil
    }

    nonisolated private static func resolveSockaddrIn6(host: String) -> sockaddr_in6? {
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: AF_INET6,
            ai_socktype: 0,
            ai_protocol: 0,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var infoPtr: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &infoPtr) == 0, let base = infoPtr else { return nil }
        defer { freeaddrinfo(base) }
        var p: UnsafeMutablePointer<addrinfo>? = base
        while let cur = p {
            defer { p = cur.pointee.ai_next }
            guard let raw = cur.pointee.ai_addr, cur.pointee.ai_family == AF_INET6 else { continue }
            return raw.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee }
        }
        return nil
    }

    nonisolated private static func applyRecvTimeout(sock: Int32, timeout: TimeInterval) {
        let sec = max(0, Int(timeout))
        let fractional = timeout - TimeInterval(sec)
        let usec = Int32(min(999_999, max(0, fractional * 1_000_000.0)))
        var tv = timeval(tv_sec: time_t(sec), tv_usec: usec)
        _ = withUnsafePointer(to: &tv) { ptr in
            setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, ptr, socklen_t(MemoryLayout<timeval>.size))
        }
    }

    /// Читает сокет до дедлайна: отбрасывает чужие ICMP, пока не придёт echo reply (или таймаут).
    nonisolated private static func recvUntilICMPMatch(
        sock: Int32,
        deadline: Date,
        rttStart: Date,
        matches: ([UInt8], ssize_t) -> Bool
    ) -> (Double?, String?) {
        var buf = [UInt8](repeating: 0, count: 2048)
        while Date() < deadline {
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { break }
            applyRecvTimeout(sock: sock, timeout: min(0.25, remaining))
            let n = recv(sock, &buf, buf.count, 0)
            if n < 0 {
                let e = errno
                if e == EAGAIN || e == EWOULDBLOCK || e == EINTR {
                    continue
                }
                break
            }
            if n == 0 {
                continue
            }
            if matches(buf, n) {
                return (Date().timeIntervalSince(rttStart) * 1000, nil)
            }
        }
        return (nil, String(localized: "probe.error.timeout"))
    }

    nonisolated private static func pingICMPv4(to dst: sockaddr_in, timeout: TimeInterval) -> (Double?, String?) {
        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
        guard sock >= 0 else {
            return (nil, String(localized: "probe.error.icmp_unsupported"))
        }
        defer { close(sock) }

        // Darwin для `SOCK_DGRAM + IPPROTO_ICMP` перезаписывает identifier (на локальный порт
        // сокета) и пересчитывает checksum, поэтому наш случайный identifier до ответа не доживает.
        // Используем identifier только на стороне сборки пакета (нам он всё равно будет перезаписан)
        // и матчим ответ по `type/code/sequence`; ядро уже отфильтровало чужие эхо-ответы.
        let identifier = UInt16.random(in: 1 ... UInt16.max)
        let sequence: UInt16 = 1
        let payload = [UInt8]("sharx".utf8)
        let packet = buildICMPEchoPacket(type: 8, identifier: identifier, sequence: sequence, payload: payload)
        let start = Date()
        var addr = dst
        let sent = packet.withUnsafeBytes { rawBuf -> ssize_t in
            guard let p = rawBuf.baseAddress else { return -1 }
            return withUnsafePointer(to: &addr) { ptr in
                sendto(
                    sock,
                    p,
                    packet.count,
                    0,
                    UnsafeRawPointer(ptr).assumingMemoryBound(to: sockaddr.self),
                    socklen_t(MemoryLayout<sockaddr_in>.size)
                )
            }
        }
        guard sent >= 0 else {
            return (nil, String(localized: "probe.error.icmp_unsupported"))
        }
        let deadline = Date().addingTimeInterval(timeout)
        let seq = sequence
        return recvUntilICMPMatch(sock: sock, deadline: deadline, rttStart: start) { buf, len in
            isICMPEchoReplyV4(buf, length: len, sequence: seq)
        }
    }

    nonisolated private static func pingICMPv6(to dst: sockaddr_in6, timeout: TimeInterval) -> (Double?, String?) {
        let sock = socket(AF_INET6, SOCK_DGRAM, IPPROTO_ICMPV6)
        guard sock >= 0 else {
            return (nil, String(localized: "probe.error.icmp_unsupported"))
        }
        defer { close(sock) }

        var dstMut = dst
        let cErr = withUnsafePointer(to: &dstMut) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sp in
                connect(sock, sp, socklen_t(MemoryLayout<sockaddr_in6>.size))
            }
        }
        guard cErr == 0 else {
            return (nil, String(localized: "probe.error.icmp_unsupported"))
        }

        var local = sockaddr_in6()
        var laLen = socklen_t(MemoryLayout<sockaddr_in6>.size)
        let gsn = withUnsafeMutablePointer(to: &local) { ptr -> Int32 in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sp in
                getsockname(sock, sp, &laLen)
            }
        }
        guard gsn == 0 else {
            return (nil, String(localized: "probe.error.icmp_unsupported"))
        }

        let identifier = UInt16.random(in: 1 ... UInt16.max)
        let sequence: UInt16 = 1
        let payload = [UInt8]("sharx".utf8)
        var icmpBody = buildICMPEchoPacket(type: 128, identifier: identifier, sequence: sequence, payload: payload)
        let cksum = icmp6Checksum(src: local.sin6_addr, dst: dstMut.sin6_addr, icmpPacket: icmpBody)
        icmpBody[2] = UInt8((cksum >> 8) & 0xFF)
        icmpBody[3] = UInt8(cksum & 0xFF)

        let start = Date()
        let sent = icmpBody.withUnsafeBytes { rawBuf -> ssize_t in
            guard let p = rawBuf.baseAddress else { return -1 }
            return send(sock, p, icmpBody.count, 0)
        }
        guard sent >= 0 else {
            return (nil, String(localized: "probe.error.icmp_unsupported"))
        }
        let deadline = Date().addingTimeInterval(timeout)
        let seq = sequence
        return recvUntilICMPMatch(sock: sock, deadline: deadline, rttStart: start) { buf, len in
            isICMPEchoReplyV6(buf, length: len, sequence: seq)
        }
    }

    nonisolated private static func buildICMPEchoPacket(type: UInt8, identifier: UInt16, sequence: UInt16, payload: [UInt8]) -> [UInt8] {
        var packet: [UInt8] = [
            type,
            0,
            0, 0,
            UInt8((identifier >> 8) & 0xFF), UInt8(identifier & 0xFF),
            UInt8((sequence >> 8) & 0xFF), UInt8(sequence & 0xFF),
        ]
        packet.append(contentsOf: payload)
        if type == 8 {
            let sum = internetChecksum(packet)
            packet[2] = UInt8((sum >> 8) & 0xFF)
            packet[3] = UInt8(sum & 0xFF)
        }
        return packet
    }

    /// Darwin для `SOCK_DGRAM + IPPROTO_ICMP` может отдавать буфер как с IP-заголовком (iOS-/macOS-
    /// поведение для IPv4), так и без него. Пробуем оба варианта и матчим по `type/code/sequence` —
    /// identifier ядро перезаписало и сравнивать его со случайным бесполезно.
    nonisolated private static func isICMPEchoReplyV4(_ packet: [UInt8], length: ssize_t, sequence: UInt16) -> Bool {
        func matchesAt(_ offset: Int) -> Bool {
            guard length >= ssize_t(offset + 8) else { return false }
            guard packet[offset] == 0, packet[offset + 1] == 0 else { return false }
            let seq = (UInt16(packet[offset + 6]) << 8) | UInt16(packet[offset + 7])
            return seq == sequence
        }
        if matchesAt(0) { return true }
        // IPv4-заголовок: старшие 4 бита байта 0 содержат версию (4), младшие — IHL в 32-битных словах.
        if length >= 20, (packet[0] & 0xF0) == 0x40 {
            let ihl = Int(packet[0] & 0x0F) * 4
            if ihl >= 20, matchesAt(ihl) { return true }
        }
        return false
    }

    nonisolated private static func isICMPEchoReplyV6(_ packet: [UInt8], length: ssize_t, sequence: UInt16) -> Bool {
        guard length >= 8 else { return false }
        guard packet[0] == 129, packet[1] == 0 else { return false }
        let seq = (UInt16(packet[6]) << 8) | UInt16(packet[7])
        return seq == sequence
    }

    /// RFC 2460 pseudo-header + ICMPv6, checksum field zero.
    nonisolated private static func icmp6Checksum(src: in6_addr, dst: in6_addr, icmpPacket: [UInt8]) -> UInt16 {
        var pseudo: [UInt8] = []
        withUnsafeBytes(of: src) { pseudo.append(contentsOf: $0) }
        withUnsafeBytes(of: dst) { pseudo.append(contentsOf: $0) }
        var lenBE = UInt32(icmpPacket.count).bigEndian
        withUnsafeBytes(of: &lenBE) { pseudo.append(contentsOf: $0) }
        pseudo.append(0)
        pseudo.append(0)
        pseudo.append(0)
        pseudo.append(58) // IPPROTO_ICMPV6
        let combined = pseudo + icmpPacket
        return internetChecksum(combined)
    }

    nonisolated private static func internetChecksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        var i = 0
        while i + 1 < bytes.count {
            let word = (UInt16(bytes[i]) << 8) | UInt16(bytes[i + 1])
            sum += UInt32(word)
            i += 2
        }
        if i < bytes.count {
            sum += UInt32(UInt16(bytes[i]) << 8)
        }
        while (sum >> 16) != 0 {
            sum = (sum & 0xFFFF) + (sum >> 16)
        }
        return ~UInt16(sum & 0xFFFF)
    }
}
