import SwiftUI
import UIKit

/// Справочный экран «Поддерживаемые URL-схемы».
///
/// Документирует публичную схему `sharx://`, сгруппированную по смыслу:
/// запуск/остановка/переключение туннеля, добавление конфигурации, импорт
/// профиля маршрутизации. Для каждой операции показывает конкретный шаблон
/// URL (моноширинным) и кнопку «Скопировать».
///
/// Aliases `happ://` / `incy://` в парсере всё ещё принимаются (чтобы не
/// ломать QR-коды из сообществ), но на экране не показываются — мы
/// продвигаем только свою схему.
struct SettingsURLSchemesView: View {
    @State private var copiedMessageKey: String?

    private var scheme: String { DeepLinkParser.publicScheme }

    private var sections: [DeepLinkSection] {
        [
            DeepLinkSection(
                id: "connect",
                titleKey: "settings.url_schemes.group.connect",
                commands: [
                    .init(
                        id: "connect",
                        templateSuffix: "://connect",
                        subtitleKey: "settings.url_schemes.cmd.connect.subtitle"
                    )
                ]
            ),
            DeepLinkSection(
                id: "disconnect",
                titleKey: "settings.url_schemes.group.disconnect",
                commands: [
                    .init(
                        id: "disconnect",
                        templateSuffix: "://disconnect",
                        subtitleKey: "settings.url_schemes.cmd.disconnect.subtitle"
                    )
                ]
            ),
            DeepLinkSection(
                id: "toggle",
                titleKey: "settings.url_schemes.group.toggle",
                commands: [
                    .init(
                        id: "toggle",
                        templateSuffix: "://toggle",
                        subtitleKey: "settings.url_schemes.cmd.toggle.subtitle"
                    )
                ]
            ),
            DeepLinkSection(
                id: "add",
                titleKey: "settings.url_schemes.group.add",
                commands: [
                    .init(
                        id: "add",
                        templateSuffix: "://add?url={url}&name={name}",
                        subtitleKey: "settings.url_schemes.cmd.add.subtitle"
                    )
                ]
            ),
            DeepLinkSection(
                id: "routing",
                titleKey: "settings.url_schemes.group.routing",
                commands: [
                    .init(
                        id: "routing-add",
                        templateSuffix: "://routing/add/{base64}",
                        subtitleKey: "settings.url_schemes.cmd.routing_add.subtitle"
                    ),
                    .init(
                        id: "routing-onadd",
                        templateSuffix: "://routing/onadd/{base64}",
                        subtitleKey: "settings.url_schemes.cmd.routing_onadd.subtitle"
                    ),
                ]
            ),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                ForEach(sections) { section in
                    SharXSettingsCard(title: String(localized: section.titleKey)) {
                        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm) {
                            ForEach(Array(section.commands.enumerated()), id: \.element.id) { idx, command in
                                commandRow(command)
                                if idx < section.commands.count - 1 {
                                    Divider().opacity(0.35)
                                }
                            }
                        }
                    }
                }

                SharXSettingsCard(title: String(localized: "settings.url_schemes.group.note")) {
                    Text("settings.url_schemes.note_body")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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
    private func commandRow(_ command: DeepLinkCommand) -> some View {
        HStack(alignment: .top, spacing: SharXTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(scheme)\(command.templateSuffix)")
                    .font(.footnote.monospaced().weight(.semibold))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(String(localized: command.subtitleKey))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: SharXTheme.Spacing.sm)
            Button {
                UIPasteboard.general.string = "\(scheme)\(command.templateSuffix)"
                flashCopied(key: "settings.url_schemes.toast.copied_template")
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.subheadline.weight(.semibold))
                    .padding(8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("settings.url_schemes.copy_template"))
        }
        .contentShape(Rectangle())
    }

    private func flashCopied(key: String) {
        copiedMessageKey = key
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            if copiedMessageKey == key { copiedMessageKey = nil }
        }
    }
}

private struct DeepLinkSection: Identifiable {
    let id: String
    let titleKey: String.LocalizationValue
    let commands: [DeepLinkCommand]
}

private struct DeepLinkCommand: Identifiable {
    let id: String
    /// Часть URL после схемы. Рендерится как `sharx://…`, чтобы шаблон
    /// выглядел готовым к копированию в автоматизацию / Shortcuts.
    let templateSuffix: String
    let subtitleKey: String.LocalizationValue
}
