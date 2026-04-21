import Foundation

// Live Activities недоступны в Mac Catalyst: весь `ActivityKit`-тип
// `ActivityAttributes` помечен `@available(macCatalyst, unavailable)`,
// поэтому собирать его под Catalyst-target нельзя. Оставляем тип только
// для чистого iOS (iPhone/iPad) и чистого macOS (не используется, но не
// мешает), а в widget и main-app свои `#if` уже исключают Catalyst.
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
import ActivityKit

/// Attributes shared between the main app (starts/updates/ends the Live Activity)
/// and the Widget Extension (renders the Dynamic Island / Lock Screen UI).
///
/// `ContentState` is the mutable part – it changes as the VPN tunnel moves between
/// connecting/connected/reasserting/disconnecting. The static part of `attributes`
/// never changes for a single activity instance.
@available(iOS 16.2, *)
public struct SharXVPNActivityAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public enum StatusKind: String, Codable, Hashable, Sendable {
            case connecting
            case connected
            case reasserting
            case disconnecting
        }

        public var subscriptionName: String
        public var serverName: String
        public var statusKind: StatusKind
        /// Time the tunnel first transitioned to `.connected`. Used by the widget to
        /// render a live timer via `Text(date:style:)`.
        public var connectedAt: Date?
        /// `nil` / `true` — Dynamic Island показывается (обратная совместимость
        /// со старыми обновлениями, где флага не было). `false` — пользователь
        /// отключил Dynamic Island, и виджет должен отрендерить пустые
        /// представления в compact/minimal/expanded, чтобы DI не захламлял экран.
        /// Live Activity на Lock Screen при этом остаётся видимой.
        public var showInDynamicIsland: Bool?

        public init(
            subscriptionName: String,
            serverName: String,
            statusKind: StatusKind,
            connectedAt: Date?,
            showInDynamicIsland: Bool? = nil
        ) {
            self.subscriptionName = subscriptionName
            self.serverName = serverName
            self.statusKind = statusKind
            self.connectedAt = connectedAt
            self.showInDynamicIsland = showInDynamicIsland
        }

        /// Эффективное значение — совместимо со старыми энкодами без поля.
        public var dynamicIslandVisible: Bool { showInDynamicIsland ?? true }

        /// Эмодзи-флаг страны, вычисленный из имени сервера (или подписки как
        /// запасного варианта). Computed — не попадает в `Codable`, поэтому:
        /// - старые версии приложения, чей энкод пришёл из push'a, всё ещё
        ///   совместимы;
        /// - виджет всегда видит актуальный флаг сразу после апдейта имени,
        ///   без лишних полей в payload'е активити.
        public var countryFlag: String? {
            CountryFlagResolver.resolve(from: serverName)
                ?? CountryFlagResolver.resolve(from: subscriptionName)
        }
    }

    /// Stable identifier for the session; not displayed.
    public let sessionID: String

    public init(sessionID: String = UUID().uuidString) {
        self.sessionID = sessionID
    }
}

/// Localized labels used by both the main app and the Widget Extension. The
/// lookup intentionally uses `Bundle.module` so widget extensions – whose
/// `Bundle.main` does not contain the main app's `Localizable.xcstrings` –
/// resolve strings correctly instead of falling back to raw keys.
@available(iOS 16.2, *)
public enum SharXVPNActivityLocalization {
    public static func statusLabel(_ kind: SharXVPNActivityAttributes.ContentState.StatusKind) -> String {
        switch kind {
        case .connecting:
            return NSLocalizedString("activity.status.connecting", bundle: .module, comment: "")
        case .connected:
            return NSLocalizedString("activity.status.connected", bundle: .module, comment: "")
        case .reasserting:
            return NSLocalizedString("activity.status.reasserting", bundle: .module, comment: "")
        case .disconnecting:
            return NSLocalizedString("activity.status.disconnecting", bundle: .module, comment: "")
        }
    }
}
#endif

// MARK: - Home Screen widget localization

/// Строки, которые рендерит Home Screen виджет (iOS 18+). Виджет-extension
/// — не SPM-пакет, и в нём `bundle: .module` недоступен; поэтому лукап
/// идёт через SharXCore (SPM), где `Bundle.module` уже указывает на
/// ресурсный bundle со всеми `Localizable.xcstrings`. Для Dynamic Island /
/// Lock Screen используется родственный `SharXVPNActivityLocalization`.
public enum SharXVPNWidgetLocalization {
    /// «Отключено» — состояние, которого нет у Live Activity (LA просто
    /// завершается, когда туннель падает), но которое имеет смысл для
    /// Home Screen виджета: пользователь видит карточку даже когда VPN off.
    public static var statusOff: String {
        NSLocalizedString("widget.home.status.off", bundle: .module, comment: "")
    }

    public static var buttonConnect: String {
        NSLocalizedString("widget.home.button.connect", bundle: .module, comment: "")
    }

    public static var buttonDisconnect: String {
        NSLocalizedString("widget.home.button.disconnect", bundle: .module, comment: "")
    }

    public static var sessionLabel: String {
        NSLocalizedString("widget.home.session_label", bundle: .module, comment: "")
    }

    public static var sessionIdle: String {
        NSLocalizedString("widget.home.session_idle", bundle: .module, comment: "")
    }

    public static var brand: String {
        NSLocalizedString("widget.home.brand", bundle: .module, comment: "")
    }

    public static var displayName: String {
        NSLocalizedString("widget.home.display_name", bundle: .module, comment: "")
    }

    public static var displayDescription: String {
        NSLocalizedString("widget.home.display_description", bundle: .module, comment: "")
    }
}
