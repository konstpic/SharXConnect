import Foundation

// Live Activities недоступны на Mac Catalyst: тип `ActivityAttributes`
// помечен `@available(macCatalyst, unavailable)`. На «голом» macOS
// (не-Catalyst) `ActivityKit` формально импортируется через iOSSupport,
// но половина API отсутствует и код не компилится — поэтому явно
// ограничиваем активацию брокера iOS-таргетами (iPhone/iPad), т.е.
// main-app'ом и widget-extension'ом.
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
import ActivityKit
#endif

#if os(iOS) && canImport(WidgetKit)
import WidgetKit
#endif

/// Метаданные «последней известной VPN-сессии».
///
/// Записываются main-app'ом каждый раз, когда пользователь жмёт Connect
/// (в этот момент выбранная подписка и сервер точно актуальны), и
/// читаются widget-extension'ом при срабатывании `ToggleVPNIntent`,
/// потому что Control Center не будит main-app — extension не знает,
/// какую подписку подключать.
///
/// Данные лежат в App Group `UserDefaults` (`AppGroupPaths.sharedDefaults`),
/// чтобы пережить перезапуск процессов и быть видимыми сразу и main-app'у,
/// и любому extension'у.
public struct SharXVPNSessionMetadata: Codable, Sendable {
    public var subscriptionName: String
    public var serverName: String
    public var updatedAt: Date

    public init(subscriptionName: String, serverName: String, updatedAt: Date = Date()) {
        self.subscriptionName = subscriptionName
        self.serverName = serverName
        self.updatedAt = updatedAt
    }
}

public enum SharXVPNSessionMetadataStore {
    /// Версионированный ключ — если поменяется схема, можно безопасно
    /// переехать, не налетев на старые записи от предыдущих билдов.
    public static let defaultsKey = "sharx.liveActivity.sessionMetadata.v1"

    public static func save(_ metadata: SharXVPNSessionMetadata) {
        guard let data = try? JSONEncoder().encode(metadata) else { return }
        AppGroupPaths.sharedDefaults.set(data, forKey: defaultsKey)
        // Home Screen-виджет читает имя подписки/сервера из этого же
        // стора — попросим iOS обновить его timeline, чтобы при смене
        // активной подписки плитка на домашнем экране не показывала
        // устаревший сервер.
        reloadHomeScreenWidget()
    }

    public static func load() -> SharXVPNSessionMetadata? {
        guard let data = AppGroupPaths.sharedDefaults.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(SharXVPNSessionMetadata.self, from: data)
    }

    public static func clear() {
        AppGroupPaths.sharedDefaults.removeObject(forKey: defaultsKey)
        reloadHomeScreenWidget()
    }

    /// Попросить iOS пересобрать timeline Home Screen виджета. Вызывается
    /// каждый раз, когда меняется состояние VPN или метаданные сессии,
    /// чтобы плитка на домашнем экране синхронно показывала актуальный
    /// статус. На не-iOS / без WidgetKit — no-op.
    static func reloadHomeScreenWidget() {
        #if os(iOS) && canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "com.sharxapps.connect.SharXVPNHomeWidget")
        #endif
    }
}

/// Пользовательские флаги Live Activity / Dynamic Island, разделённые между
/// main-app'ом и extension'ами. Ключи специально совпадают с теми, что
/// раньше писались через `@AppStorage` в `UserDefaults.standard` —
/// поведение настроек не меняется, но теперь любое изменение зеркалируется
/// в App Group, и Control Center видит актуальное значение.
public enum SharXLiveActivityPreferences {
    public static let liveActivityEnabledKey = "liveActivityEnabled"
    public static let dynamicIslandEnabledKey = "dynamicIslandEnabled"
    public static let migratedFromStandardKey = "liveActivityEnabled.migratedFromStandard.v1"

