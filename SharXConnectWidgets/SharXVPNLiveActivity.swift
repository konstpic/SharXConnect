import ActivityKit
import SharXCore
import SwiftUI
import WidgetKit

@available(iOS 16.2, *)
struct SharXVPNLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharXVPNActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.35))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            // Пользователь выключил Dynamic Island — возвращаем пустые
            // представления во всех регионах. Lock Screen-баннер при этом
            // продолжает работать через `ActivityConfiguration(for:)` выше.
            // Полностью отключить DI со стороны приложения нельзя: iOS всё
            // равно показывает keyline-полоску, но без контента она
            // визуально не мешает.
            let diVisible = context.state.dynamicIslandVisible
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if diVisible { ExpandedLeading(state: context.state) } else { EmptyView() }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if diVisible { ExpandedTrailing(state: context.state) } else { EmptyView() }
                }
                DynamicIslandExpandedRegion(.center) {
                    if diVisible { ExpandedCenter(state: context.state) } else { EmptyView() }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if diVisible { ExpandedBottom(state: context.state) } else { EmptyView() }
                }
            } compactLeading: {
                if diVisible {
                    // Когда туннель подключён — в compactLeading показываем
                    // флаг страны выбранной конфигурации. Это основной слот,
                    // который пользователь видит постоянно (compactTrailing
                    // в `.connected` занят таймером сессии). Если флаг не
                    // получилось извлечь из имени узла — фолбек на иконку
                    // статуса (shield), чтобы Dynamic Island не был пустым.
                    if context.state.statusKind == .connected,
                       let flag = context.state.countryFlag
                    {
                        Text(flag)
                            .font(.caption)
                    } else {
                        Image(systemName: compactStatusGlyph(for: context.state.statusKind))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(statusTint(for: context.state.statusKind))
                            .imageScale(.medium)
                    }
                } else {
                    EmptyView()
                }
            } compactTrailing: {
                if diVisible {
                    if context.state.statusKind == .connected, let start = context.state.connectedAt {
                        Text(timerInterval: start ... .distantFuture, countsDown: false, showsHours: true)
                            .monospacedDigit()
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: 54)
                    } else if let flag = context.state.countryFlag {
                        // В узком compactTrailing эмодзи флага читается намного
                        // лучше длинной подписи «Подключение…», особенно на
                        // iPhone 15/16 mini-классах, где подпись уезжает в «…».
                        Text(flag)
                            .font(.caption)
                    } else {
                        Text(statusLabel(for: context.state.statusKind))
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                    }
                } else {
                    EmptyView()
                }
            } minimal: {
                if diVisible {
                    if let flag = context.state.countryFlag {
                        Text(flag).font(.caption)
                    } else {
                        Image(systemName: compactStatusGlyph(for: context.state.statusKind))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(statusTint(for: context.state.statusKind))
                    }
                } else {
                    EmptyView()
                }
            }
            .keylineTint(diVisible ? statusTint(for: context.state.statusKind) : Color.clear)
        }
    }
}

// MARK: - Lock Screen

