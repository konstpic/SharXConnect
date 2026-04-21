import SwiftUI

/// Сохраняемая настройка темы (`UserDefaults` / `@AppStorage`, ключ `sharxColorSchemePreference`).
enum SharXColorSchemePreference: String, CaseIterable, Identifiable {
    case automatic
    case light
    case dark

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .automatic: "theme.automatic"
        case .light: "theme.light"
        case .dark: "theme.dark"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .automatic: nil
        case .light: .light
        case .dark: .dark
        }
    }

    static func resolved(_ raw: String) -> SharXColorSchemePreference {
        Self(rawValue: raw) ?? .automatic
    }
}

/// Акцентная палитра приложения. Ортогональна `SharXColorSchemePreference`
/// (тёмная/светлая): палитра задаёт акцентный цвет и цвет ambient-градиента
/// фона, которые работают в обоих режимах.
///
/// Сохраняется в `@AppStorage` под ключом `sharxAccentPalette`.
enum SharXAccentPalette: String, CaseIterable, Identifiable {
    /// Лавандовый акцент из `Assets.xcassets` (исходный внешний вид).
    case system
    /// Неоново-бирюзовая «северное сияние».
    case aurora
    /// Глубокий синий / индиго.
    case midnight
    /// Розовый / магента.
    case sakura
    /// Оранжево-красный закатный градиент.
    case sunset
    /// Монохромный графитовый минимализм.
    case graphite
    /// Тёмно-зелёный «матрица».
    case matrix
    /// Насыщенный кроваво-красный.
    case crimson

    var id: String { rawValue }

    /// Локализуемое имя палитры для UI-выбора (см. `Localizable.xcstrings`).
    var title: LocalizedStringResource {
        switch self {
        case .system: "palette.system"
        case .aurora: "palette.aurora"
        case .midnight: "palette.midnight"
        case .sakura: "palette.sakura"
        case .sunset: "palette.sunset"
        case .graphite: "palette.graphite"
        case .matrix: "palette.matrix"
        case .crimson: "palette.crimson"
        }
    }

    /// Основной акцентный цвет приложения (используется через `.tint` и
    /// `Color.accentColor` — кнопка подключения, активные табы, ссылки и т.д.).
    /// Возвращает два оттенка: light и dark, чтобы контрастировать на обоих фонах.
    func accentColor(colorScheme: ColorScheme) -> Color {
        switch self {
        case .system:
            // `Color("AccentColor")` — определён в Assets.xcassets с отдельными
            // вариантами для light/dark. Оставляем его, чтобы дефолтная тема
            // не менялась для существующих пользователей.
            return Color.accentColor
        case .aurora:
            return colorScheme == .dark
                ? Color(red: 0.30, green: 0.94, blue: 0.78)
                : Color(red: 0.10, green: 0.68, blue: 0.58)
        case .midnight:
            return colorScheme == .dark
                ? Color(red: 0.52, green: 0.70, blue: 1.00)
                : Color(red: 0.24, green: 0.40, blue: 0.92)
        case .sakura:
            return colorScheme == .dark
                ? Color(red: 1.00, green: 0.62, blue: 0.82)
                : Color(red: 0.88, green: 0.34, blue: 0.62)
        case .sunset:
            return colorScheme == .dark
                ? Color(red: 1.00, green: 0.58, blue: 0.36)
                : Color(red: 0.94, green: 0.42, blue: 0.20)
        case .graphite:
            return colorScheme == .dark
                ? Color(red: 0.82, green: 0.84, blue: 0.88)
                : Color(red: 0.30, green: 0.32, blue: 0.36)
        case .matrix:
            return colorScheme == .dark
                ? Color(red: 0.36, green: 1.00, blue: 0.44)
                : Color(red: 0.12, green: 0.62, blue: 0.22)
        case .crimson:
            return colorScheme == .dark
                ? Color(red: 1.00, green: 0.40, blue: 0.40)
                : Color(red: 0.80, green: 0.15, blue: 0.20)
        }
    }

