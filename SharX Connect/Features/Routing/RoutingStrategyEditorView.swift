import SharXCore
import SwiftUI

struct RoutingStrategyEditorView: View {
    let profileId: UUID
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    @State private var globalViaVPN = true
    @State private var routeOrderCustom = ""
    @State private var useCustomRouteOrder = false
    @State private var chainSteps: [RouteOrderStep] = [.block, .proxy, .direct]
    private static let presetDomainStrategies = ["IPIfNonMatch", "AsIs", "IPOnDemand"]

    @State private var domainStrategyPreset = "IPIfNonMatch"
    @State private var useCustomDomainStrategy = false
    @State private var domainStrategyCustom = ""
    @State private var fakeDNS = false
    @State private var useChunkFiles = true
    @State private var saveError: String?
    @State private var validationBanner: String?
    /// Чтобы жест перетаскивания порядка правил не уходил в прокрутку `ScrollView`.
    @State private var lockRouteOrderScroll = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                SharXSettingsCard(title: nil) {
                    Text("routing.strategy.intro")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "routing.strategy.card_traffic")) {
                    Toggle(isOn: $globalViaVPN) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("routing.strategy.all_vpn")
                                .font(.body.weight(.semibold))
                            Text("routing.strategy.split_hint")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.accentColor)
                }

                SharXSettingsCard(title: String(localized: "routing.strategy.card_rule_order")) {
                    Toggle(isOn: $useCustomRouteOrder) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("routing.strategy.custom_order_text")
                                .font(.body.weight(.semibold))
                            Text("routing.strategy.custom_order_hint")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.accentColor)
                    .onChange(of: useCustomRouteOrder) { _, isCustom in
                        if !isCustom, let parsed = RouteOrderStep.parsePermutation(routeOrderCustom) {
                            chainSteps = parsed
                            validationBanner = nil
                        }
                    }

                    if useCustomRouteOrder {
                        TextField("routing.strategy.field_order_line", text: $routeOrderCustom)
                            .textInputAutocapitalization(.never)
                            .font(.body.monospaced())
                    } else {
                        RouteOrderRulesFlowView(
                            profileId: profileId,
                            steps: $chainSteps,
                            onChildSaved: onSaved,
                            onReorderModeChange: { lockRouteOrderScroll = $0 }
                        )
                            .onChange(of: chainSteps) { _, newSteps in
                                guard newSteps.count == 3 else { return }
                                validationBanner = nil
                            }
                    }
                }

                SharXSettingsCard(title: String(localized: "routing.strategy.card_domain")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.md) {
                        Toggle(isOn: $useCustomDomainStrategy) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("routing.strategy.mode_custom")
                                    .font(.body.weight(.semibold))
                                Text("routing.strategy.mode_custom_hint")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(.accentColor)

                        if useCustomDomainStrategy {
                            TextField("routing.strategy.picker_mode", text: $domainStrategyCustom)
                                .textInputAutocapitalization(.never)
                                .font(.body.monospaced())
                        } else {
                            Picker("routing.strategy.picker_mode", selection: $domainStrategyPreset) {
                                Text("IPIfNonMatch").tag("IPIfNonMatch")
                                Text("AsIs").tag("AsIs")
                                Text("IPOnDemand").tag("IPOnDemand")
                            }
                            .pickerStyle(.menu)
                            .accessibilityLabel("routing.strategy.domain_mode_a11y")

                            Text(Self.domainStrategyDetail(domainStrategyPreset))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .animation(.easeInOut(duration: 0.2), value: domainStrategyPreset)
                        }
                    }
                }

                SharXSettingsCard(title: String(localized: "routing.strategy.card_extra")) {
                    Toggle("routing.strategy.fake_dns", isOn: $fakeDNS)
                    Toggle("routing.strategy.use_geo_lists", isOn: $useChunkFiles)
                    Text("routing.strategy.geo_hint")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }

                if let validationBanner {
                    Text(validationBanner)
                        .sharxDangerBanner()
                }

                Button {
                    save()
                } label: {
                    Text("routing.strategy.save")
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
        .scrollDisabled(lockRouteOrderScroll)
        .sharxRoutingScrollSurface()
        .navigationTitle("routing.strategy.nav")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            load()
        }
        .onDisappear {
            lockRouteOrderScroll = false
        }
        .alert("common.error", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("common.ok", role: .cancel) { saveError = nil }
        } message: {
            if let saveError {
                Text(saveError)
            }
        }
    }

    private func effectiveDomainStrategy() -> String {
        if useCustomDomainStrategy {
            return domainStrategyCustom.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return domainStrategyPreset
    }

    private static func domainStrategyDetail(_ s: String) -> String {
        switch s {
        case "IPIfNonMatch":
            return String(localized: "routing.strategy.domain_detail.ipif_non_match")
        case "AsIs":
            return String(localized: "routing.strategy.domain_detail.as_is")
        case "IPOnDemand":
            return String(localized: "routing.strategy.domain_detail.ip_on_demand")
        default:
            return ""
        }
    }

    private func effectiveRouteOrder() -> String {
        if useCustomRouteOrder {
            return routeOrderCustom.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard chainSteps.count == 3 else {
            return RouteOrderStep.encode([.block, .proxy, .direct])
        }
        return RouteOrderStep.encode(chainSteps)
    }

    private func load() {
        guard let p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        globalViaVPN = p.globalProxy
        fakeDNS = p.fakeDNS
        useChunkFiles = p.useChunkFiles
        let rawDS = p.domainStrategy.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveDS = rawDS.isEmpty ? "IPIfNonMatch" : rawDS
        if Self.presetDomainStrategies.contains(effectiveDS) {
            useCustomDomainStrategy = false
            domainStrategyPreset = effectiveDS
            domainStrategyCustom = ""
        } else {
            useCustomDomainStrategy = true
            domainStrategyCustom = effectiveDS
            domainStrategyPreset = "IPIfNonMatch"
        }
        let ro = p.routeOrder.trimmingCharacters(in: .whitespacesAndNewlines)
        if let perm = RouteOrderStep.parsePermutation(ro) {
            chainSteps = perm
            useCustomRouteOrder = false
            routeOrderCustom = ""
        } else if !ro.isEmpty {
            useCustomRouteOrder = true
            routeOrderCustom = ro
        } else {
            chainSteps = [.block, .proxy, .direct]
            useCustomRouteOrder = false
            routeOrderCustom = ""
        }
    }

    private func save() {
        validationBanner = nil
        let order = effectiveRouteOrder()
        if useCustomRouteOrder, order.isEmpty {
            validationBanner = String(localized: "routing.strategy.validation_empty_order")
            return
        }

        guard var p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        p.globalProxy = globalViaVPN
        p.routeOrder = order
        let ds = effectiveDomainStrategy()
        if ds.isEmpty {
            validationBanner = String(localized: "routing.strategy.validation_empty_domain")
            return
        }
        p.domainStrategy = ds
        p.fakeDNS = fakeDNS
        p.useChunkFiles = useChunkFiles
        do {
            try RoutingProfileStore.updateProfile(p)
            onSaved()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
