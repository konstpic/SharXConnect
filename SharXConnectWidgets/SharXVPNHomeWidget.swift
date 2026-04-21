import AppIntents
import SharXCore
import SwiftUI
import WidgetKit

/// Home Screen-виджет для быстрого управления VPN: показывает статус
/// (включён / выключен / в процессе), имя активной подписки и сервер,
/// плюс интерактивный тумблер прямо на экране «Домой».
///
/// Размеры:
/// - `systemSmall`  — одна плитка: иконка статуса + имя страны/сервера + toggle.
/// - `systemMedium` — две плитки: то же + имя подписки и таймер сессии.
/// - `systemLarge`  — четыре плитки: расширенный заголовок, статус, «быстрый
///   toggle» крупной кнопкой и блок с адресом сервера.
///
/// Данные берутся из App Group:
/// - `SharXVPNSessionMetadataStore.load()` — имя подписки/сервера, которые
///   main-app пишет при каждом нажатии Connect;
/// - `SharXVPNControlProvider.shared.isConnected()` — актуальный статус
///   `NETunnelProviderManager` из системы;
/// - `CountryFlagResolver.resolve` — флаг страны по имени сервера.
///
/// Toggle-кнопка использует тот же самый `SharXVPNToggleIntent`, что и
/// Control Center-виджет, поэтому она поднимает/гасит туннель через
/// main-app (см. `LiveActivityIntent`-контракт).
@available(iOS 18.0, *)
struct SharXVPNHomeWidget: Widget {
    static let kind: String = "com.sharxapps.connect.SharXVPNHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: SharXVPNHomeWidgetProvider()) { entry in
            SharXVPNHomeWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [
                            Color(red: 0.04, green: 0.05, blue: 0.09),
                            Color(red: 0.11, green: 0.13, blue: 0.19),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName(Text(verbatim: SharXVPNWidgetLocalization.displayName))
        .description(Text(verbatim: SharXVPNWidgetLocalization.displayDescription))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// MARK: - Entry / Timeline Provider

@available(iOS 18.0, *)
struct SharXVPNHomeWidgetEntry: TimelineEntry {
    let date: Date
    let isConnected: Bool
    /// Технически — четыре состояния `NEVPNStatus`, которые мы умеем
    /// отрисовать: `disconnected` / `connecting` / `connected` /
    /// `disconnecting`. `reasserting` маппим на `.connecting`, чтобы
    /// виджет не прыгал между цветами при переподключении.
    let status: Status
    let subscriptionName: String
    let serverName: String
    let countryFlag: String?
    let connectedAt: Date?

    enum Status: String, Sendable {
        case disconnected
        case connecting
        case connected
        case disconnecting
    }

    static let placeholder = SharXVPNHomeWidgetEntry(
        date: Date(),
        isConnected: false,
        status: .disconnected,
        subscriptionName: "SharX",
        serverName: "—",
        countryFlag: nil,
        connectedAt: nil
    )

    static let sampleConnected = SharXVPNHomeWidgetEntry(
        date: Date(),
        isConnected: true,
        status: .connected,
        subscriptionName: "SharX Premium",
        serverName: "🇩🇪 Frankfurt 1",
        countryFlag: "🇩🇪",
        connectedAt: Date().addingTimeInterval(-1234)
    )
}

@available(iOS 18.0, *)
struct SharXVPNHomeWidgetProvider: TimelineProvider {
    typealias Entry = SharXVPNHomeWidgetEntry

    func placeholder(in context: Context) -> SharXVPNHomeWidgetEntry {
        .placeholder
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (SharXVPNHomeWidgetEntry) -> Void
    ) {
        if context.isPreview {
            completion(.sampleConnected)
            return
        }
        Task {
            completion(await Self.buildEntry(now: Date()))
        }
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<SharXVPNHomeWidgetEntry>) -> Void
    ) {
        Task {
            let now = Date()
            let entry = await Self.buildEntry(now: now)
            // Таймер сессии рендерится через `Text(timerInterval:)`, iOS его
            // обновляет сама — нам достаточно подталкивать snapshot раз в
            // ~5 минут, чтобы состояние туннеля не «застревало» при сценариях,
            // где main-app не успел вызвать `WidgetCenter.reloadAllTimelines()`
            // (например, iOS сбросил PacketTunnel из-за нехватки памяти).
            let refresh = Calendar.current.date(byAdding: .minute, value: 5, to: now) ?? now.addingTimeInterval(300)
            completion(Timeline(entries: [entry], policy: .after(refresh)))
        }
    }

    static func buildEntry(now: Date) async -> SharXVPNHomeWidgetEntry {
        let isConnected = await SharXVPNControlProvider.shared.isConnected()
        let meta = SharXVPNSessionMetadataStore.load()
        let subscription = (meta?.subscriptionName).flatMap(nonEmpty) ?? "SharX"
        let server = (meta?.serverName).flatMap(nonEmpty) ?? "—"
        let flag = CountryFlagResolver.resolve(from: server)
            ?? CountryFlagResolver.resolve(from: subscription)
        let status: SharXVPNHomeWidgetEntry.Status = isConnected ? .connected : .disconnected
        let connectedAt = isConnected ? (meta?.updatedAt ?? now) : nil
        return SharXVPNHomeWidgetEntry(
            date: now,
            isConnected: isConnected,
            status: status,
            subscriptionName: subscription,
            serverName: server,
            countryFlag: flag,
            connectedAt: connectedAt
        )
    }

    private static func nonEmpty(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - Views

@available(iOS 18.0, *)
struct SharXVPNHomeWidgetView: View {
    let entry: SharXVPNHomeWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemSmall:
            SmallLayout(entry: entry)
        case .systemMedium:
            MediumLayout(entry: entry)
        case .systemLarge:
            LargeLayout(entry: entry)
        default:
            SmallLayout(entry: entry)
        }
    }
}

// MARK: - Small

@available(iOS 18.0, *)
private struct SmallLayout: View {
    let entry: SharXVPNHomeWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                StatusDot(status: entry.status)
                Text(localizedStatus(entry.status))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(statusTint(for: entry.status))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 2) {
                if let flag = entry.countryFlag {
                    Text(flag).font(.title3)
                }
                Text(CountryFlagResolver.stripLeadingFlag(from: entry.serverName))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(CountryFlagResolver.stripLeadingFlag(from: entry.subscriptionName))
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            ToggleButton(entry: entry, style: .compact)
        }
        .padding(14)
    }
}

