// Файл активен на iOS iPhone/iPad **и** на Mac Catalyst. Mac Catalyst —
// это тоже `os(iOS)`, и как раз там SharX Connect живёт вторым таргетом
// (ярлык на Dock'е macOS). Единственное, чего на Mac Catalyst нет —
// ActivityKit (`ActivityAttributes` помечен `@available(macCatalyst,
// unavailable)`), поэтому вызовы `SharXVPNLiveActivityBroker` завёрнуты
// отдельным `#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)`
// guard'ом внутри `perform()`.
//
// На «чистом» macOS (не Catalyst) файл целиком выключен, чтобы
// `swift test` на macOS-хосте собирался без «cannot find
// SharXVPNLiveActivityBroker in scope» — этот таргет в `swift test`
// линкуется как `arm64-apple-macos*` и там intent не нужен.
#if os(iOS)
import AppIntents
import Foundation
@preconcurrency import NetworkExtension

/// App Intent-тумблер VPN для Control Center / Home Screen widget / Shortcuts /
/// Siri. Живёт в `SharXCore`, потому что по рекомендации Apple Live Activity
/// нельзя запускать из процесса widget-extension:
///
/// > When the App Intent is invoked from your Widget it is in a different
/// > process than when invoked from your app. You can’t start a Live Activity
/// > from your Widget process… you will want your Intent to be called from
/// > your app instead.
///
/// Решение: intent конформит `LiveActivityIntent` — iOS при выполнении
/// маршрутизирует его именно в процесс **основного приложения** (пробуждая
/// его в фоне при необходимости), а не в widget-extension. Это единственный
/// документированный способ поднять `Activity.request` по тапу в Пункте
/// управления.
///
/// Чтобы intent был одинаково виден и main-app'у, и widget-extension'у,
/// держим его здесь — оба таргета линкуют SharXCore. Widget-extension всё
/// так же собирает свою metadata (`ControlWidgetToggle(action:)`
/// ссылается на тип), а iOS при диспетче смотрит на `LiveActivityIntent`
/// и переключается на main-app'овую реализацию.
@available(iOS 18.0, *)
public struct SharXVPNToggleIntent: SetValueIntent, LiveActivityIntent {
    public static let title: LocalizedStringResource = "control.vpn.toggle.title"
    public static let description = IntentDescription("control.vpn.toggle.description")

    /// Переключение VPN из Control Center не должно спавнить splash-экран:
    /// хотим, чтобы тумблер отрабатывал «тихо». `LiveActivityIntent`
    /// запускает main-app именно в background — UI не показываем.
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "control.vpn.toggle.value_label")
    public var value: Bool

    public init() {}

    public init(value: Bool) {
        self.value = value
    }

    public func perform() async throws -> some IntentResult {
        WidgetExtensionLogger.log(
            "SharXVPNToggleIntent.perform(value=\(value))",
            prefix: "[intent] "
        )
        let provider = SharXVPNControlProvider.shared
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
            // Мы теперь в main-app'овом процессе — `Activity.request`
            // здесь работает без ограничений. Сразу показываем
            // `.connecting`, затем ждём финальный статус и пушим
            // финальную ContentState (или гасим LA при фейле старта).
            let meta = SharXVPNSessionMetadataStore.load()
            WidgetExtensionLogger.log(
                "metadata loaded: sub=\(meta?.subscriptionName ?? "<nil>") srv=\(meta?.serverName ?? "<nil>")",
                prefix: "[intent] "
            )
            applyLiveActivityIfAvailable(
                statusKind: .connecting,
                subscriptionName: meta?.subscriptionName,
                serverName: meta?.serverName,
                connectedAt: nil
            )
            let final = await provider.awaitFinalStatus(timeoutSeconds: 20)
            WidgetExtensionLogger.log(
                "awaitFinalStatus = \(describe(final))",
                prefix: "[intent] "
            )
            switch final {
            case .connected:
                applyLiveActivityIfAvailable(
                    statusKind: .connected,
                    subscriptionName: meta?.subscriptionName,
                    serverName: meta?.serverName,
                    connectedAt: Date()
                )
            case .reasserting:
                applyLiveActivityIfAvailable(
                    statusKind: .reasserting,
                    subscriptionName: meta?.subscriptionName,
                    serverName: meta?.serverName,
                    connectedAt: nil
                )
            case .disconnecting, .disconnected, .invalid:
                endAllLiveActivitiesIfAvailable()
            case .connecting:
                // Таймаут — основное приложение доработает апдейт,
                // когда юзер его откроет; пока оставляем `.connecting`.
                break
            @unknown default:
                break
            }
        } else {
            try await provider.stopVPN()
            WidgetExtensionLogger.log("stopVPN called", prefix: "[intent] ")
            endAllLiveActivitiesIfAvailable()
        }
        return .result()
    }

    /// Прокси к `SharXVPNLiveActivityBroker.apply`, безопасный для
    /// Mac Catalyst: ActivityKit-брокер живёт под
    /// `#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)`,
    /// поэтому на Catalyst-таргете его просто нет, и звать нечего.
    /// На iOS — обычный делегат к брокеру.
    private func applyLiveActivityIfAvailable(
        statusKind: SharXVPNActivityStatusKindProxy,
        subscriptionName: String?,
        serverName: String?,
        connectedAt: Date?
    ) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        SharXVPNLiveActivityBroker.apply(
            statusKind: statusKind.bridged,
            subscriptionName: subscriptionName,
            serverName: serverName,
            connectedAt: connectedAt
        )
        #endif
    }

    private func endAllLiveActivitiesIfAvailable() {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        SharXVPNLiveActivityBroker.endAll()
        #endif
    }

    private func describe(_ status: NEVPNStatus) -> String {
        switch status {
        case .invalid: return "invalid"
        case .disconnected: return "disconnected"
        case .connecting: return "connecting"
        case .connected: return "connected"
        case .reasserting: return "reasserting"
        case .disconnecting: return "disconnecting"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }
}