    /// Второй оттенок для диагонального ambient-градиента фона. Должен
    /// читаемо сочетаться с `accentColor` и не «замазывать» текст.
    func ambientAccent(colorScheme: ColorScheme) -> Color {
        switch self {
        case .system:
            return Color(red: 0.42, green: 0.32, blue: 0.78)
        case .aurora:
            return colorScheme == .dark
                ? Color(red: 0.20, green: 0.56, blue: 0.92)
                : Color(red: 0.14, green: 0.50, blue: 0.88)
        case .midnight:
            return colorScheme == .dark
                ? Color(red: 0.28, green: 0.22, blue: 0.72)
                : Color(red: 0.20, green: 0.18, blue: 0.60)
        case .sakura:
            return colorScheme == .dark
                ? Color(red: 0.80, green: 0.44, blue: 0.96)
                : Color(red: 0.62, green: 0.30, blue: 0.88)
        case .sunset:
            return colorScheme == .dark
                ? Color(red: 0.96, green: 0.28, blue: 0.44)
                : Color(red: 0.84, green: 0.22, blue: 0.46)
        case .graphite:
            return colorScheme == .dark
                ? Color(red: 0.45, green: 0.48, blue: 0.54)
                : Color(red: 0.55, green: 0.58, blue: 0.66)
        case .matrix:
            return colorScheme == .dark
                ? Color(red: 0.10, green: 0.62, blue: 0.30)
                : Color(red: 0.08, green: 0.42, blue: 0.18)
        case .crimson:
            return colorScheme == .dark
                ? Color(red: 0.70, green: 0.10, blue: 0.22)
                : Color(red: 0.58, green: 0.08, blue: 0.14)
        }
    }

    /// Превью-пара цветов для кружка-превью в настройках (без зависимости
    /// от текущей `colorScheme`, чтобы чип выглядел одинаково в любом режиме).
    var previewColors: (Color, Color) {
        (accentColor(colorScheme: .dark), ambientAccent(colorScheme: .dark))
    }

    static func resolved(_ raw: String) -> SharXAccentPalette {
        Self(rawValue: raw) ?? .system
    }

    /// Ключ `UserDefaults` / `@AppStorage`.
    static let storageKey = "sharxAccentPalette"

    // MARK: - UI amplifiers

    /// Градиент для главной круглой кнопки «подключить». Используется в
    /// `HomeConnectView.connectMainButtonContent`. Для `system` остаётся
    /// `AccentColor` из Assets.xcassets, чтобы исходный дизайн не менялся.
    func primaryButtonGradient(colorScheme: ColorScheme) -> [Color] {
        if self == .system {
            return [Color.accentColor, Color.accentColor.opacity(0.75)]
        }
        let accent = accentColor(colorScheme: colorScheme)
        let ambient = ambientAccent(colorScheme: colorScheme)
        return [accent, ambient]
    }

