import AppIntents
import Foundation
import NetworkExtension
import SharXCore

/// Переключает VPN прямо из Пункта управления (Control Center widget),
/// Home Screen widget, Shortcuts, Siri и т.п.
///
/// Критично: intent выполняется **внутри extension-процесса** виджетов,
/// поэтому у него НЕТ доступа к `VPNManager` главного приложения. Работаем
/// напрямую с `NETunnelProviderManager.loadAllFromPreferences()` — это API
/// требует entitlement `com.apple.developer.networking.networkextension` и
/// `...networking.vpn.api` на этом таргете (см.
/// `SharXConnectWidgets.entitlements`).
///
/// iOS 18+: используется как действие `ControlWidgetToggle` в
/// `VPNControlWidget`; возвращаемый `value` состояния позволяет системе
/// отрисовать корректное «включено/выключено» без обращения к приложению.
@available(iOS 18.0, *)
struct ToggleVPNIntent: SetValueIntent {
    static var title: LocalizedStringResource = "control.vpn.toggle.title"
    static var description = IntentDescription("control.vpn.toggle.description")

    /// Чтобы переключение не спавнило splash-экран приложения — intent работает
    /// полностью в extension'е.
    static var openAppWhenRun: Bool = false

    @Parameter(title: "control.vpn.toggle.value_label")
    var value: Bool

    init() {}

    init(value: Bool) {
        self.value = value
    }

    func perform() async throws -> some IntentResult {
        WidgetExtensionLogger.log(
            "ToggleVPNIntent.perform(value=\(value))",
            prefix: "[intent] "
        )
        let provider = VPNControlProvider.shared
        if value {
            do {
                try await provider.startVPN()
                WidgetExtensionLogger.log("startVPN OK", prefix: "[intent] ")
            } catch {
                WidgetExtensionLogger.log(
                    "startVPN FAILED: \(String(describing: error))",
                    prefix: "[intent] "
                )
                throw error
            }
            // iOS 16.2+ `Activity.request` доступен из AppIntent-процесса.
            // Это критично для сценария «главное приложение suspended,
            // пользователь тянет тумблер в Пункте управления»: без этого
            // Live Activity не появлялась, потому что main-app-контроллер
            // не получал статус `.connecting`/`.connected` пока приложение
            // не оживёт. Metadata (имя подписки/сервера) пишет main-app
            // в `SharXVPNSessionMetadataStore` каждый раз при выборе.
            if #available(iOS 16.2, *) {
                let meta = SharXVPNSessionMetadataStore.load()
                WidgetExtensionLogger.log(
                    "metadata loaded: sub=\(meta?.subscriptionName ?? "<nil>") srv=\(meta?.serverName ?? "<nil>")",
                    prefix: "[intent] "
                )
                SharXVPNLiveActivityBroker.apply(
                    statusKind: .connecting,
                    subscriptionName: meta?.subscriptionName,
                    serverName: meta?.serverName,
                    connectedAt: nil
                )
            } else {
                WidgetExtensionLogger.log(
                    "LA skip: iOS < 16.2",
                    prefix: "[intent] "
                )
            }
        } else {
            try await provider.stopVPN()
            WidgetExtensionLogger.log("stopVPN called", prefix: "[intent] ")
            if #available(iOS 16.2, *) {
                SharXVPNLiveActivityBroker.endAll()
            }
        }
        return .result()
    }
}

/// Read-only проверка состояния VPN — используется
/// `ControlValueProvider`ом, чтобы Control Center знал, в какой позиции
/// сейчас находится тумблер (включён/выключен) при первом отображении.
@available(iOS 18.0, *)
enum VPNControlProvider {
    static let shared = VPNControlProviderImpl()
}

@available(iOS 18.0, *)
final class VPNControlProviderImpl: Sendable {
    /// Возвращает текущий статус туннеля. Если профиль ещё не настроен
    /// (первый запуск приложения), считаем «выключен».
    func isConnected() async -> Bool {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            guard let m = firstMatchingManager(in: managers) else { return false }
            let status = m.connection.status
            return status == .connected || status == .connecting || status == .reasserting
        } catch {
            return false
        }
    }

    /// Запускает туннель. Если профиль не существует — оставляем пользователю
    /// сообщение и не пытаемся создать его из extension'а (конфигурация
    /// требует выбранной подписки/сервера, что знает только главное приложение).
    func startVPN() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        guard let m = firstMatchingManager(in: managers) else {
            throw VPNControlError.profileNotConfigured
        }
        // `isEnabled` может быть `false` если пользователь снял галочку в
        // Настройках iOS → VPN. Включаем перед `startVPNTunnel()`, иначе
        // система тихо откажет.
        if !m.isEnabled {
            m.isEnabled = true
            try await saveManager(m)
        }
        try m.connection.startVPNTunnel()
    }

    func stopVPN() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        guard let m = firstMatchingManager(in: managers) else { return }
        m.connection.stopVPNTunnel()
    }

    private func firstMatchingManager(in managers: [NETunnelProviderManager]) -> NETunnelProviderManager? {
        let bundleID = VPNControlConstants.tunnelProviderBundleID
        if let m = managers.first(where: {
            guard let p = $0.protocolConfiguration as? NETunnelProviderProtocol else { return false }
            return p.providerBundleIdentifier == bundleID
        }) {
            return m
        }
        // Fallback: самый первый профиль, если matching по bundleID не нашёлся —
        // пользователь мог создать профиль на более старом билде приложения.
        return managers.first
    }

    private func saveManager(_ m: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            m.saveToPreferences { err in
                if let err { c.resume(throwing: err) }
                else { c.resume(returning: ()) }
            }
        }
    }
}

enum VPNControlError: LocalizedError {
    case profileNotConfigured

    var errorDescription: String? {
        switch self {
        case .profileNotConfigured:
            return String(localized: "control.vpn.error.not_configured")
        }
    }
}

enum VPNControlConstants {
    /// Должно совпадать с `extensionBundleID` в `VPNManager`, иначе extension
    /// возьмёт «чужой» профиль из настроек iOS и `startVPNTunnel()` тихо упадёт.
    static let tunnelProviderBundleID = "com.sharxapps.connect.SharXPacketTunnel"
}
