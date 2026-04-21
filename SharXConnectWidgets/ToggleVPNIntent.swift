import AppIntents
import SharXCore

/// Тонкий shim: сам тип `ToggleVPNIntent` (он же `SharXVPNToggleIntent`) живёт
/// в `SharXCore`, потому что по рекомендации Apple Live Activity нельзя
/// запускать из процесса widget-extension — intent должен быть частью
/// main-app'овой бинарки и конформить `LiveActivityIntent`, чтобы iOS
/// выполнял его именно в процессе приложения. Подробности — в комментарии
/// над `SharXVPNToggleIntent`.
///
/// Алиас оставлен только ради обратной совместимости с `VPNControlWidget`
/// и прочими внутренними ссылками. Новый код использует `SharXVPNToggleIntent`.
@available(iOS 18.0, *)
public typealias ToggleVPNIntent = SharXVPNToggleIntent

/// Тоже alias — провайдер статуса для Control Center виджета перенесён в
/// SharXCore.
@available(iOS 18.0, *)
public typealias VPNControlProvider = SharXVPNControlProvider
