import Foundation
import SwiftUI
@preconcurrency import NetworkExtension
import Observation

@Observable
@MainActor
final class VPNManager {
    private(set) var status: NEVPNStatus = .invalid
    private(set) var lastErrorDescription: String?
    /// Момент перехода в `connected`. Сохраняется в `UserDefaults` под ключом
    /// `sessionConnectedAtKey`, чтобы пережить suspension процесса: iOS иногда
    /// заново отдаёт `.invalid` → `.connected` при выходе из suspended, и
    /// таймер на Lock Screen (Live Activity) иначе сбрасывался бы в 00:00.
    private(set) var sessionConnectedAt: Date?

    /// Ключ в `UserDefaults` для персистентности `sessionConnectedAt`.
    /// Записывается как `TimeInterval` (since 1970).
    fileprivate static let sessionConnectedAtKey = "vpn.sessionConnectedAt"

    private let extensionBundleID = "com.sharxapps.connect.SharXPacketTunnel"
    private var manager: NETunnelProviderManager?
    /// Чтобы не дублировать одинаковые строки в журнале при повторных вызовах `applyConnectionStatus`.
    private var lastRecordedVPNStatus: NEVPNStatus?
    /// Не участвует в Observation; иначе макрос не даёт пометить хранилище `nonisolated`.
    @ObservationIgnored
    private var observer: NSObjectProtocol?