/// Read-only проверка состояния VPN — `ControlValueProvider` виджета в
/// Пункте управления зовёт её, чтобы отрисовать «включено/выключено» без
/// обращения к приложению.
@available(iOS 18.0, *)
public enum SharXVPNControlProvider {
    public static let shared = SharXVPNControlProviderImpl()
}

@available(iOS 18.0, *)
public final class SharXVPNControlProviderImpl: Sendable {
    /// Bundle-ID PacketTunnel-extension'а. Должен совпадать со значением
    /// в `VPNManager.extensionBundleID`, иначе при первом показе виджета
    /// мы возьмём «чужой» профиль и тумблер будет всегда off.
    public static let tunnelProviderBundleID = "com.sharxapps.connect.SharXPacketTunnel"

    public init() {}

    public func isConnected() async -> Bool {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            guard let m = firstMatchingManager(in: managers) else { return false }
            let status = m.connection.status
            return status == .connected || status == .connecting || status == .reasserting
        } catch {
            return false
        }
    }

    public func startVPN() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        guard let m = firstMatchingManager(in: managers) else {
            throw SharXVPNControlError.profileNotConfigured
        }
        // `isEnabled` может быть `false`, если пользователь снял галочку в
        // Настройках iOS → VPN. Включаем перед `startVPNTunnel()`, иначе
        // система тихо откажет.
        if !m.isEnabled {
            m.isEnabled = true
            try await saveManager(m)
        }
        try m.connection.startVPNTunnel()
    }

    public func stopVPN() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        guard let m = firstMatchingManager(in: managers) else { return }
        m.connection.stopVPNTunnel()
    }

    /// Ждёт, пока VPN-туннель перейдёт в терминальный статус
    /// (`connected` / `disconnected` / `invalid` / `reasserting`) либо пока
    /// не истечёт `timeoutSeconds`. Нужен для `perform()`: гонка «статус
    /// стал терминальным vs. таймаут» позволяет корректно зарядить
    /// финальную Live Activity из того же процесса, где был стартован туннель.
    public func awaitFinalStatus(timeoutSeconds: TimeInterval) async -> NEVPNStatus {
        let managers = (try? await NETunnelProviderManager.loadAllFromPreferences()) ?? []
        guard let m = firstMatchingManager(in: managers) else {
            return .invalid
        }
        let connection = m.connection
        if isTerminal(connection.status) {
            return connection.status
        }

        return await withTaskGroup(of: NEVPNStatus.self) { group in
            group.addTask { [self] in
                let stream = NotificationCenter.default.notifications(
                    named: .NEVPNStatusDidChange,
                    object: connection
                )
                for await _ in stream {
                    let st = connection.status
                    if self.isTerminal(st) {
                        return st
                    }
                }
                return connection.status
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                return connection.status
            }
            let result = await group.next() ?? .invalid
            group.cancelAll()
            return result
        }
    }

    private func firstMatchingManager(in managers: [NETunnelProviderManager]) -> NETunnelProviderManager? {
        let bundleID = Self.tunnelProviderBundleID
        if let m = managers.first(where: {
            guard let p = $0.protocolConfiguration as? NETunnelProviderProtocol else { return false }
            return p.providerBundleIdentifier == bundleID
        }) {
            return m
        }
        return managers.first
    }

    private func isTerminal(_ status: NEVPNStatus) -> Bool {
        switch status {
        case .connected, .disconnected, .invalid, .reasserting:
            return true
        case .connecting, .disconnecting:
            return false
        @unknown default:
            return true
        }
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

/// Нейтральный «зеркальный» enum для статуса Live Activity, доступный
/// в том числе на Mac Catalyst, где `SharXVPNActivityAttributes` не
/// компилируется (ActivityKit там помечен
/// `@available(macCatalyst, unavailable)`). На iOS-iPhone/iPad
/// `bridged` возвращает «настоящий» `StatusKind`, и брокер запускает
/// Live Activity как обычно; на Mac Catalyst этот enum просто
/// пробрасывается и никуда не используется, т.к. вызовы брокера
/// выключены `#if`-guard'ами.
enum SharXVPNActivityStatusKindProxy {
    case connecting
    case connected
    case reasserting
    case disconnecting

    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    @available(iOS 16.2, *)
    var bridged: SharXVPNActivityAttributes.ContentState.StatusKind {
        switch self {
        case .connecting: return .connecting
        case .connected: return .connected
        case .reasserting: return .reasserting
        case .disconnecting: return .disconnecting
        }
    }
    #endif
}

public enum SharXVPNControlError: LocalizedError {
    case profileNotConfigured

    public var errorDescription: String? {
        switch self {
        case .profileNotConfigured:
            // Локализацию не подтягиваем из SharXCore: эту ошибку юзер
            // увидит разве что при попытке включить тумблер до первого
            // ручного подключения в приложении (очень редкий путь). Main-app
            // сам перекладывает её на свою локализованную строку в логах.
            return "SharX: configure a subscription in the app first."
        }
    }
}

#endif // os(iOS)
