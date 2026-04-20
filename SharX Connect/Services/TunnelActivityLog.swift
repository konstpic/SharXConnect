import Foundation
import Observation
import SharXCore

/// Короткий журнал событий VPN в памяти приложения (для экрана «Логи и статистика»).
@Observable
@MainActor
final class TunnelActivityLog {
    static let shared = TunnelActivityLog()

    struct Entry: Identifiable, Sendable {
        let id: UUID
        let date: Date
        let message: String

        init(date: Date = .now, message: String) {
            self.id = UUID()
            self.date = date
            self.message = message
        }
    }

    private(set) var entries: [Entry] = []
    private let maxEntries = 120
    private let extensionPrefix = "[PacketTunnel] "
    private let xrayPrefix = "[Xray] "

    func record(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        entries.insert(Entry(message: trimmed), at: 0)
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
    }

    func clear() {
        entries.removeAll()
    }

    /// Pulls persistent PacketTunnel logs from App Group file into in-app log.
    func importPersistentExtensionLog() {
        importLog(url: AppGroupPaths.tunnelExtensionLogURL, prefix: extensionPrefix, parser: parsePersistentLogLine)
        importLog(url: AppGroupPaths.xrayErrorLogURL, prefix: xrayPrefix, parser: parseXrayLogLine)
    }

    private func importLog(
        url: URL?,
        prefix: String,
        parser: (String) -> (date: Date, message: String)
    ) {
        guard let url,
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8)
        else {
            return
        }
        let existing = Set(entries.map(\.message))
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard !lines.isEmpty else { return }
        let tail = lines.suffix(120)
        var imported: [Entry] = []
        imported.reserveCapacity(tail.count)
        for line in tail {
            let parsed = parser(line)
            let msg = prefix + parsed.message
            if existing.contains(msg) { continue }
            imported.append(Entry(date: parsed.date, message: msg))
        }
        guard !imported.isEmpty else { return }
        entries = (imported.reversed() + entries).prefix(maxEntries).map { $0 }
    }

    /// Формат строки Xray: `2025/04/20 12:34:56 [Warning] message...`.
    /// Разделитель между датой и уровнем — обычный пробел.
    private func parseXrayLogLine(_ line: String) -> (date: Date, message: String) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count >= 3 else {
            return (.now, trimmed.isEmpty ? line : trimmed)
        }
        let datePart = "\(parts[0]) \(parts[1])"
        let message = String(parts[2])
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"
        if let date = formatter.date(from: datePart) {
            return (date, message)
        }
        return (.now, trimmed)
    }

    private func parsePersistentLogLine(_ line: String) -> (date: Date, message: String) {
        guard let close = line.firstIndex(of: "]"),
              line.first == "[", close > line.startIndex
        else {
            return (.now, line)
        }
        let tsStart = line.index(after: line.startIndex)
        let timestamp = String(line[tsStart ..< close])
        let messageStart = line.index(after: close)
        let message = String(line[messageStart...]).trimmingCharacters(in: .whitespaces)
        if let date = ISO8601DateFormatter().date(from: timestamp) {
            return (date, message)
        }
        return (.now, message.isEmpty ? line : message)
    }
}
