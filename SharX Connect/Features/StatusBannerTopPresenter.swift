import SwiftUI

/// View-modifier, который крепит единый top-баннер из `StatusBannerCenter`
/// к любому корневому экрану. Нужен поверх модалок/sheet'ов: баннер из
/// тулбара `HomeConnectView` в них не виден, а ошибки/успех оттуда
/// должны приходить в ту же «выпадашку», что и на главной.
///
/// Применяется один раз на корне экрана:
/// ```swift
/// NavigationStack { SomeForm() }
///     .sharxStatusBannerPresenter()
/// ```
///
/// Размер — не `compact`: на модалках места хватает, и это отличает
/// per-screen баннер от мелкого принципала в тулбаре `HomeConnectView`.
struct SharXStatusBannerPresenter: ViewModifier {
    @State private var banners = StatusBannerCenter.shared

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                ZStack(alignment: .top) {
                    if let current = banners.current {
                        StatusBannerOverlay(item: current, compact: false) {
                            banners.dismissCurrent()
                        }
                        .padding(.horizontal, SharXTheme.Spacing.md)
                        .padding(.top, SharXTheme.Spacing.sm)
                        .frame(maxWidth: .infinity)
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .top).combined(with: .opacity),
                                removal: .opacity.combined(with: .scale(scale: 0.96))
                            )
                        )
                    }
                }
                .animation(.spring(response: 0.45, dampingFraction: 0.82), value: banners.current?.id)
            }
    }
}

extension View {
    /// Добавляет on-screen top-баннер из `StatusBannerCenter`. Вызывай на
    /// корне модалки или экрана, чтобы `banners.showError(...)` из этого
    /// экрана был виден, даже если `HomeConnectView` под ним.
    func sharxStatusBannerPresenter() -> some View {
        modifier(SharXStatusBannerPresenter())
    }
}
