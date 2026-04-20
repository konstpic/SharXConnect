import SharXCore
import SwiftData
import SwiftUI

/// Настройки одной подписки: автообновление и подсказка с панели.
struct SubscriptionSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var entity: SubscriptionEntity

    private static let intervalPresetSeconds: [Int] = [
        300, 900, 1800, 3600, 7200, 14_400, 43_200, 86_400, 604_800,
    ]

    private var intervalChoices: [(seconds: Int, label: String)] {
        var list = Self.intervalPresetSeconds.map {
            (seconds: $0, label: localizedIntervalLabel(seconds: $0))
        }
        if !list.contains(where: { $0.seconds == entity.autoRefreshIntervalSeconds }) {
            let sec = entity.autoRefreshIntervalSeconds
            list.append((seconds: sec, label: localizedIntervalLabel(seconds: sec)))
            list.sort { $0.seconds < $1.seconds }
        }
        return list
    }

    var body: some View {
        Form {
            Section {
                Toggle("subscription.auto_refresh", isOn: $entity.autoRefreshEnabled)
                Picker("subscription_detail.interval", selection: $entity.autoRefreshIntervalSeconds) {
                    ForEach(intervalChoices, id: \.seconds) { item in
                        Text(item.label).tag(item.seconds)
                    }
                }
                if let h = entity.panelProfileUpdateIntervalHours, h > 0 {
                    Text(String(format: String(localized: "subscription_detail.panel_min_hours"), h))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("subscription_detail.section_refresh")
            } footer: {
                Text("subscription_detail.refresh_footer")
            }

            if !entity.hideSourceURL {
                Section {
                    Text(entity.sourceURLString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } header: {
                    Text("subscription_detail.url_section")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .sharxScreenBackground()
        .navigationTitle("subscription_detail.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("common.done") {
                    dismiss()
                }
            }
        }
    }

    private func localizedIntervalLabel(seconds: Int) -> String {
        switch seconds {
        case 300: String(localized: "subscription_detail.interval.300")
        case 900: String(localized: "subscription_detail.interval.900")
        case 1800: String(localized: "subscription_detail.interval.1800")
        case 3600: String(localized: "subscription_detail.interval.3600")
        case 7200: String(localized: "subscription_detail.interval.7200")
        case 14_400: String(localized: "subscription_detail.interval.14400")
        case 43_200: String(localized: "subscription_detail.interval.43200")
        case 86_400: String(localized: "subscription_detail.interval.86400")
        case 604_800: String(localized: "subscription_detail.interval.604800")
        default:
            String(format: String(localized: "subscription_detail.interval.custom_secs"), seconds)
        }
    }
}
