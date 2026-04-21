import SharXCore
import SwiftUI

/// Верхний «выпадающий» баннер прогресса/успеха/ошибки.
///
/// Визуально — пилюля с иконкой и текстом, выезжает сверху пружиной и так же
/// уезжает обратно, благодаря asymmetric-transition с `move(edge: .top)` +
/// `opacity` + `scale`, обёрнутой в withAnimation по `current?.id` снаружи
/// (в `HomeConnectView`).
struct StatusBannerOverlay: View {
    let item: StatusBannerCenter.Item
    /// Компактный режим для размещения в principal-слоте toolbar'а:
    /// однострочный pill с уменьшенными паддингами/шрифтом.
    var compact: Bool = false
    var onTap: () -> Void = {}

    var body: some View {
        HStack(alignment: .center, spacing: compact ? 6 : 10) {
            leadingIcon
                .frame(width: compact ? 16 : 22, height: compact ? 16 : 22)
            Text(item.message)
                .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(foreground)
                .multilineTextAlignment(.leading)
                .lineLimit(compact ? 2 : 3)
                .truncationMode(.tail)
                // В компактном режиме не зажимаем горизонталь, чтобы текст
                // мог перенестись на вторую строку при ограничении ширины
                // родителя; в крупном — поведение прежнее.
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(compact ? -1 : 0)
            if !compact {
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.vertical, compact ? 5 : 10)
        // Ограничиваем ширину пилюли в компактном режиме: principal-слот
        // тулбара не даёт явного max-width, поэтому задаём сами, чтобы
        // длинный текст начал переноситься на вторую строку, а не
        // обрезаться многоточием.
        .frame(maxWidth: compact ? 260 : .infinity, alignment: compact ? .center : .leading)
        .background {
            RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                .fill(background)
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                        .strokeBorder(border, lineWidth: 1)
                )
        }
        .shadow(color: .black.opacity(compact ? 0.06 : 0.12), radius: compact ? 4 : 10, x: 0, y: compact ? 2 : 4)
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(item.message))
    }

    @ViewBuilder
    private var leadingIcon: some View {
        switch item.style {
        case .progress:
            ProgressView()
                .controlSize(.small)
                .tint(foreground)
        case .success:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: compact ? 14 : 18, weight: .semibold))
                .foregroundStyle(foreground)
        case .info:
            Image(systemName: "info.circle.fill")
                .font(.system(size: compact ? 14 : 18, weight: .semibold))
                .foregroundStyle(foreground)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: compact ? 14 : 18, weight: .semibold))
                .foregroundStyle(foreground)
        }
    }

    private var foreground: Color {
        switch item.style {
        case .progress, .info:
            return Color(red: 0.16, green: 0.36, blue: 0.80)
        case .success:
            return Color(red: 0.16, green: 0.58, blue: 0.30)
        case .error:
            return Color(red: 0.95, green: 0.28, blue: 0.28)
        }
    }

    private var background: Color {
        switch item.style {
        case .progress, .info:
            return Color.blue.opacity(0.12)
        case .success:
            return Color.green.opacity(0.14)
        case .error:
            return Color.red.opacity(0.14)
        }
    }

    private var border: Color {
        switch item.style {
        case .progress, .info:
            return Color.blue.opacity(0.30)
        case .success:
            return Color.green.opacity(0.30)
        case .error:
            return Color.red.opacity(0.30)
        }
    }
}
