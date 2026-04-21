import Foundation
import SharXCore

/// Собирает строки для очередного баннера в `StatusBannerCenter` по ходу
/// обновления подписки. Формат сообщений подобран так, чтобы поочерёдно
/// рассказать пользователю всю историю: подписка → профиль → гео-файлы.
enum SubscriptionRefreshNotice {
    /// Сообщение, которое показывается сразу, как только пользователь запустил
    /// обновление (до фактического сетевого ответа).
    static func inProgressMessage(for subscriptionName: String) -> String {
        String(format: String(localized: "subscription.refresh.in_progress_fmt"), subscriptionName)
    }

    /// Финальное «Подписка обновлена» с числом серверов.
    static func completedMessage(subscriptionName: String, nodeCount: Int) -> String {
        String(format: String(localized: "subscription.refresh.completed_fmt"), subscriptionName, nodeCount)
    }

    static func routingImportedMessage(
        profileName: String,
        change: SubscriptionRefreshOutcome.RoutingChange,
        becameActive: Bool
    ) -> String {
        let format: String
        switch (change, becameActive) {
        case (.added, true):
            format = String(localized: "subscription.refresh.routing_added_active_fmt_v2")
        case (.added, false):
            format = String(localized: "subscription.refresh.routing_added_fmt_v2")
        case (.updated, true):
            format = String(localized: "subscription.refresh.routing_updated_active_fmt_v2")
        case (.updated, false):
            format = String(localized: "subscription.refresh.routing_updated_fmt_v2")
        }
        return String(format: format, profileName)
    }

    static let geoInProgressMessage = String(localized: "subscription.refresh.geo_in_progress")

    /// `nil`, если реально ничего не обновлялось (файлы уже актуальны) — UI
    /// тогда просто не показывает баннер «обновлены».
    static func geoFinishedMessage(_ update: GeoDataDownloader.Update) -> String? {
        switch (update.geoipDownloaded, update.geositeDownloaded) {
        case (true, true):
            return String(localized: "subscription.refresh.geo_finished_both")
        case (true, false):
            return String(localized: "subscription.refresh.geo_finished_ip")
        case (false, true):
            return String(localized: "subscription.refresh.geo_finished_site")
        default:
            return nil
        }
    }
}