// MARK: - Medium

@available(iOS 18.0, *)
private struct MediumLayout: View {
    let entry: SharXVPNHomeWidgetEntry

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    StatusDot(status: entry.status)
                    Text(localizedStatus(entry.status))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(statusTint(for: entry.status))
                        .lineLimit(1)
                }

                if let flag = entry.countryFlag {
                    Text(flag).font(.title)
                }
                Text(CountryFlagResolver.stripLeadingFlag(from: entry.subscriptionName))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(CountryFlagResolver.stripLeadingFlag(from: entry.serverName))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)

                Spacer(minLength: 0)

                SessionTimer(entry: entry, font: .caption.weight(.semibold))
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 8) {
                Spacer(minLength: 0)
                ToggleButton(entry: entry, style: .full)
            }
        }
        .padding(16)
    }
}

// MARK: - Large

@available(iOS 18.0, *)
private struct LargeLayout: View {
    let entry: SharXVPNHomeWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(verbatim: SharXVPNWidgetLocalization.brand)
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    StatusDot(status: entry.status)
                    Text(localizedStatus(entry.status))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(statusTint(for: entry.status))
                }
            }

            HStack(alignment: .center, spacing: 14) {
                if let flag = entry.countryFlag {
                    Text(flag).font(.system(size: 48))
                } else {
                    Image(systemName: "globe")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(CountryFlagResolver.stripLeadingFlag(from: entry.subscriptionName))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(CountryFlagResolver.stripLeadingFlag(from: entry.serverName))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            Divider().opacity(0.25)

            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: SharXVPNWidgetLocalization.sessionLabel)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                    SessionTimer(entry: entry, font: .title3.weight(.semibold))
                }
                Spacer(minLength: 0)
                ToggleButton(entry: entry, style: .hero)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
    }
}