@available(iOS 16.2, *)
private struct LockScreenView: View {
    let state: SharXVPNActivityAttributes.ContentState

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .fill(statusTint(for: state.statusKind).opacity(0.18))
                    .frame(width: 44, height: 44)
                Image(systemName: statusGlyph(for: state.statusKind))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(statusTint(for: state.statusKind))
            }

            // На Lock Screen-баннере («эфир» Live Activity) флаг страны
            // намеренно НЕ дублируется — для этого баннера хватает shield-
            // иконки статуса. Флаг показывается только в Dynamic Island
            // (compact / minimal / expanded), где нужна компактная визуальная
            // подсказка, к какой стране подключились.
            VStack(alignment: .leading, spacing: 3) {
                Text(state.subscriptionName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(.white)
                Text(state.serverName)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            // Правая колонка — «статус сверху, таймер снизу», но
            // `fixedSize(horizontal: false, vertical: true)` критичен:
            // без него VStack разрешал себе растягиваться по всей
            // высоте Lock Screen-баннера, из-за чего «Подключено» уезжало
            // в правый верхний угол, а таймер прилипал к нижней границе.
            // С fixedSize блок принимает свой intrinsic вертикальный
            // размер, а внешний `HStack(alignment: .center, …)` аккуратно
            // центрирует его по вертикали вместе с левой иконкой статуса
            // и колонкой subscription/server.
            VStack(alignment: .trailing, spacing: 3) {
                Text(statusLabel(for: state.statusKind))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusTint(for: state.statusKind))
                    .lineLimit(1)
                if state.statusKind == .connected, let start = state.connectedAt {
                    Text(timerInterval: start ... .distantFuture, countsDown: false, showsHours: true)
                        .monospacedDigit()
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Dynamic Island regions

@available(iOS 16.2, *)
private struct ExpandedLeading: View {
    let state: SharXVPNActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 8) {
            if let flag = state.countryFlag {
                Text(flag)
                    .font(.system(size: 20))
            } else {
                Image(systemName: statusGlyph(for: state.statusKind))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(statusTint(for: state.statusKind))
            }
            VStack(alignment: .leading, spacing: 1) {
                // Панели часто именуют подписку как `"🇷🇺 Premium"`, с
                // префиксным флагом. У нас этот флаг уже отрисован слева
                // отдельным `Text(flag)` выше, поэтому в текстовой части
                // убираем дубликат — иначе в DI expanded один и тот же
                // флаг виден в двух местах подряд.
                Text(CountryFlagResolver.stripLeadingFlag(from: state.subscriptionName))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text(statusLabel(for: state.statusKind))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

@available(iOS 16.2, *)
private struct ExpandedTrailing: View {
    let state: SharXVPNActivityAttributes.ContentState

    var body: some View {
        if state.statusKind == .connected, let start = state.connectedAt {
            Text(timerInterval: start ... .distantFuture, countsDown: false, showsHours: true)
                .monospacedDigit()
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
        } else {
            Text(statusLabel(for: state.statusKind))
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusTint(for: state.statusKind))
        }
    }
}

@available(iOS 16.2, *)
private struct ExpandedCenter: View {
    let state: SharXVPNActivityAttributes.ContentState

    var body: some View {
        EmptyView()
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
            .widgetLabel {
                Text(state.serverName)
            }
    }
}

@available(iOS 16.2, *)
private struct ExpandedBottom: View {
    let state: SharXVPNActivityAttributes.ContentState

    var body: some View {
        // Плавающий `Text(flag)` здесь НЕ рисуем: он уже есть в
        // `ExpandedLeading`, и при этом `serverName` с панели сам по
        // себе обычно начинается с префикса-флага (`"🇩🇪 Frankfurt 1"`).
        // Если оставить floating-flag + serverName «как есть», в одной
        // нижней строке оказывалось две копии флага подряд — а вместе
        // с leading-флагом пользователь видел «тройной флаг». Поэтому
        // ограничиваемся маленькой serverdrive-иконкой и очищенным
        // от префикс-флага именем.
        HStack(spacing: 6) {
            Image(systemName: "externaldrive.connected.to.line.below")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(CountryFlagResolver.stripLeadingFlag(from: state.serverName))
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Helpers

/// Glyph used in the larger surfaces (lock screen, expanded island). Can afford
/// the multi-layer shield badge.
@available(iOS 16.2, *)
private func statusGlyph(for kind: SharXVPNActivityAttributes.ContentState.StatusKind) -> String {
    switch kind {
    case .connecting: return "arrow.triangle.2.circlepath"
    case .connected: return "checkmark.shield.fill"
    case .reasserting: return "arrow.triangle.2.circlepath"
    case .disconnecting: return "shield.slash.fill"
    }
}

/// Narrower glyphs for the extremely tight compact / minimal Dynamic Island slots
/// where wide or composite symbols get clipped on the left edge.
@available(iOS 16.2, *)
private func compactStatusGlyph(for kind: SharXVPNActivityAttributes.ContentState.StatusKind) -> String {
    switch kind {
    case .connecting: return "arrow.triangle.2.circlepath"
    case .connected: return "checkmark.shield.fill"
    case .reasserting: return "arrow.triangle.2.circlepath"
    case .disconnecting: return "shield.slash.fill"
    }
}

@available(iOS 16.2, *)
private func statusTint(for kind: SharXVPNActivityAttributes.ContentState.StatusKind) -> Color {
    switch kind {
    case .connecting: return .yellow
    case .connected: return .green
    case .reasserting: return .orange
    case .disconnecting: return .orange
    }
}

/// Resolves the label via `Bundle.module` through `SharXCore`, so the widget
/// extension (whose `Bundle.main` is the widget itself and does not ship the
/// app's `Localizable.xcstrings`) shows actual strings instead of raw keys.
@available(iOS 16.2, *)
private func statusLabel(for kind: SharXVPNActivityAttributes.ContentState.StatusKind) -> String {
    SharXVPNActivityLocalization.statusLabel(kind)
}
