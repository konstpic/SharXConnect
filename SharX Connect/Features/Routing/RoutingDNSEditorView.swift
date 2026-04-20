import SharXCore
import SwiftUI

struct RoutingDNSEditorView: View {
    let profileId: UUID
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    @State private var remoteDNSType = ""
    @State private var remoteDNSDomain = ""
    @State private var remoteDNSIP = ""
    @State private var domesticDNSType = ""
    @State private var domesticDNSDomain = ""
    @State private var domesticDNSIP = ""
    @State private var dnsHostsText = ""
    @State private var saveError: String?

    var body: some View {
        Form {
            Section {
                Text("routing.dns.intro")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                TextField("routing.dns.field_type", text: $remoteDNSType)
                TextField("routing.dns.field_address", text: $remoteDNSDomain)
                    .textInputAutocapitalization(.never)
                TextField("routing.dns.field_ip", text: $remoteDNSIP)
            } header: {
                Text("routing.dns.section_primary")
            }

            Section {
                TextField("routing.dns.field_type", text: $domesticDNSType)
                TextField("routing.dns.field_domain", text: $domesticDNSDomain)
                TextField("routing.dns.field_ip", text: $domesticDNSIP)
            } header: {
                Text("routing.dns.section_secondary")
            }

            Section {
                Text("routing.dns.hosts_hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("", text: $dnsHostsText, axis: .vertical)
                    .lineLimit(4 ... 16)
            } header: {
                Text("routing.dns.static_hosts")
            }

            Section {
                Button("common.save") {
                    save()
                }
                .font(.body.weight(.semibold))
            }
        }
        .sharxRoutingFormSurface()
        .navigationTitle("routing.dns.nav")
        .navigationBarTitleDisplayMode(.inline)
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

    private func load() {
        guard let p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        remoteDNSType = p.remoteDNSType
        remoteDNSDomain = p.remoteDNSDomain
        remoteDNSIP = p.remoteDNSIP
        domesticDNSType = p.domesticDNSType
        domesticDNSDomain = p.domesticDNSDomain
        domesticDNSIP = p.domesticDNSIP
        dnsHostsText = Self.dnsHostsToLines(p.dnsHosts)
    }

    private func save() {
        guard var p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        p.remoteDNSType = remoteDNSType.trimmingCharacters(in: .whitespacesAndNewlines)
        p.remoteDNSDomain = remoteDNSDomain.trimmingCharacters(in: .whitespacesAndNewlines)
        p.remoteDNSIP = remoteDNSIP.trimmingCharacters(in: .whitespacesAndNewlines)
        p.domesticDNSType = domesticDNSType.trimmingCharacters(in: .whitespacesAndNewlines)
        p.domesticDNSDomain = domesticDNSDomain.trimmingCharacters(in: .whitespacesAndNewlines)
        p.domesticDNSIP = domesticDNSIP.trimmingCharacters(in: .whitespacesAndNewlines)
        p.dnsHosts = Self.parseDnsHosts(dnsHostsText)
        do {
            try RoutingProfileStore.updateProfile(p)
            onSaved()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private static func parseDnsHosts(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in text.components(separatedBy: .newlines) {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { continue }
            let parts = t.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            if parts.count == 2 {
                out[String(parts[0])] = String(parts[1])
            }
        }
        return out
    }

    private static func dnsHostsToLines(_ hosts: [String: String]) -> String {
        hosts.sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
            .map { "\($0.key) \($0.value)" }
            .joined(separator: "\n")
    }
}