    init() {
        // Восстанавливаем дату подключения до первого загруза менеджера:
        // если iOS приостановила процесс и мы перезапускаемся в уже `.connected`
        // состоянии, таймер продолжит с правильного значения.
        if let ts = UserDefaults.standard.object(forKey: Self.sessionConnectedAtKey) as? TimeInterval, ts > 0 {
            self.sessionConnectedAt = Date(timeIntervalSince1970: ts)
        }
        Task { await loadPreference() }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func loadPreference() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            let m = Self.managerMatchingExtension(bundleID: extensionBundleID, in: managers)
                ?? managers.first
                ?? NETunnelProviderManager()
            manager = m
            applyConnectionStatus(m.connection.status)
            observe(m)
        } catch {
            lastErrorDescription = error.localizedDescription
            TunnelActivityLog.shared.record(
                String(format: String(localized: "vpn.manager.load_error_fmt"), error.localizedDescription)
            )
        }
    }

    /// Профиль VPN из настроек с другим `providerBundleIdentifier` (например после смены Bundle ID) ломает подключение — не используем его.
    private static func managerMatchingExtension(bundleID: String, in managers: [NETunnelProviderManager]) -> NETunnelProviderManager? {
        managers.first { m in
            guard let p = m.protocolConfiguration as? NETunnelProviderProtocol else { return false }
            return p.providerBundleIdentifier == bundleID
        }
    }

    private static func removeManagerFromPreferences(_ m: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            m.removeFromPreferences { err in
                if let err { c.resume(throwing: err) }
                else { c.resume(returning: ()) }
            }
        }
    }

    private static func saveManagerToPreferences(_ m: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            m.saveToPreferences { err in
                if let err { c.resume(throwing: err) }
                else { c.resume(returning: ()) }
            }
        }
    }

    /// Apple's required pattern: после `saveToPreferences` на свежесозданном профиле нужно вызвать
    /// `loadFromPreferences` на ТОМ ЖЕ инстансе, иначе `connection.startVPNTunnel()` на первом
    /// запуске часто молча проваливается (отсюда «первое подключение после переустановки не
    /// работает, а второе сразу взлетает»).
    private static func reloadManagerFromPreferences(_ m: NETunnelProviderManager) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            m.loadFromPreferences { err in
                if let err { c.resume(throwing: err) }
                else { c.resume(returning: ()) }
            }
        }
    }

    private func observe(_ m: NETunnelProviderManager) {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        let connection = m.connection
        observer = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: connection,
            queue: .main
        ) { _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard let m = self.manager else { return }
                self.applyConnectionStatus(m.connection.status)
            }
        }
    }

    private func applyConnectionStatus(_ newStatus: NEVPNStatus) {
        status = newStatus
        if lastRecordedVPNStatus != newStatus {
            lastRecordedVPNStatus = newStatus
            TunnelActivityLog.shared.record("VPN: \(statusLabel)")
        }
        switch newStatus {
        case .connected:
            if sessionConnectedAt == nil {
                let now = Date()
                sessionConnectedAt = now
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.sessionConnectedAtKey)
            }
        case .disconnected:
            // Только явное `.disconnected` означает конец сессии. `.invalid`
            // может прилететь при suspend/resume приложения, когда менеджер
            // временно не загружен — сбрасывать дату в этом случае нельзя,
            // иначе следующий `.connected` даст свежую `Date()` и перезапустит
            // таймер Live Activity на Lock Screen с нуля.
            sessionConnectedAt = nil
            UserDefaults.standard.removeObject(forKey: Self.sessionConnectedAtKey)
        case .invalid:
            // Менеджер не загружен или профиль удалён извне. Дату держим —
            // либо загрузка подтвердит `.connected` и всё продолжится, либо
            // придёт явный `.disconnected` и мы её почистим.
            break
        default:
            break
        }
    }

    func ensureProfileConfigured() async throws {
        try Self.throwIfSimulatorVPNUnsupported()
        var managers = try await NETunnelProviderManager.loadAllFromPreferences()
        for m in managers {
            guard let p = m.protocolConfiguration as? NETunnelProviderProtocol else { continue }
            if p.providerBundleIdentifier != extensionBundleID {
                try await Self.removeManagerFromPreferences(m)
            }
        }
        managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let existing = Self.managerMatchingExtension(bundleID: extensionBundleID, in: managers)
        let m = existing ?? NETunnelProviderManager()
        let isNewProfile = (existing == nil)

        // Переиспользуем существующий `NETunnelProviderProtocol`. Создание нового инстанса
        // и присваивание его в `protocolConfiguration` на каждом `Connect` заставляло iOS
        // видеть «другой конфиг» и бить по активной сессии `stopTunnel/startTunnel` — это и
        // был stop/start‑шторм в логах туннеля при обычном нажатии «Подключить».
        let proto = (m.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
        var needsSave = isNewProfile || m.protocolConfiguration !== proto

        if proto.providerBundleIdentifier != extensionBundleID {
            proto.providerBundleIdentifier = extensionBundleID
            needsSave = true
        }
        if proto.serverAddress != "SharX" {
            proto.serverAddress = "SharX"
            needsSave = true
        }
        if m.protocolConfiguration !== proto {
            m.protocolConfiguration = proto
            needsSave = true
        }
        if m.localizedDescription != "SharX Connect" {
            m.localizedDescription = "SharX Connect"
            needsSave = true
        }
        if !m.isEnabled {
            m.isEnabled = true
            needsSave = true
        }
        // Явно выключаем On Demand, иначе iOS может автоподнимать профиль после ручного disconnect.
        if m.isOnDemandEnabled {
            m.isOnDemandEnabled = false
            needsSave = true
        }
        if !(m.onDemandRules?.isEmpty ?? true) {
            m.onDemandRules = []
            needsSave = true
        }

        if needsSave {
            try await Self.saveManagerToPreferences(m)
            // Apple-recommended: после save нужно reload на ТОМ ЖЕ инстансе. Без этого
            // `connection.startVPNTunnel()` на свежем профиле часто проваливается
            // (классический баг «первый старт после установки не работает»).
            try await Self.reloadManagerFromPreferences(m)
        }
        manager = m
        observe(m)
        applyConnectionStatus(m.connection.status)
    }

    func connect() async throws {
        try Self.throwIfSimulatorVPNUnsupported()
        if manager == nil {
            try await ensureProfileConfigured()
        }
        guard let m = manager else {
            throw NSError(
                domain: "VPNManager",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "vpn.manager.no_manager")]
            )
        }
        // Если уже подключены / подключаемся — ничего не делаем. Повторный stop+start
        // на активной сессии раньше бил по extension: в логах это выглядело как
        // `stopTunnel reason 1 → utun fd N → LibXray started` в цикле после КАЖДОГО
        // нажатия «Подключить» (в т.ч. случайного/двойного тапа).
        let st = m.connection.status
        switch st {
        case .connected, .connecting, .reasserting:
            applyConnectionStatus(st)
            return
        default:
            break
        }
        try m.connection.startVPNTunnel()
        applyConnectionStatus(m.connection.status)
    }

    func disconnect() async {
        // Снимаем наблюдатель ПЕРВЫМ: пока мы гасим сессию, iOS шлёт серию
        // .disconnecting/.disconnected статусов — без этого Observation мог бы
        // кратковременно вернуть UI в «подключается» и спровоцировать повторный
        // `connectTapped` от случайного ретапа.
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }

        guard let m = manager else {
            lastRecordedVPNStatus = nil
            applyConnectionStatus(.disconnected)
            return
        }

        // 1. СНАЧАЛА останавливаем активную сессию. НЕ вызываем `saveToPreferences`
        //    с `isEnabled = false` на живой сессии — на iOS это гонится со
        //    `stopVPNTunnel()` и в прошлой реализации приводило к тому, что
        //    `stopTunnel reason 1` сразу сменялся новым `utun fd … LibXray started`
        //    (см. логи бага).
        m.connection.stopVPNTunnel()
        for _ in 0 ..< 80 {
            let s = m.connection.status
            if s == .disconnected || s == .invalid { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }

        // 2. Профиль НЕ удаляем: достаточно оставить его установленным — при следующем
        //    подключении `ensureProfileConfigured` увидит его `as is` и не будет
        //    перезаписывать `protocolConfiguration`, поэтому iOS не будет бить по
        //    сессии новым save. Удаление профиля каждый раз также заставляло систему
        //    заново спрашивать у пользователя разрешение на VPN.
        //
        //    On Demand у нас всегда `false` + пустой список правил (см.
        //    `ensureProfileConfigured`), поэтому iOS не поднимет туннель сам.

        lastRecordedVPNStatus = nil
        applyConnectionStatus(.disconnected)

        // 3. Продолжаем наблюдать за тем же профилем, чтобы статус в UI
        //    корректно обновлялся при следующем подключении.
        observe(m)
    }

    /// В Simulator Network Extension почти всегда даёт `NEConfigurationErrorDomain` code 11 («IPC failed»).
    private static func throwIfSimulatorVPNUnsupported() throws {
        #if targetEnvironment(simulator)
        throw NSError(
            domain: "VPNManager",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: String(localized: "vpn.manager.simulator_unsupported")]
        )
        #endif
    }

    var statusLabel: String {
        switch status {
        /// `invalid` — профиль ещё не загружен / начальное состояние; для пользователя то же «не подключено», не «приложение не настроено».
        case .invalid: String(localized: "vpn.status.disconnected")
        case .disconnected: String(localized: "vpn.status.disconnected")
        case .connecting: String(localized: "vpn.status.connecting")
        case .connected: String(localized: "vpn.status.connected")
        case .reasserting: String(localized: "vpn.status.reasserting")
        case .disconnecting: String(localized: "vpn.status.disconnecting")
        @unknown default: String(localized: "vpn.status.unknown")
        }
    }
}
