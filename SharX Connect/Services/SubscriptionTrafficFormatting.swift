import Foundation
import SwiftUI

/// Парсинг заголовка `subscription-userinfo` панели (Marzban / Remnawave / Happ-like):
/// `upload=<bytes>; download=<bytes>; total=<bytes>; expire=<unix-ts>`.
/// Поля опциональны, `total == 0` по конвенции панелей означает «без лимита».
struct SubscriptionUsage: Equatable, Sendable {
    var upload: Int64?
    var download: Int64?
    var total: Int64?
    var expire: Date?

    var used: Int64? {
        switch (upload, download) {
        case let (u?, d?): return u + d
        case let (u?, nil): return u
        case let (nil, d?): return d
        case (nil, nil): return nil
        }
    }

    /// «Без лимита» по конвенции панелей.
    var isUnlimited: Bool {
        guard let t = total else { return true }
        return t <= 0
    }

    /// Доля использованного (0...1), если есть и used, и total > 0.
    var usedFraction: Double? {
        guard let used, let total, total > 0 else { return nil }
        let f = Double(used) / Double(total)
        return min(max(f, 0), 1)
    }

    static func parse(from raw: String?) -> SubscriptionUsage? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        var usage = SubscriptionUsage()
        var sawAnyKnownField = false
        for segment in raw.split(separator: ";") {
            let pair = segment.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: true)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            guard pair.count == 2 else { continue }
            let key = pair[0].lowercased()
            let value = pair[1]
            switch key {
            case "upload":
                if let n = Int64(value) { usage.upload = n; sawAnyKnownField = true }
            case "download":
                if let n = Int64(value) { usage.download = n; sawAnyKnownField = true }
            case "total":
                if let n = Int64(value) { usage.total = n; sawAnyKnownField = true }
            case "expire":
                if let ts = TimeInterval(value), ts > 1_000_000_000 {
                    usage.expire = Date(timeIntervalSince1970: ts)
                    sawAnyKnownField = true
                }
            default:
                break
            }
        }
        return sawAnyKnownField ? usage : nil
    }
}

/// Форматирует байты: для UI достаточно ``ByteCountFormatter`` с `.binary`.
enum SubscriptionBytesFormatter {
    static func string(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .binary)
    }
}

/// Визуализация `subscription-userinfo`: прогресс-бар `used / total` (если лимит есть),
/// метки «X of Y», expires и fallback «no data» при отсутствии заголовка.
struct SubscriptionUsageView: View {
    let raw: String?

    var body: some View {
        if let usage = SubscriptionUsage.parse(from: raw) {
            content(usage)
        } else {
            Text("subscription.traffic.no_data")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func content(_ u: SubscriptionUsage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let fraction = u.usedFraction, let used = u.used, let total = u.total {
                Text(String(
                    format: String(localized: "subscription.usage.used_of_total_fmt"),
                    SubscriptionBytesFormatter.string(used),
                    SubscriptionBytesFormatter.string(total)
                ))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                ProgressView(value: fraction)
                    .progressViewStyle(.linear)
                    .tint(progressTint(fraction: fraction))
            } else if let used = u.used {
                HStack(spacing: 6) {
                    Text(SubscriptionBytesFormatter.string(used))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text("subscription.usage.unlimited")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if u.isUnlimited {
                Text("subscription.usage.unlimited")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let expire = u.expire {
                Text(String(
                    format: String(localized: "subscription.usage.expires_fmt"),
                    expire.formatted(date: .numeric, time: .omitted)
                ))
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
        }
    }

    /// Цвет прогресса: зелёный < 70 %, оранжевый 70–90 %, красный > 90 %.
    private func progressTint(fraction: Double) -> Color {
        if fraction >= 0.9 { return .red }
        if fraction >= 0.7 { return .orange }
        return .accentColor
    }
}
