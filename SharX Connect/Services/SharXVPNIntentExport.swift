import AppIntents
import SharXCore

/// Чисто служебный файл: `SharXVPNToggleIntent` живёт в SharXCore (чтобы тип
/// одновременно был виден и main-app'у, и widget-extension'у), но чтобы
/// AppIntents Metadata Extractor main-app'а увидел intent и
/// зарегистрировал его в бинарке приложения — нужно, чтобы main-app
/// явно упоминал тип. Без этого iOS при диспетче `LiveActivityIntent`
/// не найдёт реализацию в процессе приложения и свалится на widget-таргет,
/// где `Activity.request` запрещён (→ Live Activity не стартует, если
/// туннель включают из Пункта управления).
///
/// Typealias ниже ни для чего не используется во время работы — нужен
/// только чтобы компилятор затянул тип в main-app модуль.
@available(iOS 18.0, *)
typealias _SharXVPNToggleIntentExport = SharXVPNToggleIntent
