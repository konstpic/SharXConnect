import SharXCore
import SwiftUI

struct RoutingGeoEditorView: View {
    let profileId: UUID
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    @State private var geoipURL = ""
    @State private var geositeURL = ""
    @State private var lastUpdated = ""
    @State private var saveError: String?
    @State private var downloadError: String?
    @State private var isDownloading = false
    @State private var geoipInfo = ""
    @State private var geositeInfo = ""

    var body: some View {
        Form {
            Section {
                Text("routing.geo.intro")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                TextField("routing.geo.field_geoip", text: $geoipURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                TextField("routing.geo.field_geosite", text: $geositeURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                TextField("routing.dns.field_note", text: $lastUpdated)
            } header: {
                Text("routing.geo.section_urls")
            }

            Section {
                if isDownloading {
                    VStack(spacing: SharXTheme.Spacing.sm) {
                        ProgressView()
                            .scaleEffect(1.1)
                        Text("routing.geo.downloading")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, SharXTheme.Spacing.md)
                }
                Button {
                    Task { await downloadBoth() }
                } label: {
                    Label("routing.geo.download_button", systemImage: "arrow.down.circle.fill")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isDownloading || (geoipURL.isEmpty && geositeURL.isEmpty))
            } footer: {
                Text("routing.geo.network_hint")
                    .font(.footnote)
            }

            Section {
                LabeledContent("routing.geo.label_ip_list") {
                    Text(geoipInfo.isEmpty ? String(localized: "common.em_dash") : geoipInfo)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                LabeledContent("routing.geo.label_sites_list") {
                    Text(geositeInfo.isEmpty ? String(localized: "common.em_dash") : geositeInfo)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("routing.geo.section_local")
            }

            Section {
                Button("routing.geo.save_links") {
                    saveProfileFieldsOnly()
                }
                .font(.body.weight(.semibold))
            }
        }
        .sharxRoutingFormSurface()
        .navigationTitle("routing.geo.nav")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            load()
            refreshFileInfo()
        }
        .alert("routing.geo.error_save", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("common.ok", role: .cancel) { saveError = nil }
        } message: {
            if let saveError {
                Text(saveError)
            }
        }
        .alert("routing.geo.error_download", isPresented: Binding(
            get: { downloadError != nil },
            set: { if !$0 { downloadError = nil } }
        )) {
            Button("common.ok", role: .cancel) { downloadError = nil }
        } message: {
            if let downloadError {
                Text(downloadError)
            }
        }
    }

    private func load() {
        guard let p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        geoipURL = p.geoipURL
        geositeURL = p.geositeURL
        lastUpdated = p.lastUpdated
    }

    private func refreshFileInfo() {
        guard let base = AppGroupPaths.geoDataDirectoryURL else {
            geoipInfo = ""
            geositeInfo = ""
            return
        }
        geoipInfo = Self.fileSummary(base.appendingPathComponent("geoip.dat", isDirectory: false))
        geositeInfo = Self.fileSummary(base.appendingPathComponent("geosite.dat", isDirectory: false))
    }

    private static func fileSummary(_ url: URL) -> String {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return String(localized: "routing.geo.no_file")
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let df = ByteCountFormatter()
        df.countStyle = .file
        let mod = (attrs?[.modificationDate] as? Date).map {
            DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short)
        } ?? ""
        return "\(df.string(fromByteCount: size)) · \(mod)"
    }

    private func saveProfileFieldsOnly() {
        guard var p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        p.geoipURL = geoipURL.trimmingCharacters(in: .whitespacesAndNewlines)
        p.geositeURL = geositeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        p.lastUpdated = lastUpdated.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try RoutingProfileStore.updateProfile(p)
            onSaved()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private func downloadBoth() async {
        await MainActor.run {
            isDownloading = true
            downloadError = nil
        }
        defer {
            Task { @MainActor in
                isDownloading = false
                refreshFileInfo()
            }
        }
        do {
            _ = try AppGroupPaths.ensureContainer()
        } catch {
            await MainActor.run { downloadError = error.localizedDescription }
            return
        }
        guard let geoDir = AppGroupPaths.geoDataDirectoryURL else {
            await MainActor.run { downloadError = String(localized: "routing.geo.no_app_dir") }
            return
        }
        do {
            try FileManager.default.createDirectory(at: geoDir, withIntermediateDirectories: true)
        } catch {
            await MainActor.run { downloadError = error.localizedDescription }
            return
        }
        let gip = geoipURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let gsite = geositeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !gip.isEmpty {
            if let err = await Self.download(from: gip, to: geoDir.appendingPathComponent("geoip.dat", isDirectory: false)) {
                await MainActor.run { downloadError = err }
                return
            }
        }
        if !gsite.isEmpty {
            if let err = await Self.download(from: gsite, to: geoDir.appendingPathComponent("geosite.dat", isDirectory: false)) {
                await MainActor.run { downloadError = err }
                return
            }
        }
    }

    private static func download(from urlString: String, to dest: URL) async -> String? {
        guard let url = URL(string: urlString), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return String(localized: "routing.geo.bad_url")
        }
        do {
            let (tmp, response) = try await URLSession.shared.download(from: url)
            if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
                return String(format: String(localized: "routing.geo.http_status_fmt"), http.statusCode)
            }
            let parent = dest.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            // Временный файл из download может быть удалён сразу после возврата API — копируем, не переносим.
            try FileManager.default.copyItem(at: tmp, to: dest)
            try? FileManager.default.removeItem(at: tmp)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
