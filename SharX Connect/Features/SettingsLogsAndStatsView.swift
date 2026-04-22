import NetworkExtension
import SharXCore
import SwiftUI
import UIKit

/// Сводка по VPN и журнал событий в приложении.
struct SettingsLogsAndStatsView: View {
    @Environment(VPNManager.self) private var vpn
    @Environment(TunnelActivityLog.self) private var activityLog
    // Строку выбранного уровня читают сразу два места: `Picker` (через
    // `$xrayLogLevelRaw`) и `TunnelConfigWriter` при следующей сборке
    // конфига. @AppStorage в App Group shared defaults даёт атомарную
    // видимость из packet tunnel extension без дополнительного IPC.
    @AppStorage(XrayLogLevelPreference.appStorageKey, store: AppGroupPaths.sharedDefaults)
    private var xrayLogLevelRaw: String = XrayLogLevelPreference.default.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                SharXSettingsCard(title: String(localized: "logs.section_level")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                        Picker(selection: $xrayLogLevelRaw) {
                            ForEach(XrayLogLevelPreference.allCases, id: \.rawValue) { level in
                                Text(String(localized: String.LocalizationValue(level.titleKey)))
                                    .tag(level.rawValue)
                            }
                        } label: {
                            Text("logs.level.picker_label")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        Text("logs.level.footnote")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                SharXSettingsCard(title: String(localized: "logs.section_stats")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm) {
                        statRow(title: String(localized: "logs.stat.state"), value: vpn.statusLabel)
                        if vpn.status == .connected, let start = vpn.sessionConnectedAt {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                statRow(
                                    title: String(localized: "logs.stat.uptime"),
                                    value: formatUptime(from: start, to: context.date)
                                )
                            }
                        }
                        let doc = RoutingProfileStore.loadDocument()
                        statRow(
                            title: String(localized: "logs.stat.routing"),
                            value: doc.routingEnabled ? String(localized: "logs.stat.routing_on") : String(localized: "logs.stat.routing_off")
                        )
                        if doc.routingEnabled, let aid = doc.activeProfileId,
                           let name = doc.profiles.first(where: { $0.id == aid })?.name,
                           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        {
                            statRow(title: String(localized: "logs.stat.profile"), value: name)
                        }
                        if let err = vpn.lastErrorDescription, !err.isEmpty {
                            statRow(title: String(localized: "logs.stat.last_error"), value: err)
                        }
                    }
                }

                SharXSettingsCard(title: String(localized: "logs.section_log")) {
                    if activityLog.entries.isEmpty {
                        Text("logs.empty")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(activityLog.entries.enumerated()), id: \.element.id) { index, entry in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.date.formatted(date: .abbreviated, time: .standard))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    Text(entry.message)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                        .textSelection(.enabled)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if index < activityLog.entries.count - 1 {
                                    Divider().opacity(0.35)
                                }
                            }
                        }
                    }
                    Button("logs.clear") {
                        activityLog.clear()
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 8)

                    Button("Reload PacketTunnel log") {
                        activityLog.importPersistentExtensionLog()
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }

                Button {
                    UIPasteboard.general.string = supportSummaryText()
                } label: {
                    Text("logs.copy_summary")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
            .padding(.top, SharXTheme.Spacing.sm)
            .padding(.bottom, SharXTheme.Spacing.screenBottom)
        }
        .scrollIndicators(.hidden)
        .sharxScreenBackground()
        .navigationTitle("logs.nav_title")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            activityLog.importPersistentExtensionLog()
        }
    }

    private func statRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.primary)
        }
    }

    private func formatUptime(from start: Date, to now: Date) -> String {
        let sec = max(0, Int(now.timeIntervalSince(start)))
        let h = sec / 3600
        let m = (sec % 3600) / 60
        let s = sec % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    private func supportSummaryText() -> String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let doc = RoutingProfileStore.loadDocument()
        let profileLine: String = {
            guard doc.routingEnabled, let aid = doc.activeProfileId,
                  let p = doc.profiles.first(where: { $0.id == aid })
            else {
                return String(localized: "logs.summary.profile_empty")
            }
            let n = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if n.isEmpty {
                return String(localized: "logs.summary.profile_empty")
            }
            return String(format: String(localized: "logs.summary.profile_fmt"), n)
        }()
        var lines: [String] = [
            String(format: String(localized: "logs.summary.app_fmt"), v),
            String(format: String(localized: "logs.summary.vpn_fmt"), vpn.statusLabel),
            String(
                format: String(localized: "logs.summary.routing_fmt"),
                doc.routingEnabled ? String(localized: "logs.summary.routing_on") : String(localized: "logs.summary.routing_off")
            ),
            profileLine,
        ]
        if let err = vpn.lastErrorDescription, !err.isEmpty {
            lines.append(String(format: String(localized: "logs.summary.error_fmt"), err))
        }
        lines.append(String(localized: "logs.summary.section_log"))
        lines.append(contentsOf: activityLog.entries.reversed().map(\.message))
        return lines.joined(separator: "\n")
    }
}
