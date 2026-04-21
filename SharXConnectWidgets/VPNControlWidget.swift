import AppIntents
import SharXCore
import SwiftUI
import WidgetKit

/// Control Widget для iOS 18+: тумблер VPN в Пункте управления (Control
/// Center). Пользователь добавляет его через long-press → «+» в Control
/// Center, там же можно переместить в любое место раскладки.
///
/// Действие — `ToggleVPNIntent`. Текущее состояние загружается асинхронно
/// через `VPNControlProvider.isConnected()`, чтобы при открытии Control
/// Center тумблер сразу показывал реальное состояние без «моргания».
@available(iOS 18.0, *)
struct VPNControlWidget: ControlWidget {
    static let kind: String = "com.sharxapps.connect.VPNControlWidget"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: VPNControlValueProvider()) { isOn in
            ControlWidgetToggle(
                "control.vpn.title",
                isOn: isOn,
                action: ToggleVPNIntent(value: !isOn)
            ) { currentlyOn in
                Label(
                    currentlyOn ? "control.vpn.state.on" : "control.vpn.state.off",
                    systemImage: currentlyOn ? "shield.lefthalf.filled" : "shield.slash"
                )
            }
            .tint(.green)
        }
        .displayName("control.vpn.display_name")
        .description("control.vpn.display_description")
    }
}

/// Источник текущего состояния для Control Widget. iOS вызывает `currentValue()`
/// при первом показе виджета и когда помечает его устаревшим; возвращаемый
/// `Bool` передаётся в рендер как `isOn`.
@available(iOS 18.0, *)
struct VPNControlValueProvider: ControlValueProvider {
    typealias Value = Bool

    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        await VPNControlProvider.shared.isConnected()
    }
}
