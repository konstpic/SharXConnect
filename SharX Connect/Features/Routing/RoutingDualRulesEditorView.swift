import SharXCore
import SwiftUI

enum RoutingRuleField {
    case proxySites, proxyIP, directSites, directIP, blockSites, blockIP

    func get(_ p: RoutingProfile) -> [String] {
        switch self {
        case .proxySites: return p.proxySites
        case .proxyIP: return p.proxyIP
        case .directSites: return p.directSites
        case .directIP: return p.directIP
        case .blockSites: return p.blockSites
        case .blockIP: return p.blockIP
        }
    }

    func set(_ p: inout RoutingProfile, _ v: [String]) {
        switch self {
        case .proxySites: p.proxySites = v
        case .proxyIP: p.proxyIP = v
        case .directSites: p.directSites = v
        case .directIP: p.directIP = v
        case .blockSites: p.blockSites = v
        case .blockIP: p.blockIP = v
        }
    }
}

/// Два списка: домены и IP в одном экране.
struct RoutingDualRulesEditorView: View {
    let profileId: UUID
    let title: String
    let subtitle: String
    let sitesField: RoutingRuleField
    let ipField: RoutingRuleField
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    @State private var sitesText = ""
    @State private var ipText = ""
    @State private var saveError: String?
    @State private var showGeositePicker = false

    private var offersGeositeCatalog: Bool {
        sitesField == .proxySites || sitesField == .directSites || sitesField == .blockSites
    }

    var body: some View {
        Form {
            Section {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .listRowBackground(Color.clear)

            Section {
                Text("routing.dual.sites_hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if offersGeositeCatalog {
                    Text("routing.dual.catalog_hint")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                TextField("", text: $sitesText, axis: .vertical)
                    .lineLimit(6 ... 24)
            } header: {
                Text("routing.dual.sites_header")
            } footer: {
                Text(String(format: String(localized: "routing.dual.sites_count"), nonEmptyLineCount(sitesText)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Text("routing.dual.ip_hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("", text: $ipText, axis: .vertical)
                    .lineLimit(6 ... 24)
            } header: {
                Text("routing.dual.ip_header")
            } footer: {
                Text(String(format: String(localized: "routing.dual.sites_count"), nonEmptyLineCount(ipText)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("common.save") {
                    save()
                }
                .font(.body.weight(.semibold))
            }
        }
        .sharxRoutingFormSurface()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if offersGeositeCatalog {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showGeositePicker = true
                    } label: {
                        Label("routing.dual.catalog", systemImage: "list.bullet.rectangle")
                    }
                }
            }
        }
        .sheet(isPresented: $showGeositePicker) {
            GeositeCategoryPickerView { tag in
                appendGeositeTag(tag)
            }
        }
        .onAppear {
            load()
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

    private func appendGeositeTag(_ tag: String) {
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let line = "geosite:\(trimmed)"
        if sitesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sitesText = line
        } else if sitesText.hasSuffix("\n") {
            sitesText += line
        } else {
            sitesText += "\n" + line
        }
    }

    private func nonEmptyLineCount(_ text: String) -> Int {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .count
    }

    private func load() {
        guard let p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        sitesText = Self.joinLines(sitesField.get(p))
        ipText = Self.joinLines(ipField.get(p))
    }

    private func save() {
        guard var p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        sitesField.set(&p, Self.splitLines(sitesText))
        ipField.set(&p, Self.splitLines(ipText))
        do {
            try RoutingProfileStore.updateProfile(p)
            onSaved()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private static func splitLines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func joinLines(_ items: [String]) -> String {
        items.joined(separator: "\n")
    }
}
