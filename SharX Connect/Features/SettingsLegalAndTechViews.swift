import SwiftUI

/// Текст для пользователя: приложение — клиент, а не «сервис доступа в интернет».
struct SettingsTermsOfUseView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                SharXSettingsCard(title: nil) {
                    Text("legal.intro")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "legal.section.substance")) {
                    Text("legal.essence")
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "legal.section.responsibility")) {
                    Text("legal.responsibility")
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "legal.section.liability_cap")) {
                    Text("legal.disclaimer")
                        .font(.footnote)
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
        .navigationTitle("legal.nav.terms")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Ссылка на открытый проект Xray-core.
struct SettingsCoreAndOpenSourceView: View {
    private let xrayURL = URL(string: "https://github.com/XTLS/Xray-core")!
    private let xrayCoreV26327URL = URL(string: "https://github.com/XTLS/Xray-core/releases/tag/v26.3.27")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharXTheme.Spacing.lg) {
                SharXSettingsCard(title: nil) {
                    Text("legal.core.intro")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SharXSettingsCard(title: String(localized: "legal.core.card_title")) {
                    Text("legal.core.body")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 10) {
                        Link(destination: xrayURL) {
                            Label("legal.link.repo", systemImage: "link")
                                .font(.subheadline.weight(.semibold))
                        }
                        Link(destination: xrayCoreV26327URL) {
                            Label("legal.link.release", systemImage: "link")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
            .padding(.top, SharXTheme.Spacing.sm)
            .padding(.bottom, SharXTheme.Spacing.screenBottom)
        }
        .scrollIndicators(.hidden)
        .sharxScreenBackground()
        .navigationTitle("legal.nav.core")
        .navigationBarTitleDisplayMode(.inline)
    }
}