    /// Если ключа никогда не трогали — считаем, что фича включена
    /// (backward compatible с поведением до App Group-переезда).
    public static var isLiveActivityEnabled: Bool {
        let d = AppGroupPaths.sharedDefaults
        if d.object(forKey: liveActivityEnabledKey) != nil {
            return d.bool(forKey: liveActivityEnabledKey)
        }
        // Fallback для первого запуска 1.1: если мы тут оказались до прогона
        // миграции (например, пользователь сразу дёрнул тумблер из Пункта
        // управления), читаем из `.standard` — то же поведение, что было в 1.0.
        let std = UserDefaults.standard
        if std.object(forKey: liveActivityEnabledKey) != nil {
            return std.bool(forKey: liveActivityEnabledKey)
        }
        return true
    }

    public static var isDynamicIslandEnabled: Bool {
        let d = AppGroupPaths.sharedDefaults
        if d.object(forKey: dynamicIslandEnabledKey) != nil {
            return d.bool(forKey: dynamicIslandEnabledKey)
        }
        let std = UserDefaults.standard
        if std.object(forKey: dynamicIslandEnabledKey) != nil {
            return std.bool(forKey: dynamicIslandEnabledKey)
        }
        return true
    }

    /// Одноразовая миграция 1.0 → 1.1+: до этого релиза флаги жили в
    /// `UserDefaults.standard` главного приложения и были невидимы для
    /// widget-extension'а. Копируем их в App Group, чтобы `ToggleVPNIntent`
    /// (Пункт управления) читал актуальные значения. Идемпотентно.
    public static func migrateFromStandardIfNeeded() {
        let shared = AppGroupPaths.sharedDefaults
        guard !shared.bool(forKey: migratedFromStandardKey) else { return }
        let std = UserDefaults.standard
        if shared.object(forKey: liveActivityEnabledKey) == nil,
           std.object(forKey: liveActivityEnabledKey) != nil {
            shared.set(std.bool(forKey: liveActivityEnabledKey), forKey: liveActivityEnabledKey)
        }
        if shared.object(forKey: dynamicIslandEnabledKey) == nil,
           std.object(forKey: dynamicIslandEnabledKey) != nil {
            shared.set(std.bool(forKey: dynamicIslandEnabledKey), forKey: dynamicIslandEnabledKey)
        }
        shared.set(true, forKey: migratedFromStandardKey)
    }
}

