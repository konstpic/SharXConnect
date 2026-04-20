import SharXCore
import SwiftUI

struct RoutingImportConfirmView: View {
    let profile: RoutingProfile
    var onConfirm: () -> Void
    var onCancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                SharXSettingsCard(title: nil) {
                    Text("routing.import.note")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "routing.import.section_profile")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.md) {
                        labeled(String(localized: "routing.import.field.name"), value: profile.name.isEmpty ? String(localized: "common.em_dash") : profile.name)
                        labeled(String(localized: "routing.import.field.global_proxy"), value: profile.globalProxy ? String(localized: "common.yes") : String(localized: "common.no"))

                        VStack(alignment: .leading, spacing: 6) {
                            Text("routing.chain.order_title")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            RouteOrderMiniChainView(routeOrder: profile.routeOrder)
                            if let perm = RouteOrderStep.parsePermutation(profile.routeOrder), !profile.routeOrder.isEmpty {
                                Text(RouteOrderStep.humanSentence(steps: perm))
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        labeled(String(localized: "routing.import.field.domain_strategy"), value: profile.domainStrategy.isEmpty ? String(localized: "common.em_dash") : profile.domainStrategy)

                        if !profile.lastUpdated.isEmpty {
                            labeled(String(localized: "routing.import.field.updated"), value: profile.lastUpdated)
                        }
                    }
                }
            }
            .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
            .padding(.top, SharXTheme.Spacing.sm)
            .padding(.bottom, SharXTheme.Spacing.screenBottom)
        }
        .sharxRoutingScrollSurface()
        .navigationTitle("routing.import.nav")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") {
                    onCancel()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("common.save") {
                    onConfirm()
                }
                .fontWeight(.semibold)
            }
        }
    }

    private func labeled(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.body)
                .foregroundStyle(.primary)
        }
    }
}
