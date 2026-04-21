import SharXCore
import SwiftData
import SwiftUI

extension Notification.Name {
    /// Internal app-level bridge for a `sharx://` URL coming from sources other than
    /// the system deep-link pipeline (QR scanner, clipboard paste, etc.). The URL is
    /// passed in `object`; `RootTabView` routes it through the same handler as `onOpenURL`
    /// so routing / add payloads all flow through a single code path.
    static let sharxInternalDeepLinkOpen = Notification.Name("sharx.internal.deepLink.open")
}

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var vpn = VPNManager()
    @State private var pendingAdd: PendingAdd?
    @State private var pendingRouting: PendingRouting?
    @State private var routingImportError: String?

    var body: some View {
        HomeConnectView()
            .environment(vpn)
            .environment(TunnelActivityLog.shared)
            .tint(.accentColor)
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: .sharxInternalDeepLinkOpen)) { note in
            if let url = note.object as? URL {
                handleDeepLink(url)
            }
        }
        .sheet(item: $pendingAdd) { item in
            AppThemedSheetRoot {
                NavigationStack {
                    AddSubscriptionForm(
                        initialURL: item.url,
                        initialName: item.name ?? ""
                    ) {
                        pendingAdd = nil
                    }
                }
            }
        }
        .sheet(item: $pendingRouting) { item in
            AppThemedSheetRoot {
                NavigationStack {
                    RoutingImportConfirmView(profile: item.profile) {
                        do {
                            _ = try RoutingProfileStore.upsert(item.profile)
                            Task.detached { await GeoDataDownloader.update(for: item.profile) }
                            pendingRouting = nil
                        } catch {
                            routingImportError = error.localizedDescription
                            pendingRouting = nil
                        }
                    } onCancel: {
                        pendingRouting = nil
                    }
                }
            }
        }
        .alert("root.error.routing_title", isPresented: Binding(
            get: { routingImportError != nil },
            set: { if !$0 { routingImportError = nil } }
        )) {
            Button("common.ok", role: .cancel) {
                routingImportError = nil
            }
        } message: {
            if let routingImportError {
                Text(routingImportError)
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        if let payload = DeepLinkParser.parseRoutingAddPayload(url) {
            do {
                let profile = try RoutingAnnounceDecoder.decodeProfile(base64Payload: payload)
                pendingRouting = PendingRouting(profile: profile)
            } catch let e as RoutingAnnounceError {
                routingImportError = Self.routingErrorMessage(e)
            } catch {
                routingImportError = error.localizedDescription
            }
            return
        }
        if let parsed = DeepLinkParser.parseAddSubscription(url) {
            pendingAdd = PendingAdd(url: parsed.url, name: parsed.name)
        }
    }

    private static func routingErrorMessage(_ e: RoutingAnnounceError) -> String {
        switch e {
        case .invalidBase64:
            return String(localized: "routing.error.base64")
        case .invalidJSON:
            return String(localized: "routing.error.json")
        case .payloadTooLarge:
            return String(localized: "routing.error.large")
        }
    }
}

struct PendingAdd: Identifiable {
    let id = UUID()
    let url: URL
    let name: String?
}

struct PendingRouting: Identifiable {
    let id = UUID()
    let profile: RoutingProfile
}
