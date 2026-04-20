import SharXCore
import SwiftUI

/// Меню разделов внутри одного профиля.
struct RoutingProfileHomeView: View {
    let profileId: UUID
    var onChange: () -> Void = {}

    @State private var snapshot: RoutingProfile?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                if let snap = snapshot {
                    SharXSettingsCard(title: String(localized: "routing.home.card.summary")) {
                        VStack(alignment: .leading, spacing: SharXTheme.Spacing.md) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("routing.chain.order_title")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .textCase(.uppercase)
                                RouteOrderMiniChainView(routeOrder: snap.routeOrder)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Divider().opacity(0.25)
                            metricRow(title: String(localized: "routing.home.metric.vpn"), value: snap.proxySites.count + snap.proxyIP.count)
                            metricRow(title: String(localized: "routing.home.metric.direct"), value: snap.directSites.count + snap.directIP.count)
                            metricRow(title: String(localized: "routing.home.metric.block"), value: snap.blockSites.count + snap.blockIP.count)
                            Divider().opacity(0.25)
                            HStack(spacing: SharXTheme.Spacing.sm) {
                                pill(snap.fakeDNS ? String(localized: "routing.strategy.fake_dns") : nil, active: snap.fakeDNS)
                                pill(snap.useChunkFiles ? String(localized: "routing.home.pill_lists") : nil, active: snap.useChunkFiles)
                            }
                        }
                    }
                }

                SharXSettingsCard(title: String(localized: "routing.home.card.settings")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm) {
                        Text("routing.home.order_hint")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        navCard(
                            title: String(localized: "routing.home.nav.strategy"),
                            subtitle: strategySubtitle,
                            symbol: "arrow.triangle.branch"
                        ) {
                            RoutingStrategyEditorView(profileId: profileId, onSaved: afterChildSave)
                        }
                        navCard(
                            title: String(localized: "routing.home.nav.geo"),
                            subtitle: geoSubtitle,
                            symbol: "globe"
                        ) {
                            RoutingGeoEditorView(profileId: profileId, onSaved: afterChildSave)
                        }
                        navCard(
                            title: String(localized: "routing.home.nav.dns"),
                            subtitle: String(localized: "routing.home.dns.subtitle"),
                            symbol: "network"
                        ) {
                            RoutingDNSEditorView(profileId: profileId, onSaved: afterChildSave)
                        }
                    }
                }
            }
            .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
            .padding(.top, SharXTheme.Spacing.sm)
            .padding(.bottom, SharXTheme.Spacing.screenBottom)
        }
        .sharxRoutingScrollSurface()
        .navigationTitle(profileNavigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            refreshAll()
        }
    }

    private var profileNavigationTitle: String {
        guard let snap = snapshot else { return String(localized: "routing.home.nav.profile") }
        let t = snap.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? String(localized: "routing.home.nav.profile") : t
    }

    private var strategySubtitle: String {
        guard let s = snapshot else { return String(localized: "routing.home.strategy.subtitle_fallback") }
        if let perm = RouteOrderStep.parsePermutation(s.routeOrder) {
            return RouteOrderStep.humanSentence(steps: perm)
        }
        return s.routeOrder.isEmpty ? String(localized: "routing.home.route.default") : String(localized: "routing.home.route.custom")
    }

    private var geoSubtitle: String {
        guard let s = snapshot else { return String(localized: "routing.home.geo.add_links") }
        let hasGeo = !s.geoipURL.isEmpty || !s.geositeURL.isEmpty
        return hasGeo ? String(localized: "routing.home.geo.links_set") : String(localized: "routing.home.geo.add_links")
    }

    private func pill(_ text: String?, active: Bool) -> some View {
        Group {
            if let text, active {
                Text(text)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.18))
                    .clipShape(Capsule())
            }
        }
    }

    private func metricRow(title: String, value: Int) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(value)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
        }
    }

    private func navCard<Destination: View>(
        title: String,
        subtitle: String,
        symbol: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: SharXTheme.Spacing.md) {
                Image(systemName: symbol)
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint)
                    .frame(width: 36, alignment: .center)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .sharxPaletteIcon(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func afterChildSave() {
        onChange()
        refreshAll()
    }

    private func refreshAll() {
        let doc = RoutingProfileStore.loadDocument()
        snapshot = doc.profiles.first { $0.id == profileId }
    }
}