// MARK: - Shared UI bits

@available(iOS 18.0, *)
private struct StatusDot: View {
    let status: SharXVPNHomeWidgetEntry.Status

    var body: some View {
        Circle()
            .fill(statusTint(for: status))
            .frame(width: 8, height: 8)
            .shadow(color: statusTint(for: status).opacity(0.7), radius: 3)
    }
}

@available(iOS 18.0, *)
private struct SessionTimer: View {
    let entry: SharXVPNHomeWidgetEntry
    let font: Font

    var body: some View {
        if entry.status == .connected, let start = entry.connectedAt {
            Text(timerInterval: start ... .distantFuture, countsDown: false, showsHours: true)
                .monospacedDigit()
                .font(font)
                .foregroundStyle(.white)
        } else {
            Text(verbatim: SharXVPNWidgetLocalization.sessionIdle)
                .font(font)
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}

@available(iOS 18.0, *)
private struct ToggleButton: View {
    enum Style { case compact, full, hero }

    let entry: SharXVPNHomeWidgetEntry
    let style: Style

    var body: some View {
        // Интерактивная кнопка-тумблер: тот же `SharXVPNToggleIntent`,
        // что используется Control Center-виджетом. `value: !entry.isConnected`
        // — целевое состояние («если сейчас off, тапни, чтобы стало on»),
        // а iOS сама спровоцирует main-app запустить туннель и обновить
        // Live Activity (см. `LiveActivityIntent`-контракт).
        Button(intent: SharXVPNToggleIntent(value: !entry.isConnected)) {
            label
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var label: some View {
        switch style {
        case .compact:
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.caption.weight(.bold))
                Text(verbatim: title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(buttonFill, in: Capsule())
        case .full:
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .font(.subheadline.weight(.bold))
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(buttonFill, in: Capsule())
        case .hero:
            HStack(spacing: 10) {
                Image(systemName: iconName)
                    .font(.title3.weight(.bold))
                Text(verbatim: title)
                    .font(.headline)
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(buttonFill, in: Capsule())
        }
    }

    private var title: String {
        entry.isConnected
            ? SharXVPNWidgetLocalization.buttonDisconnect
            : SharXVPNWidgetLocalization.buttonConnect
    }

    private var iconName: String {
        entry.isConnected ? "power.circle.fill" : "power"
    }

    private var buttonFill: some ShapeStyle {
        entry.isConnected
            ? AnyShapeStyle(Color.white.opacity(0.18))
            : AnyShapeStyle(LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.72, blue: 0.38),
                    Color(red: 0.08, green: 0.55, blue: 0.28),
                ],
                startPoint: .top,
                endPoint: .bottom
            ))
    }

    private var accessibilityText: Text {
        Text(verbatim: title)
    }
}

// MARK: - Helpers

@available(iOS 18.0, *)
private func statusTint(for status: SharXVPNHomeWidgetEntry.Status) -> Color {
    switch status {
    case .connected: return .green
    case .connecting: return .yellow
    case .disconnecting: return .orange
    case .disconnected: return .gray
    }
}

@available(iOS 18.0, *)
private func localizedStatus(_ status: SharXVPNHomeWidgetEntry.Status) -> String {
    // Live Activity и Home Screen виджет делят ключи статусов (см.
    // `SharXVPNActivityLocalization`). Плюс локальный `disconnected` —
    // у LA такого состояния нет, она просто завершается.
    switch status {
    case .connected:
        return SharXVPNActivityLocalization.statusLabel(.connected)
    case .connecting:
        return SharXVPNActivityLocalization.statusLabel(.connecting)
    case .disconnecting:
        return SharXVPNActivityLocalization.statusLabel(.disconnecting)
    case .disconnected:
        return SharXVPNWidgetLocalization.statusOff
    }
}
