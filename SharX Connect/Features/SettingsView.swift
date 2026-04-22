import SharXCore
import SwiftUI

/// Корневой экран настроек: маршрутизация и дальнейшие фичи.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sharxColorSchemePreference") private var colorSchemePreferenceRaw: String = SharXColorSchemePreference.automatic.rawValue
    @AppStorage(SharXAccentPalette.storageKey) private var accentPaletteRaw: String = SharXAccentPalette.system.rawValue
    @AppStorage(SharXAppLocalePreference.appStorageKey) private var appLocaleRaw: String = SharXAppLocalePreference.system.rawValue
    @AppStorage(LiveActivityController.liveActivityEnabledDefaultsKey, store: AppGroupPaths.sharedDefaults) private var liveActivityEnabled: Bool = true
    @AppStorage(LiveActivityController.dynamicIslandEnabledDefaultsKey, store: AppGroupPaths.sharedDefaults) private var dynamicIslandEnabled: Bool = true
    @Environment(VPNManager.self) private var vpn
    @State private var activeRoutingName: String?
    @State private var routingGloballyEnabled = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                    SharXSettingsCard(title: nil) {
                        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                            settingsCardSectionTitle("settings.section.appearance")
                            Picker(selection: $colorSchemePreferenceRaw) {
                                ForEach(SharXColorSchemePreference.allCases) { pref in
                                    Text(pref.title).tag(pref.rawValue)
                                }
                            } label: {
                                Text("settings.theme.accessibility")
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .accessibilityLabel(Text("settings.theme.accessibility"))
                        }
                    }

                    SharXSettingsCard(title: nil) {
                        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                            settingsCardSectionTitle("settings.section.palette")
                            SharXAccentPalettePicker(selection: $accentPaletteRaw)
                        }
                    }

                    SharXSettingsCard(title: nil) {
                        NavigationLink {
                            AppLanguageSettingsView(appLocaleRaw: $appLocaleRaw)
                        } label: {
                            HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
                                VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                                    settingsCardSectionTitle("settings.section.language")
                                    Text(SharXAppLocalePreference.resolved(raw: appLocaleRaw).localizedName)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("settings.language.row_subtitle")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .sharxPaletteIcon(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    SharXSettingsCard(title: nil) {
                        NavigationLink {
                            TLSFragmentSettingsView()
                        } label: {
                            HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
                                VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                                    settingsCardSectionTitle("settings.tunnel.title")
                                    Text("settings.tunnel.fragmentation")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("settings.tunnel.fragmentation_sub")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .sharxPaletteIcon(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    SharXSettingsCard(title: nil) {
                        NavigationLink {
                            RoutingProfilesListView()
                                .onDisappear {
                                    refreshRoutingHeader()
                                }
                        } label: {
                            routingLinkLabel
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    SharXSettingsCard(title: nil) {
                        NavigationLink {
                            ProbeSettingsView()
                        } label: {
                            HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
                                VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                                    settingsCardSectionTitle("probe.settings.title")
                                    Text("probe.settings.row.title")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("probe.settings.row.subtitle")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .sharxPaletteIcon(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    SharXSettingsCard(title: nil) {
                        NavigationLink {
                            SettingsURLSchemesView()
                        } label: {
                            HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
                                VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                                    settingsCardSectionTitle("settings.url_schemes.section.title")
                                    Text("settings.url_schemes.row.title")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("settings.url_schemes.row.subtitle")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .sharxPaletteIcon(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    SharXSettingsCard(title: nil) {
                        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                            settingsCardSectionTitle("settings.live_activity.section")
                            Toggle(isOn: $liveActivityEnabled) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("settings.live_activity.toggle_title")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("settings.live_activity.toggle_subtitle")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .onChange(of: liveActivityEnabled) { _, on in
                                if !on {
                                    LiveActivityController.shared.stopBecauseDisabled()
                                } else {
                                    LiveActivityController.shared.apply(
                                        status: vpn.status,
                                        subscriptionName: nil,
                                        serverName: nil,
                                        connectedAt: vpn.sessionConnectedAt
                                    )
                                }
                            }

                            // Отдельный, вложенный тумблер: влияет только на
                            // внешний вид в Dynamic Island. Lock Screen-баннер
                            // остаётся видимым, пока включён родительский флаг.
                            Divider().opacity(0.35)
                            Toggle(isOn: $dynamicIslandEnabled) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("settings.live_activity.dynamic_island_title")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("settings.live_activity.dynamic_island_subtitle")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .disabled(!liveActivityEnabled)
                            .onChange(of: dynamicIslandEnabled) { _, _ in
                                // Перезапушиваем апдейт, чтобы widget получил
                                // новое значение `showInDynamicIsland` в ContentState
                                // без задержки до следующей смены статуса.
                                if liveActivityEnabled {
                                    LiveActivityController.shared.apply(
                                        status: vpn.status,
                                        subscriptionName: nil,
                                        serverName: nil,
                                        connectedAt: vpn.sessionConnectedAt
                                    )
                                }
                            }
                        }
                    }

                    SharXSettingsCard(title: nil) {
                        NavigationLink {
                            SettingsLogsAndStatsView()
                        } label: {
                            HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
                                VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                                    settingsCardSectionTitle("settings.diagnostics.title")
                                    Text("settings.logs_stats")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .sharxPaletteIcon(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    SharXSettingsCard(title: nil) {
                        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                            settingsCardSectionTitle("settings.links.section")
                            VStack(alignment: .leading, spacing: 10) {
                                Link(destination: SettingsSharXConnectLinks.websiteURL) {
                                    Label("settings.links.website", systemImage: "globe")
                                        .font(.subheadline.weight(.semibold))
                                }
                                Link(destination: SettingsSharXConnectLinks.telegramURL) {
                                    Label("settings.links.telegram", systemImage: "paperplane.fill")
                                        .font(.subheadline.weight(.semibold))
                                }
                            }
                        }
                    }

                    SharXSettingsCard(title: nil) {
                        VStack(alignment: .leading, spacing: 0) {
                            NavigationLink {
                                SettingsTermsOfUseView()
                            } label: {
                                settingsDisclosureRow(
                                    titleKey: "settings.offerta.title",
                                    subtitleKey: "settings.offerta.subtitle"
                                )
                            }
                            .buttonStyle(.plain)

                            Divider()
                                .padding(.vertical, SharXTheme.Spacing.sm)

                            NavigationLink {
                                SettingsCoreAndOpenSourceView()
                            } label: {
                                settingsDisclosureRow(
                                    titleKey: "settings.core.title",
                                    subtitleKey: "settings.core.subtitle"
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text(settingsAppVersionLine)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
                .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
                .padding(.top, SharXTheme.Spacing.sm)
                .padding(.bottom, SharXTheme.Spacing.screenBottom)
            }
            .scrollIndicators(.hidden)
            .sharxScreenBackground()
            .navigationTitle(Text("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("settings.close", role: .cancel) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                refreshRoutingHeader()
            }
        }
    }

    private var routingLinkLabel: some View {
        HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
                settingsCardSectionTitle("settings.routing.title")
                VStack(alignment: .leading, spacing: 6) {
                    Text("settings.routing.profiles")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    if !routingGloballyEnabled {
                        Text("settings.routing.off")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let n = activeRoutingName {
                        Text(String(format: String(localized: "settings.routing.profile_fmt"), n))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("settings.routing.none")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .sharxPaletteIcon(.secondary)
        }
    }

    private var settingsAppVersionLine: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        return String(format: String(localized: "settings.version_fmt"), v)
    }

    private func settingsDisclosureRow(titleKey: String.LocalizationValue, subtitleKey: String.LocalizationValue) -> some View {
        HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: titleKey))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(String(localized: subtitleKey))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .sharxPaletteIcon(.secondary)
        }
        .contentShape(Rectangle())
    }

    @Environment(\.sharxPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    private func settingsCardSectionTitle(_ key: String.LocalizationValue) -> some View {
        // Заголовок секции в настройках — дешёвая точка, через которую
        // палитра моментально читается глазом. `system` оставляем в исходном
        // сером, чтобы не ломать нейтральный дефолт.
        let text = Text(String(localized: key))
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.4)
        if palette == .system {
            text.foregroundStyle(.secondary)
        } else {
            text.foregroundStyle(palette.accentColor(colorScheme: colorScheme))
        }
    }

    private func refreshRoutingHeader() {
        let doc = RoutingProfileStore.loadDocument()
        routingGloballyEnabled = doc.routingEnabled
        if doc.routingEnabled,
           let aid = doc.activeProfileId,
           let p = doc.profiles.first(where: { $0.id == aid })
        {
            let trimmed = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
            activeRoutingName = trimmed.isEmpty ? String(localized: "settings.profile.unnamed") : trimmed
        } else {
            activeRoutingName = nil
        }
    }
}

private enum SettingsSharXConnectLinks {
    static let websiteURL = URL(string: "https://sharxconnect.app/")!
    static let telegramURL = URL(string: "https://t.me/sharxconnects")!
}