    /// Градиент-оверлей для статусного заголовка на главном экране. Когда
    /// VPN подключён — всё равно поверх зелёного оставляем небольшой намёк
    /// палитры. Для `system` — обычный primary цвет текста.
    func statusTitleStyle(colorScheme: ColorScheme, isConnected: Bool) -> AnyShapeStyle {
        if self == .system {
            return AnyShapeStyle(Color.primary)
        }
        if isConnected {
            return AnyShapeStyle(Color.primary)
        }
        let accent = accentColor(colorScheme: colorScheme)
        return AnyShapeStyle(
            LinearGradient(
                colors: [accent, accent.opacity(0.78)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
    }

    /// Палитры с «хакерской» эстетикой предпочитают моноширинный шрифт для
    /// статусного заголовка. Остальные используют обычный жирный.
    var prefersMonospacedStatusFont: Bool {
        self == .matrix
    }
}

/// Делает активную палитру доступной через `@Environment(\.sharxPalette)`
/// внутри любой View без повторного чтения `@AppStorage`.
private struct SharXAccentPaletteKey: EnvironmentKey {
    static let defaultValue: SharXAccentPalette = .system
}

extension EnvironmentValues {
    var sharxPalette: SharXAccentPalette {
        get { self[SharXAccentPaletteKey.self] }
        set { self[SharXAccentPaletteKey.self] = newValue }
    }
}

/// Обертка для контента `.sheet`: у презентованного модального окна среда часто не совпадает с корнем `WindowGroup`, поэтому тема задаётся здесь явно.
struct AppThemedSheetRoot<Content: View>: View {
    @AppStorage("sharxColorSchemePreference") private var colorSchemePreferenceRaw: String = SharXColorSchemePreference.automatic.rawValue
    @AppStorage(SharXAccentPalette.storageKey) private var accentPaletteRaw: String = SharXAccentPalette.system.rawValue
    @Environment(\.colorScheme) private var systemColorScheme
    /// Сброс идентичности заставляет SwiftUI заново применить цветовую схему к уже открытому листу (иначе иногда остаётся старый вид до закрытия).
    var resetIdentityOnThemeChange: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        let scheme = SharXColorSchemePreference.resolved(colorSchemePreferenceRaw).preferredColorScheme
        let palette = SharXAccentPalette.resolved(accentPaletteRaw)
        let effectiveScheme: ColorScheme = scheme ?? systemColorScheme
        let root = content()
            .environment(\.sharxPalette, palette)
            .tint(palette == .system ? Color.accentColor : palette.accentColor(colorScheme: effectiveScheme))
            .preferredColorScheme(scheme)
        if resetIdentityOnThemeChange {
            root.id("\(colorSchemePreferenceRaw)|\(accentPaletteRaw)")
        } else {
            root
        }
    }
}

/// Единые отступы, радиусы и стили для согласованного UI.
enum SharXTheme {
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let screenHorizontal: CGFloat = 18
        static let screenBottom: CGFloat = 28
        static let cardPaddingH: CGFloat = 16
        static let cardPaddingV: CGFloat = 14
        static let heroPadding: CGFloat = 20
    }

    enum Radius {
        static let sm: CGFloat = 14
        static let md: CGFloat = 18
        static let lg: CGFloat = 22
    }

    enum Connect {
        static let mainButtonDiameter: CGFloat = 88
        static let mainButtonIconSize: CGFloat = 32
    }

    enum Typography {
        static let statusTitle = Font.title2.weight(.bold)
        static let cardTitle = Font.headline.weight(.semibold)
        static let sectionLabel = Font.subheadline.weight(.semibold)
    }

    /// Второй оттенок для фонового градиента в `system` палитре (читаемо в
    /// светлой и тёмной теме). Для остальных палитр используется
    /// `SharXAccentPalette.ambientAccent(colorScheme:)`.
    static func ambientGradientAccent() -> Color {
        SharXAccentPalette.system.ambientAccent(colorScheme: .dark)
    }

    static func screenGradientTopAccentOpacity(colorScheme: ColorScheme) -> CGFloat {
        colorScheme == .dark ? 0.2 : 0.12
    }

    static func screenGradientBottomAccentOpacity(colorScheme: ColorScheme) -> CGFloat {
        colorScheme == .dark ? 0.14 : 0.06
    }

    /// Обводка карточек: контраст в обеих темах без «белой каймы» в light.
    static func cardStrokeColor(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.white.opacity(0.12)
            : Color.primary.opacity(0.08)
    }

    static func heroCardStrokeColor(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.white.opacity(0.14)
            : Color.primary.opacity(0.1)
    }

    /// Фон предупреждений и ошибок.
    static func dangerBackgroundOpacity(colorScheme: ColorScheme) -> CGFloat {
        colorScheme == .dark ? 0.22 : 0.12
    }

    /// Семантика экранов маршрутизации (цепочка block / proxy / direct).
    enum Routing {
        static func blockAccent(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.45, blue: 0.4)
                : Color(red: 0.82, green: 0.22, blue: 0.2)
        }

        static func proxyAccent(colorScheme: ColorScheme) -> Color {
            Color.accentColor
        }

        static func directAccent(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.45, green: 0.88, blue: 0.55)
                : Color(red: 0.12, green: 0.58, blue: 0.32)
        }

        static func blockChipBackground(colorScheme: ColorScheme) -> Color {
            blockAccent(colorScheme: colorScheme).opacity(colorScheme == .dark ? 0.22 : 0.14)
        }

        static func proxyChipBackground(colorScheme: ColorScheme) -> Color {
            proxyAccent(colorScheme: colorScheme).opacity(colorScheme == .dark ? 0.22 : 0.14)
        }

        static func directChipBackground(colorScheme: ColorScheme) -> Color {
            directAccent(colorScheme: colorScheme).opacity(colorScheme == .dark ? 0.22 : 0.14)
        }
    }
}

