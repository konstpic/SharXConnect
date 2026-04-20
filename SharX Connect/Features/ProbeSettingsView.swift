import SwiftUI

struct ProbeSettingsView: View {
    @AppStorage(ServerProbePreferences.methodKey) private var methodRaw: String = ServerProbeService.ProbeMethod.tcpConnect.rawValue
    @AppStorage(ServerProbePreferences.displayStyleKey) private var displayStyleRaw: String = ServerProbeDisplayStyle.latency.rawValue

    private var selectedMethod: Binding<ServerProbeService.ProbeMethod> {
        Binding(
            get: { ServerProbeService.ProbeMethod(rawValue: methodRaw) ?? .tcpConnect },
            set: { methodRaw = $0.rawValue }
        )
    }

    private var selectedDisplayStyle: Binding<ServerProbeDisplayStyle> {
        Binding(
            get: { ServerProbeDisplayStyle(rawValue: displayStyleRaw) ?? .latency },
            set: { displayStyleRaw = $0.rawValue }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                SharXSettingsCard(title: String(localized: "probe.settings.explain.title")) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("probe.settings.explain.not_subscription_url")
                        Text("probe.settings.explain.tcp")
                        Text("probe.settings.explain.icmp")
                        Text("probe.settings.explain.similar")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "probe.settings.method.title")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm) {
                        Picker("probe.settings.method.label", selection: selectedMethod) {
                            Text("probe.settings.method.tcp").tag(ServerProbeService.ProbeMethod.tcpConnect)
                            Text("probe.settings.method.icmp").tag(ServerProbeService.ProbeMethod.icmp)
                        }
                        .pickerStyle(.segmented)
                    }
                }

                SharXSettingsCard(title: String(localized: "probe.settings.display.title")) {
                    Picker("probe.settings.display.label", selection: selectedDisplayStyle) {
                        Text("probe.settings.display.latency").tag(ServerProbeDisplayStyle.latency)
                        Text("probe.settings.display.icons").tag(ServerProbeDisplayStyle.statusIcons)
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
            .padding(.top, SharXTheme.Spacing.sm)
            .padding(.bottom, SharXTheme.Spacing.screenBottom)
        }
        .scrollIndicators(.hidden)
        .sharxScreenBackground()
        .navigationTitle("probe.settings.nav_title")
        .navigationBarTitleDisplayMode(.inline)
    }
}
