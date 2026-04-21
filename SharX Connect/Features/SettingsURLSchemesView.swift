import SwiftUI
import UIKit

/// Справочный экран «Поддерживаемые URL-схемы».
///
/// Показывает список схем, на которые зарегистрирован SharX Connect в
/// `CFBundleURLSchemes`, и типовые шаблоны deep-link'ов: `add?url=…&name=…`
/// для подписки и `routing/add/<base64>` для маршрутизации. Информация
/// полностью статическая — экран нужен, чтобы пользователь знал, какие
/// QR-коды/ссылки приложение точно откроет, и мог быстро скопировать
/// готовый шаблон для раздачи подписки из админки сервера.
struct SettingsURLSchemesView: View {
    @State private var copiedMessageKey: String?

    /// Один и тот же источник правды, что и в `DeepLinkParser.supportedSchemes`.
    /// Если когда-то добавится новая схема — добавим её в парсер, а этот
    /// экран подхватит изменение без правок.
    private var schemes: [String] { DeepLinkParser.supportedSchemes }

    private var shapeStyles: [DeepLinkShape] {
        [
            .init(
                id: "add",
                titleKey: "settings.url_schemes.shape.add.title",
                subtitleKey: "settings.url_schemes.shape.add.subtitle",
                templateSuffix: "://add?url=<subscription_url>&name=<name>"
            ),
            .init(
                id: "routing",
                titleKey: "settings.url_schemes.shape.routing.title",
                subtitleKey: "settings.url_schemes.shape.routing.subtitle",
                templateSuffix: "://routing/add/<base64_json>"
            ),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                SharXSettingsCard(title: String(localized: "settings.url_schemes.section.about")) {
                    Text("settings.url_schemes.about_body")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "settings.url_schemes.section.schemes")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm) {
                        ForEach(Array(schemes.enumerated()), id: \.element) { index, scheme in
                            schemeRow(scheme: scheme)
                            if index < schemes.count - 1 {
                                Divider().opacity(0.35)
                            }
                        }
                    }
                }

                SharXSettingsCard(title: String(localized: "settings.url_schemes.section.shapes")) {
                    VStack(alignment: .leading, spacing: SharXTheme.Spacing.md) {
                        ForEach(shapeStyles) { shape in
                            shapeRow(shape)
                            if shape.id != shapeStyles.last?.id {
                                Divider().opacity(0.35)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
            .padding(.top, SharXTheme.Spacing.sm)
            .padding(.bottom, SharXTheme.Spacing.screenBottom)
        }
        .scrollIndicators(.hidden)
        .sharxScreenBackground()
        .navigationTitle("settings.url_schemes.nav_title")
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if let key = copiedMessageKey {
                Text(String(localized: String.LocalizationValue(key)))
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, SharXTheme.Spacing.lg)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.spring(duration: 0.25), value: copiedMessageKey)
    }

    @ViewBuilder
    private func schemeRow(scheme: String) -> some View {
        HStack(alignment: .center, spacing: SharXTheme.Spacing.md) {
            Image(systemName: "link")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(scheme)://")
                    .font(.body.monospaced().weight(.semibold))
                    .foregroundStyle(.primary)
                Text(schemeSubtitle(for: scheme))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button {
                UIPasteboard.general.string = "\(scheme)://"
                flashCopied(key: "settings.url_schemes.toast.copied")
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.subheadline.weight(.semibold))
                    .padding(8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("settings.url_schemes.copy_scheme_a11y"))
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func shapeRow(_ shape: DeepLinkShape) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: shape.titleKey))
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
            Text(String(localized: shape.subtitleKey))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("sharx\(shape.templateSuffix)")
                .font(.footnote.monospaced())
                .foregroundStyle(.primary)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .textSelection(.enabled)
            Button {
                UIPasteboard.general.string = "sharx\(shape.templateSuffix)"
                flashCopied(key: "settings.url_schemes.toast.copied_template")
            } label: {
                Label("settings.url_schemes.copy_template", systemImage: "doc.on.doc")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
    }

    private func schemeSubtitle(for scheme: String) -> String {
        switch scheme {
        case "sharx":
            return String(localized: "settings.url_schemes.subtitle.native")
        case "happ", "incy":
            return String(localized: "settings.url_schemes.subtitle.community")
        default:
            return ""
        }
    }

    private func flashCopied(key: String) {
        copiedMessageKey = key
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            if copiedMessageKey == key { copiedMessageKey = nil }
        }
    }
}

private struct DeepLinkShape: Identifiable {
    let id: String
    let titleKey: String.LocalizationValue
    let subtitleKey: String.LocalizationValue
    /// Часть URL без префикса схемы, чтобы шаблон рендерился как
    /// `sharx://…` (наглядное «как его вставить»).
    let templateSuffix: String
}
