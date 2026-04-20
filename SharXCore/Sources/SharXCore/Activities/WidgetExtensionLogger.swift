import Foundation

/// Простой append-only логгер для widget-extension процесса.
///
/// Пишет в тот же файл, что и `PacketTunnelProvider` (`tunnelExtensionLogURL`
/// из App Group), потому что главное приложение уже умеет этот файл
/// импортировать в in-app журнал (`TunnelActivityLog.importPersistentExtensionLog`).
/// Благодаря этому ошибки, которые поймал intent из Пункта управления,
/// становятся видимы на экране «Логи и статистика» без отдельных UI-веток.
///
/// Формат строки специально совпадает с форматом PacketTunnel:
/// `[<ISO-8601>] <prefix><message>` — парсер лога в main-app его уже
/// понимает и показывает нормальное время слева от сообщения.
public enum WidgetExtensionLogger {
    /// `ISO8601DateFormatter` в Swift 6 не `Sendable`, поэтому создаём
    /// экземпляр локально при каждом вызове. Для extension-процесса, который
    /// логирует по 3–5 строк за toggle VPN — цена микросекундная.
    /// `prefix` позволяет отделять источник записи в общем файле:
    /// `[widget]`, `[la]`, `[intent]` и т. п.
    public static func log(_ message: String, prefix: String = "[widget] ") {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let url = AppGroupPaths.tunnelExtensionLogURL else { return }
        let iso8601 = ISO8601DateFormatter()
        let line = "[\(iso8601.string(from: Date()))] \(prefix)\(trimmed)\n"
        do {
            _ = try AppGroupPaths.ensureContainer()
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                if let data = line.data(using: .utf8) {
                    try handle.write(contentsOf: data)
                }
            } else {
                try line.write(to: url, atomically: true, encoding: .utf8)
            }
        } catch {
            // Ничего страшного — если App Group недоступен, main-app всё
            // равно не смог бы прочитать это сообщение; молча проглатываем,
            // чтобы не ронять intent при старте/остановке VPN.
        }
    }
}
