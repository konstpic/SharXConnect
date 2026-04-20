import SharXCore
import SwiftUI

/// Выбор тега `geosite:…` из подсказок и (при наличии) кандидатов из `geosite.dat`.
struct GeositeCategoryPickerView: View {
    @Environment(\.dismiss) private var dismiss
    var onPick: (String) -> Void

    @State private var query = ""

    private var geositeURL: URL? {
        AppGroupPaths.geoDataDirectoryURL?.appendingPathComponent("geosite.dat", isDirectory: false)
    }

    private var allTags: [String] {
        GeositeCatalog.tagsForPicker(geositeFileURL: geositeURL)
    }

    private var filtered: [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return allTags }
        return allTags.filter { $0.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let url = geositeURL, FileManager.default.fileExists(atPath: url.path) {
                        Label("routing.geosite.loaded", systemImage: "doc.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Label("routing.geosite.builtin_only", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .symbolRenderingMode(.hierarchical)
                    }
                }
                .listRowBackground(Color.clear)

                ForEach(filtered, id: \.self) { tag in
                    Button {
                        onPick(tag)
                        dismiss()
                    } label: {
                        HStack {
                            Text(tag)
                                .font(.body)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "plus.circle.fill")
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(.tint)
                        }
                    }
                }
            }
            .navigationTitle("routing.geosite.nav")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "common.search")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.close") { dismiss() }
                }
            }
        }
    }
}
