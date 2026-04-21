import SharXCore
import SwiftData
import SwiftUI

struct AddSubscriptionForm: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var urlString: String
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var showQRScanner = false

    private let onDone: () -> Void
    private let refresh = SubscriptionRefreshService()

    init(initialURL: URL? = nil, initialName: String = "", onDone: @escaping () -> Void = {}) {
        _urlString = State(initialValue: initialURL?.absoluteString ?? "")
        _name = State(initialValue: initialName)
        self.onDone = onDone
    }

    var body: some View {
        Form {
            Section {
                TextField("add_subscription.name", text: $name)
                TextField("add_subscription.url", text: $urlString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("add_subscription.section")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            .listRowBackground(Color.clear)

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .sharxDangerBanner()
                        .listRowInsets(
                            EdgeInsets(
                                top: SharXTheme.Spacing.sm,
                                leading: SharXTheme.Spacing.screenHorizontal,
                                bottom: SharXTheme.Spacing.sm,
                                trailing: SharXTheme.Spacing.screenHorizontal
                            )
                        )
                        .listRowBackground(Color.clear)
                }
            }

            Section {
                Button(action: save) {
                    HStack {
                        Spacer()
                        if isSaving {
                            ProgressView()
                                .transition(.scale.combined(with: .opacity))
                        } else {
                            Text("add_subscription.save")
                                .font(.body.weight(.semibold))
                                .transition(.scale.combined(with: .opacity))
                        }
                        Spacer()
                    }
                    .animation(.easeInOut(duration: 0.2), value: isSaving)
                }
                .disabled(isSaving || name.trimmingCharacters(in: .whitespaces).isEmpty || urlString.isEmpty)
            }
            .listRowBackground(Color.clear)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .sharxScreenBackground()
        .navigationTitle("add_subscription.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.close") {
                    onDone()
                    dismiss()
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showQRScanner = true
                } label: {
                    Image(systemName: "qrcode.viewfinder")
                }
                .accessibilityLabel("add_subscription.scan_qr")
            }
        }
        .sheet(isPresented: $showQRScanner) {
            AppThemedSheetRoot {
                NavigationStack {
                    QRCodeScannerView(
                        onCode: { code in
                            showQRScanner = false
                            applyScannedURL(code)
                        },
                        onCancel: {
                            showQRScanner = false
                        }
                    )
                    .ignoresSafeArea()
                    .navigationTitle("qr.title")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("common.close") {
                                showQRScanner = false
                            }
                        }
                    }
                }
            }
        }
    }

    private func applyScannedURL(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = String(localized: "error.qr_empty")
            return
        }
        if let url = URL(string: trimmed), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil {
            urlString = url.absoluteString
            return
        }
        if let parsed = URL(string: trimmed), DeepLinkParser.isSupportedScheme(parsed),
           let add = DeepLinkParser.parseAddSubscription(parsed)
        {
            urlString = add.url.absoluteString
            if let n = add.name, !n.isEmpty { name = n }
            return
        }
        if let url = URL(string: "https://\(trimmed)"), url.host != nil {
            urlString = url.absoluteString
            return
        }
        errorMessage = String(localized: "add_subscription.error.qr_bad")
    }

    private func save() {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespaces)) else {
            errorMessage = String(localized: "add_subscription.error.bad_url")
            return
        }
        isSaving = true
        errorMessage = nil
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let defaultName = String(localized: "subscription.default_name")
        let entity = SubscriptionEntity(
            name: trimmedName.isEmpty ? url.host ?? defaultName : trimmedName,
            sourceURLString: url.absoluteString
        )
        modelContext.insert(entity)
        let banners = StatusBannerCenter.shared
        let subName = entity.effectiveDisplayName
        let groupKey = "refresh-\(entity.id.uuidString)"
        banners.enqueue(
            StatusBannerCenter.Item(
                groupKey: groupKey,
                style: .progress,
                message: SubscriptionRefreshNotice.inProgressMessage(for: subName),
                minDuration: 0.8
            )
        )
        Task {
            do {
                let outcome = try await refresh.refresh(entity, context: modelContext) { event in
                    switch event {
                    case let .routingImported(name, change, becameActive):
                        banners.enqueue(
                            StatusBannerCenter.Item(
                                style: .success,
                                message: SubscriptionRefreshNotice.routingImportedMessage(
                                    profileName: name,
                                    change: change,
                                    becameActive: becameActive
                                ),
                                minDuration: 1.8
                            )
                        )
                    case .geoDownloadStarted:
                        banners.enqueue(
                            StatusBannerCenter.Item(
                                groupKey: "geo-\(entity.id.uuidString)",
                                style: .progress,
                                message: SubscriptionRefreshNotice.geoInProgressMessage,
                                minDuration: 0.8
                            )
                        )
                    case let .geoDownloadFinished(update):
                        if let msg = SubscriptionRefreshNotice.geoFinishedMessage(update) {
                            banners.enqueue(
                                StatusBannerCenter.Item(
                                    groupKey: "geo-\(entity.id.uuidString)",
                                    style: .success,
                                    message: msg,
                                    minDuration: 1.8
                                )
                            )
                        }
                    }
                }
                banners.enqueue(
                    StatusBannerCenter.Item(
                        groupKey: groupKey,
                        style: .success,
                        message: SubscriptionRefreshNotice.completedMessage(
                            subscriptionName: subName,
                            nodeCount: outcome.nodeCount
                        ),
                        minDuration: 1.8
                    )
                )
                await MainActor.run {
                    isSaving = false
                    onDone()
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