// MARK: - Reusable backgrounds

// MARK: - Palette-aware icon styling

/// Варианты перекраски иконок в цвет выбранной палитры.
/// - `accent` — активные/пользовательские кнопки (тулбар, тап-таргеты).
/// - `secondary` — вспомогательные chevron/hint иконки (пусть палитра заметна,
///   но тусклее, чтобы не кричать из списка).
enum SharXPaletteIconStyle {
    case accent
    case secondary
}

private struct SharXPaletteIconModifier: ViewModifier {
    let style: SharXPaletteIconStyle
    @Environment(\.sharxPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        // Для `system` не трогаем цвет вообще — доверяем `.tint`/дефолтам,
        // чтобы системная тема выглядела как до ввода палитр.
        if palette == .system {
            content
        } else {
            let accent = palette.accentColor(colorScheme: colorScheme)
            switch style {
            case .accent:
                content.foregroundStyle(accent)
            case .secondary:
                content.foregroundStyle(accent.opacity(colorScheme == .dark ? 0.75 : 0.65))
            }
        }
    }
}

extension View {
    /// Красит иконку в цвет выбранной палитры. Для `system` — no-op.
    func sharxPaletteIcon(_ style: SharXPaletteIconStyle = .accent) -> some View {
        modifier(SharXPaletteIconModifier(style: style))
    }
}

struct SharXScreenBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sharxPalette) private var palette

    var body: some View {
        let topAccent = palette.accentColor(colorScheme: colorScheme)
        let bottomAccent = palette.ambientAccent(colorScheme: colorScheme)
        ZStack {
            Color(.systemGroupedBackground)
            LinearGradient(
                colors: [
                    topAccent.opacity(SharXTheme.screenGradientTopAccentOpacity(colorScheme: colorScheme)),
                    Color.clear,
                    bottomAccent.opacity(SharXTheme.screenGradientBottomAccentOpacity(colorScheme: colorScheme)),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .ignoresSafeArea()
    }
}

struct SharXCardBackground: View {
    var cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sharxPalette) private var palette

    var body: some View {
        let accent = palette.accentColor(colorScheme: colorScheme)
        let ambient = palette.ambientAccent(colorScheme: colorScheme)
        let strokeBase = SharXTheme.cardStrokeColor(colorScheme: colorScheme)
        // Для `system` сохраняем исходный нейтральный вид; для остальных
        // палитр подмешиваем акцент в обводку и кладём под материал очень
        // слабый диагональный градиент, чтобы карточка «звучала» выбранным
        // цветом без потери контраста текста.
        let tintedStroke: Color = palette == .system
            ? strokeBase
            : accent.opacity(colorScheme == .dark ? 0.32 : 0.22)
        let tintOpacityTop: Double = palette == .system ? 0 : (colorScheme == .dark ? 0.10 : 0.06)
        let tintOpacityBottom: Double = palette == .system ? 0 : (colorScheme == .dark ? 0.07 : 0.04)

        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                if palette != .system {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accent.opacity(tintOpacityTop),
                                    Color.clear,
                                    ambient.opacity(tintOpacityBottom),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(tintedStroke, lineWidth: 1)
            }
    }
}

struct SharXHeroCardBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sharxPalette) private var palette

    var body: some View {
        let accent = palette.accentColor(colorScheme: colorScheme)
        let ambient = palette.ambientAccent(colorScheme: colorScheme)
        let strokeBase = SharXTheme.heroCardStrokeColor(colorScheme: colorScheme)
        // Hero-карточка — витрина: показываем палитру сильнее, чем на
        // обычных карточках. Для `system` не меняем исходный дизайн.
        let tintedStroke: Color = palette == .system
            ? strokeBase
            : accent.opacity(colorScheme == .dark ? 0.48 : 0.32)
        let topTint: Double = palette == .system ? 0 : (colorScheme == .dark ? 0.22 : 0.14)
        let bottomTint: Double = palette == .system ? 0 : (colorScheme == .dark ? 0.14 : 0.08)

        RoundedRectangle(cornerRadius: SharXTheme.Radius.lg, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                if palette != .system {
                    RoundedRectangle(cornerRadius: SharXTheme.Radius.lg, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accent.opacity(topTint),
                                    Color.clear,
                                    ambient.opacity(bottomTint),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: SharXTheme.Radius.lg, style: .continuous)
                    .strokeBorder(tintedStroke, lineWidth: 1.2)
            }
    }
}

