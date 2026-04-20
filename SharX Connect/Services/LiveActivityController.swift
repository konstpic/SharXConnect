import Foundation
import NetworkExtension
import SharXCore
import SwiftUI

// Live Activities есть на iPhone/iPad (iOS 16.2+), но недоступны в Mac Catalyst
// (`ActivityAttributes` помечен `@available(macCatalyst, unavailable)`), поэтому
// импортируем и используем `ActivityKit` только для «чистого» iOS-таргета.
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
#endif

/// Drives a single VPN Live Activity / Dynamic Island instance from the main app.
///
/// Lifecycle:
/// - `.connecting` → start a new activity (if none is active) and update content to `connecting`.
/// - `.connected`/`.reasserting` → update existing activity content.
/// - `.disconnected`/`.invalid` → end activity.
///
/// Gated behind `UserDefaults.liveActivityEnabled`. When the toggle is flipped off
/// while a tunnel is active, any running activity is ended immediately.
@MainActor
final class LiveActivityController {
    static let shared = LiveActivityController()

    /// Keys, которые раньше лежали в `UserDefaults.standard` главного
    /// приложения. Теперь хранятся в App Group (см. `SharXLiveActivityPreferences`),
    /// чтобы их видел и `ToggleVPNIntent` в widget-extension, когда VPN
    /// поднимается из Пункта управления.
    static let liveActivityEnabledDefaultsKey = SharXLiveActivityPreferences.liveActivityEnabledKey
    static let dynamicIslandEnabledDefaultsKey = SharXLiveActivityPreferences.dynamicIslandEnabledKey

    private init() {}

    var isEnabled: Bool { SharXLiveActivityPreferences.isLiveActivityEnabled }

    var isDynamicIslandEnabled: Bool { SharXLiveActivityPreferences.isDynamicIslandEnabled }

    /// Whether the current device/iOS version can host Live Activities at all.
    static var isSystemSupported: Bool {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 16.2, *) {
            return ActivityAuthorizationInfo().areActivitiesEnabled
        }
        #endif
        return false
    }

    /// Call on every VPN status transition. Safe to call with missing names
    /// (fallback placeholders are used so the user always sees something meaningful).
    func apply(
        status: NEVPNStatus,
        subscriptionName: String?,
        serverName: String?,
        connectedAt: Date?
    ) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard #available(iOS 16.2, *) else { return }
        guard isEnabled else {
            endAllIfAny()
            return
        }

        let trimmedSub = (subscriptionName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSrv = (serverName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let displaySub = trimmedSub.isEmpty ? String(localized: "activity.placeholder.subscription") : trimmedSub
        let displaySrv = trimmedSrv.isEmpty ? String(localized: "activity.placeholder.server") : trimmedSrv

        switch status {
        case .connecting:
            startOrUpdate(kind: .connecting, sub: displaySub, srv: displaySrv, connectedAt: nil)
        case .connected:
            // Если вызывающий передал `nil`, НЕ подменяем свежей `Date()`:
            // это перезапустит `Text(timerInterval:)` на Lock Screen с нуля.
            // Читаем текущее значение из активной Live Activity; если её нет —
            // только тогда разрешаем начать с `Date()` как с первого подключения.
            let resolvedConnectedAt = connectedAt ?? currentActivityConnectedAt() ?? Date()
            startOrUpdate(kind: .connected, sub: displaySub, srv: displaySrv, connectedAt: resolvedConnectedAt)
        case .reasserting:
            startOrUpdate(kind: .reasserting, sub: displaySub, srv: displaySrv, connectedAt: connectedAt ?? currentActivityConnectedAt())
        case .disconnecting:
            startOrUpdate(kind: .disconnecting, sub: displaySub, srv: displaySrv, connectedAt: connectedAt ?? currentActivityConnectedAt())
        case .disconnected, .invalid:
            // `.invalid` здесь не означает «отключили» — это обычно «менеджер
            // не загружен». Но Live Activity без актуального статуса теряет
            // смысл, поэтому снимаем её; при возврате к `.connected` iOS
            // увидит существующий `connectedAt` из активной сессии либо
            // получит корректную дату через `VPNManager.sessionConnectedAt`.
            endAllIfAny()
        @unknown default:
            break
        }
        #endif
    }

    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    @available(iOS 16.2, *)
    private func currentActivityConnectedAt() -> Date? {
        Activity<SharXVPNActivityAttributes>.activities.first?.content.state.connectedAt
    }
    #endif

    /// Called when the user flips the setting toggle off – immediately tears
    /// down any active activity so the Dynamic Island clears.
    func stopBecauseDisabled() {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard #available(iOS 16.2, *) else { return }
        endAllIfAny()
        #endif
    }

    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    @available(iOS 16.2, *)
    private func startOrUpdate(
        kind: SharXVPNActivityAttributes.ContentState.StatusKind,
        sub: String,
        srv: String,
        connectedAt: Date?
    ) {
        let state = SharXVPNActivityAttributes.ContentState(
            subscriptionName: sub,
            serverName: srv,
            statusKind: kind,
            connectedAt: connectedAt,
            showInDynamicIsland: isDynamicIslandEnabled
        )
        let existing = Activity<SharXVPNActivityAttributes>.activities.first

        if let existing {
            Task {
                await existing.update(
                    ActivityContent(
                        state: state,
                        staleDate: Calendar.current.date(byAdding: .hour, value: 12, to: Date())
                    )
                )
            }
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        do {
            _ = try Activity<SharXVPNActivityAttributes>.request(
                attributes: SharXVPNActivityAttributes(),
                content: ActivityContent(
                    state: state,
                    staleDate: Calendar.current.date(byAdding: .hour, value: 12, to: Date())
                ),
                pushType: nil
            )
        } catch {
            TunnelActivityLog.shared.record(
                String(format: String(localized: "activity.start_error_fmt"), error.localizedDescription)
            )
        }
    }

    @available(iOS 16.2, *)
    private func endAllIfAny() {
        for activity in Activity<SharXVPNActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
    #endif
}
