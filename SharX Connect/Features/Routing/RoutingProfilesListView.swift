import SharXCore
import SwiftUI

/// Фон карточки на всю ширину ячейки `List` (включая область индикатора `NavigationLink`).
private struct RoutingProfilesListCardRowBackground: View {
    var body: some View {
        SharXCardBackground(cornerRadius: SharXTheme.Radius.md)
            .padding(.vertical, 6)
            .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
    }
}

/// Список профилей маршрутизации и выбор активного.
struct RoutingProfilesListView: View {
    @State private var document = RoutingProfilesDocument()
    @State private var routingEnabled = true
    @State private var errorMessage: String?
    @State private var confirmRemoveAll = false
    @State private var showNewProfileNamePrompt = false
    @State private var newProfileNameDraft = ""
    @State private var isEditingProfileNames = false
    @State private var profileNameDrafts: [UUID: String] = [:]

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: SharXTheme.Spacing.md) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("routing.toggle_title")
                            .font(SharXTheme.Typography.cardTitle)
                        Text("routing.toggle_subtitle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: SharXTheme.Spacing.sm)
                    Toggle("", isOn: $routingEnabled)
                        .labelsHidden()
                        .tint(.accentColor)
                }
                .padding(.horizontal, SharXTheme.Spacing.cardPaddingH)
                .padding(.vertical, SharXTheme.Spacing.cardPaddingV)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowInsets(rowInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(RoutingProfilesListCardRowBackground())
                .onChange(of: routingEnabled) { _, enabled in
                    persistRoutingEnabled(enabled)
                }
            } header: {
                Text("routing.section.general")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }

            if !routingEnabled {
                Section {
                    Label("routing.disabled_notice", systemImage: "slash.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .symbolRenderingMode(.hierarchical)
                }
                .listRowBackground(Color.clear)
            }

            Section {
                if document.profiles.isEmpty {
                    ContentUnavailableView {
                        Label("routing.empty_title", systemImage: "arrow.triangle.branch")
                    } description: {
                        Text("routing.empty_desc")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, SharXTheme.Spacing.lg)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(document.profiles) { profile in
                        Group {
                            if isEditingProfileNames {
                                HStack(alignment: .center, spacing: SharXTheme.Spacing.sm) {
                                    profileRowMain(profile) {
                                        TextField("subscription_detail.field_name", text: nameDraftBinding(for: profile))
                                            .textFieldStyle(.roundedBorder)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    profileSelectionColumn(for: profile)
                                }
                            } else {
                                NavigationLink {
                                    RoutingProfileHomeView(profileId: profile.id) {
                                        reload()
                                    }
                                } label: {
                                    HStack(alignment: .center, spacing: 6) {
                                        profileRowMain(profile) {
                                            Text(displayProfileName(profile.name))
                                                .font(SharXTheme.Typography.cardTitle)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        profileSelectionColumn(for: profile)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .listRowInsets(profileRowInsets)
                        .listRowSeparator(.hidden)
                        .listRowBackground(RoutingProfilesListCardRowBackground())
                        .swipeActions(edge: .trailing, allowsFullSwipe: !isEditingProfileNames) {
                            Button(role: .destructive) {
                                deleteProfile(profile.id)
                            } label: {
                                Label("common.delete", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                profilesSectionHeader
            }
        }
        .listStyle(.plain)
        .sharxRoutingFormSurface()
        .navigationTitle("routing.nav_title")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "routing.remove_all_title",
            isPresented: $confirmRemoveAll,
            titleVisibility: .visible
        ) {
            Button("routing.remove_all_delete", role: .destructive) {
                removeAllProfiles()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("routing.remove_all_message")
        }
        .onAppear {
            reload()
        }
        .alert("common.error", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("common.ok", role: .cancel) { errorMessage = nil }
        } message: {
            if let errorMessage {
                Text(errorMessage)
            }
        }
        .alert("routing.new_profile_title", isPresented: $showNewProfileNamePrompt) {
            TextField("subscription_detail.field_name", text: $newProfileNameDraft)
            Button("common.create") {
                createProfileWithPromptedName()
            }
            Button("common.cancel", role: .cancel) {
                newProfileNameDraft = ""
            }
        } message: {
            Text("routing.new_profile_message")
        }
    }

    private var profilesSectionHeader: some View {
        HStack(alignment: .center, spacing: SharXTheme.Spacing.sm) {
            Text(isEditingProfileNames ? "routing.section_names" : "routing.section_profiles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Spacer(minLength: 0)
            if isEditingProfileNames {
                Button("common.cancel") {
                    cancelEditingProfileNames()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                Button("common.done") {
                    commitEditingProfileNames()
                }
                .font(.subheadline.weight(.semibold))
            } else {
                Button {
                    newProfileNameDraft = ""
                    showNewProfileNamePrompt = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.title3)
                        .sharxPaletteIcon()
                }
                .buttonStyle(.borderless)
                .tint(.accentColor)
                .accessibilityLabel("routing.new_profile_a11y")

                if !document.profiles.isEmpty {
                    Button {
                        beginEditingProfileNames()
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .symbolRenderingMode(.hierarchical)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .sharxPaletteIcon(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("routing.edit_names_a11y")

                    Menu {
                        Button(role: .destructive) {
                            confirmRemoveAll = true
                        } label: {
                            Label("routing.delete_all_menu", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .symbolRenderingMode(.hierarchical)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .sharxPaletteIcon(.secondary)
                    }
                    .accessibilityLabel("routing.more_actions_a11y")
                }
            }
        }
    }

    private var rowInsets: EdgeInsets {
        EdgeInsets(
            top: 6,
            leading: SharXTheme.Spacing.screenHorizontal,
            bottom: 6,
            trailing: SharXTheme.Spacing.screenHorizontal
        )
    }

    /// Trailing: колонка выбора внутри `label` сразу слева от стрелки `NavigationLink`.
    private var profileRowInsets: EdgeInsets {
        EdgeInsets(
            top: 6,
            leading: SharXTheme.Spacing.screenHorizontal,
            bottom: 6,
            trailing: SharXTheme.Spacing.screenHorizontal + (isEditingProfileNames ? 4 : 10)
        )
    }

    private func displayProfileName(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? String(localized: "settings.profile.unnamed") : t
    }

    private func nameDraftBinding(for profile: RoutingProfile) -> Binding<String> {
        Binding(
            get: { profileNameDrafts[profile.id, default: profile.name] },
            set: { profileNameDrafts[profile.id] = $0 }
        )
    }

    /// Круг выбора: у активного — галочка (или пауза, если маршрутизация выкл.), у остальных — пустой круг, нажатие активирует профиль.
    @ViewBuilder
    private func profileSelectionColumn(for profile: RoutingProfile) -> some View {
        let isActive = document.activeProfileId == profile.id
        Group {
            if isActive {
                Image(systemName: routingEnabled ? "checkmark.circle.fill" : "pause.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(routingEnabled ? Color.accentColor : .secondary)
                    .frame(width: 44, height: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        routingEnabled
                            ? String(localized: "routing.active_vpn_a11y")
                            : String(localized: "routing.active_routing_paused_a11y")
                    )
            } else {
                Button {
                    setActive(profile.id)
                } label: {
                    Image(systemName: "circle")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.tertiary)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("routing.set_active_a11y")
            }
        }
    }

    @ViewBuilder
    private func profileRowMain<Name: View>(
        _ profile: RoutingProfile,
        @ViewBuilder name: () -> Name
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            name()
            if document.activeProfileId == profile.id, !routingEnabled {
                Text("routing.row_routing_off_hint")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.orange)
            }
            RouteOrderMiniChainView(routeOrder: profile.routeOrder)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, SharXTheme.Spacing.cardPaddingH)
        .padding(.vertical, SharXTheme.Spacing.cardPaddingV)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reload() {
        document = RoutingProfileStore.loadDocument()
        routingEnabled = document.routingEnabled
        if isEditingProfileNames {
            var next: [UUID: String] = [:]
            for p in document.profiles {
                next[p.id] = profileNameDrafts[p.id] ?? p.name
            }
            profileNameDrafts = next
        }
    }

    private func beginEditingProfileNames() {
        profileNameDrafts = Dictionary(uniqueKeysWithValues: document.profiles.map { ($0.id, $0.name) })
        isEditingProfileNames = true
    }

    private func cancelEditingProfileNames() {
        isEditingProfileNames = false
        profileNameDrafts = [:]
    }

    private func commitEditingProfileNames() {
        do {
            for p in document.profiles {
                let trimmed = (profileNameDrafts[p.id] ?? p.name).trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed != p.name.trimmingCharacters(in: .whitespacesAndNewlines) {
                    var updated = p
                    updated.name = trimmed
                    try RoutingProfileStore.updateProfile(updated)
                }
            }
            isEditingProfileNames = false
            profileNameDrafts = [:]
            reload()
        } catch {
            errorMessage = error.localizedDescription
            reload()
        }
    }

    private func persistRoutingEnabled(_ enabled: Bool) {
        do {
            try RoutingProfileStore.setRoutingEnabled(enabled)
            reload()
        } catch {
            errorMessage = error.localizedDescription
            reload()
            routingEnabled = document.routingEnabled
        }
    }

    private func setActive(_ id: UUID) {
        do {
            try RoutingProfileStore.setActiveProfile(id: id)
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createProfileWithPromptedName() {
        let trimmed = newProfileNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        newProfileNameDraft = ""
        let nameToStore = trimmed.isEmpty ? String(localized: "routing.new_profile_title") : trimmed
        do {
            _ = try RoutingProfileStore.appendNewProfile(RoutingProfile.newTemplate(name: nameToStore))
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteProfile(_ id: UUID) {
        try? RoutingProfileStore.removeProfile(id: id)
        reload()
    }

    private func removeAllProfiles() {
        do {
            try RoutingProfileStore.remove()
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
