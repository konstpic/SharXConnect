import SwiftUI

/// Выбор языка интерфейса: список с галочкой, как в системных настройках.
struct AppLanguageSettingsView: View {
    @Binding var appLocaleRaw: String

    var body: some View {
        List {
            Section {
                ForEach(SharXAppLocalePreference.allCases) { pref in
                    Button {
                        appLocaleRaw = pref.rawValue
                    } label: {
                        HStack(spacing: SharXTheme.Spacing.md) {
                            Text(pref.localizedName)
                                .font(.body)
                                .foregroundStyle(.primary)
                            Spacer(minLength: 0)
                            if appLocaleRaw == pref.rawValue {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .symbolRenderingMode(.hierarchical)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("language_screen_footer")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .sharxScreenBackground()
        .navigationTitle(Text("language_screen_title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