/// Сетка цветных чипов-превью для выбора `SharXAccentPalette`.
/// Чипы показывают radial-градиент из двух цветов палитры, чтобы
/// пользователь сразу видел результат; активный вариант подчёркнут.
struct SharXAccentPalettePicker: View {
    @Binding var selection: String

    // 4 чипа × 2 ряда = все 8 палитр помещаются без скролла на любом iPhone.
    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        let current = SharXAccentPalette.resolved(selection)
        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(SharXAccentPalette.allCases) { palette in
                    PaletteChip(palette: palette, isSelected: palette == current) {
                        selection = palette.rawValue
                    }
                }
            }
            Text(current.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)
        }
    }
}

private struct PaletteChip: View {
    let palette: SharXAccentPalette
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let (top, bottom) = palette.previewColors
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [top, bottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 36, height: 36)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                    )
                if isSelected {
                    Circle()
                        .strokeBorder(Color.primary, lineWidth: 2.5)
                        .frame(width: 44, height: 44)
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Color.white)
                        .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 1)
                }
            }
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(palette.title))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// Секция настроек в виде карточки (как на главном экране).
struct SharXSettingsCard<Content: View>: View {
    var title: String?
    @Environment(\.sharxPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm + 2) {
            if let title {
                Group {
                    if palette == .system {
                        Text(title).foregroundStyle(.secondary)
                    } else {
                        Text(title).foregroundStyle(palette.accentColor(colorScheme: colorScheme))
                    }
                }
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .tracking(0.4)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SharXTheme.Spacing.cardPaddingH)
        .padding(.vertical, 4)
        .sharxCardBackground(cornerRadius: SharXTheme.Radius.md)
    }
}

// MARK: - View extensions

private struct SharXDangerBannerStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .font(.subheadline)
            .foregroundStyle(Color(red: 0.95, green: 0.28, blue: 0.28))
            .padding(SharXTheme.Spacing.md - 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SharXTheme.Radius.sm, style: .continuous)
                    .fill(Color.red.opacity(SharXTheme.dangerBackgroundOpacity(colorScheme: colorScheme)))
            )
            .overlay {
                RoundedRectangle(cornerRadius: SharXTheme.Radius.sm, style: .continuous)
                    .strokeBorder(Color.red.opacity(colorScheme == .dark ? 0.35 : 0.2), lineWidth: 1)
            }
    }
}

private struct SharXSuccessBannerStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .font(.subheadline)
            .foregroundStyle(Color(red: 0.16, green: 0.58, blue: 0.30))
            .padding(SharXTheme.Spacing.md - 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SharXTheme.Radius.sm, style: .continuous)
                    .fill(Color.green.opacity(colorScheme == .dark ? 0.18 : 0.12))
            )
            .overlay {
                RoundedRectangle(cornerRadius: SharXTheme.Radius.sm, style: .continuous)
                    .strokeBorder(Color.green.opacity(colorScheme == .dark ? 0.35 : 0.2), lineWidth: 1)
            }
    }
}

extension View {
    func sharxScreenBackground() -> some View {
        background { SharXScreenBackground() }
    }

    func sharxCardBackground(cornerRadius: CGFloat = SharXTheme.Radius.md) -> some View {
        background { SharXCardBackground(cornerRadius: cornerRadius) }
    }

    func sharxDangerBanner() -> some View {
        modifier(SharXDangerBannerStyle())
    }

    func sharxSuccessBanner() -> some View {
        modifier(SharXSuccessBannerStyle())
    }

    /// `Form`/`List` в разделе маршрутизации: градиентный фон вместо системного grouped.
    func sharxRoutingFormSurface() -> some View {
        scrollContentBackground(.hidden)
            .sharxScreenBackground()
    }

    /// `ScrollView` в маршрутизации.
    func sharxRoutingScrollSurface() -> some View {
        scrollIndicators(.hidden)
            .sharxScreenBackground()
    }
}