/// Унифицированный API для запуска/обновления/завершения Live Activity
/// из любого iOS-процесса приложения. В main-app'е дёргается из
/// `LiveActivityController` (по `NEVPNStatusDidChange`), в
/// widget-extension — из `ToggleVPNIntent` (тумблер Пункта управления).
///
/// Разные процессы делят один и тот же bundle-scoped store активностей:
/// extension запустит активность, а main-app в следующий раз, когда
/// пользователь его откроет, увидит её через
/// `Activity<SharXVPNActivityAttributes>.activities.first` и продолжит
/// обновлять — двойных активностей не появится.
//
// Весь брокер доступен только там же, где существует `SharXVPNActivityAttributes`
// (см. `SharXVPNActivityAttributes.swift`): iOS iPhone/iPad. На Mac Catalyst
// `ActivityAttributes` помечен `@available(macCatalyst, unavailable)`, поэтому
// и enum, и его API целиком отсутствуют в Catalyst-бинарнике.
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
@available(iOS 16.2, *)
public enum SharXVPNLiveActivityBroker {
    /// Запустить активность для состояния `.connecting` / `.connected` /
    /// `.reasserting` / `.disconnecting` либо обновить уже существующую.
    /// `nil` для `connectedAt` означает «возьми дату из активной
    /// активности, не перезатирай таймер Lock Screen». Если нет ни
    /// активной, ни переданной даты, а статус = `.connected` — берётся
    /// `Date()`, чтобы начать отсчёт с момента старта.
    public static func apply(
        statusKind: SharXVPNActivityAttributes.ContentState.StatusKind,
        subscriptionName: String?,
        serverName: String?,
        connectedAt: Date?
    ) {
        // Home Screen-виджет хочет знать о любом изменении статуса (в том
        // числе когда LA выключена в настройках), поэтому дёргаем reload
        // ещё до раннего выхода.
        SharXVPNSessionMetadataStore.reloadHomeScreenWidget()

        guard SharXLiveActivityPreferences.isLiveActivityEnabled else {
            WidgetExtensionLogger.log(
                "LA skip: disabled in preferences (\(statusKind.rawValue))",
                prefix: "[la] "
            )
            endAll()
            return
        }

        // Placeholders намеренно не локализуем внутри SharXCore: в обычном
        // сценарии main-app передаёт уже готовые имена, и сюда падают только
        // технические случаи (например, profile без имени). Для них текст
        // нейтральный — любые локализованные варианты main-app'а перезапишут
        // его при следующем update'e.
        let displaySub = normalize(subscriptionName, fallback: "SharX")
        let displaySrv = normalize(serverName, fallback: "—")

        let existing = Activity<SharXVPNActivityAttributes>.activities.first
        let resolvedConnectedAt: Date? = {
            switch statusKind {
            case .connected:
                return connectedAt ?? existing?.content.state.connectedAt ?? Date()
            case .reasserting, .disconnecting:
                return connectedAt ?? existing?.content.state.connectedAt
            case .connecting:
                return nil
            }
        }()

        let state = SharXVPNActivityAttributes.ContentState(
            subscriptionName: displaySub,
            serverName: displaySrv,
            statusKind: statusKind,
            connectedAt: resolvedConnectedAt,
            showInDynamicIsland: SharXLiveActivityPreferences.isDynamicIslandEnabled
        )
        let content = ActivityContent(
            state: state,
            staleDate: Calendar.current.date(byAdding: .hour, value: 12, to: Date())
        )

        if let existing {
            WidgetExtensionLogger.log(
                "LA update (existing): \(statusKind.rawValue) sub=\(displaySub) srv=\(displaySrv)",
                prefix: "[la] "
            )
            Task { await existing.update(content) }
            return
        }

        let info = ActivityAuthorizationInfo()
        guard info.areActivitiesEnabled else {
            WidgetExtensionLogger.log(
                "LA skip: areActivitiesEnabled=false (user disabled Live Activities in Settings / Face ID?)",
                prefix: "[la] "
            )
            return
        }

        do {
            _ = try Activity<SharXVPNActivityAttributes>.request(
                attributes: SharXVPNActivityAttributes(),
                content: content,
                pushType: nil
            )
            WidgetExtensionLogger.log(
                "LA request OK: \(statusKind.rawValue) sub=\(displaySub) srv=\(displaySrv)",
                prefix: "[la] "
            )
        } catch {
            // Сохраняем причину в App Group: main-app покажет её в журнале
            // «Логи и статистика». Частые варианты:
            // - `ActivityAuthorizationError.denied` — пользователь запретил LA;
            // - `unsupported` — отсутствует `NSSupportsLiveActivities` в
            //   `Info.plist` процесса, из которого вызван `request`;
            // - `malformedActivityAttributes` — рассинхрон между main-app и
            //   widget-extension (разные версии SharXCore).
            WidgetExtensionLogger.log(
                "LA request FAILED: \(String(describing: error))",
                prefix: "[la] "
            )
        }
    }

    /// Завершить все активности немедленно (в т.ч. с Lock Screen и Dynamic Island).
    public static func endAll() {
        // Home Screen-виджет тоже должен узнать, что туннель погас —
        // иначе плитка застрянет в «Connected» до следующего timeline-
        // refresh'а (~5 минут).
        SharXVPNSessionMetadataStore.reloadHomeScreenWidget()
        // Один общий `Task` вместо per-activity: так мы не таскаем ссылки
        // на `Activity<...>` между изолятами, что под Swift Concurrency
        // (strict) ломает Sendability.
        Task {
            for activity in Activity<SharXVPNActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private static func normalize(_ raw: String?, fallback: String) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
#endif
