import SharXCore
import SwiftUI

/// Настройки фрагментации в духе Happ: tlshello или диапазон пакетов, длина/интервал/max split, шумы; генератор и сброс в toolbar.
struct TLSFragmentSettingsView: View {
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsEnabledKey) private var fragmentEnabled = false
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsPacketsKey) private var packets = "tlshello"
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsLengthKey) private var lengthRange = "100-200"
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsIntervalKey) private var intervalRange = "10-20"
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsMaxSplitKey) private var maxSplitRange = "1-3"
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsNoiseEnabledKey) private var noiseEnabled = false
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsNoisePacketRangeKey) private var noisePacketRange = "32-128"
    @AppStorage(TunnelTLSFragmentSettings.userDefaultsNoiseDelayRangeKey) private var noiseDelayRange = "5-25"

    /// Редактирование диапазона TCP, когда не выбран `tlshello`.
    @State private var tcpPacketsDraft = "1-3"

    private var isTlsHelloMode: Bool {
        packets.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "tlshello"
    }

    var body: some View {
        Form {
            Section {
                Toggle("tls.enable", isOn: $fragmentEnabled)
                Text("tls.intro")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("tls.section_packets", selection: packetModeSelection) {
                    Text("tls.mode.tlshello").tag(0)
                    Text("tls.mode.tcp_range").tag(1)
                }
                .pickerStyle(.segmented)

                if isTlsHelloMode {
                    Text("tls.caption_tlshello")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    TextField("tls.tcp_range_placeholder", text: $tcpPacketsDraft)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.numbersAndPunctuation)
                        .onChange(of: tcpPacketsDraft) { _, new in
                            packets = new.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                }
            } header: {
                Text("tls.section_packets")
            } footer: {
                Text("tls.packets_footer")
            }

            Section {
                TextField("tls.field.length", text: $lengthRange)
                    .keyboardType(.numbersAndPunctuation)
                TextField("tls.field.interval", text: $intervalRange)
                    .keyboardType(.numbersAndPunctuation)
                TextField("tls.field.max_split", text: $maxSplitRange)
                    .keyboardType(.numbersAndPunctuation)
            } header: {
                Text("tls.section_fragment")
            }

            Section {
                Toggle("tls.enable_noise", isOn: $noiseEnabled)
                if noiseEnabled {
                    TextField("tls.field.noise_packet", text: $noisePacketRange)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("tls.field.noise_delay", text: $noiseDelayRange)
                        .keyboardType(.numbersAndPunctuation)
                }
            } header: {
                Text("tls.section_noise")
            } footer: {
                Text("tls.noise_footer")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .sharxScreenBackground()
        .navigationTitle("tls.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Section("tls.presets.section") {
                        ForEach(TLSFragmentParameterGenerator.BrowserPreset.allCases) { preset in
                            Button {
                                applyFormState(TLSFragmentParameterGenerator.preset(preset))
                            } label: {
                                Label(
                                    LocalizedStringKey(preset.localizationKey),
                                    systemImage: presetSystemImage(for: preset)
                                )
                            }
                        }
                    }
                } label: {
                    Image(systemName: "wand.and.stars")
                }
                .accessibilityLabel("tls.a11y.presets")

                Button {
                    applyFormState(TLSFragmentParameterGenerator.randomized())
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                .accessibilityLabel("tls.a11y.random")

                Button {
                    applyFormState(TLSFragmentParameterGenerator.happLikeDefaults)
                } label: {
                    Image(systemName: "arrow.counterclockwise.circle")
                }
                .accessibilityLabel("tls.a11y.happ_defaults")
            }
        }
        .onAppear {
            if !isTlsHelloMode {
                tcpPacketsDraft = packets
            }
        }
        .onChange(of: packets) { _, new in
            if new.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "tlshello" {
                tcpPacketsDraft = new
            }
        }
    }

    private var packetModeSelection: Binding<Int> {
        Binding(
            get: { isTlsHelloMode ? 0 : 1 },
            set: { tag in
                if tag == 0 {
                    packets = "tlshello"
                } else {
                    let draft = tcpPacketsDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if draft.isEmpty || draft.lowercased() == "tlshello" {
                        tcpPacketsDraft = "1-3"
                        packets = "1-3"
                    } else {
                        packets = draft
                    }
                }
            }
        )
    }

    private func presetSystemImage(for preset: TLSFragmentParameterGenerator.BrowserPreset) -> String {
        switch preset {
        case .happDefault: return "gear"
        case .chrome: return "globe"
        case .firefox: return "flame"
        case .safari: return "safari"
        case .edge: return "shield.lefthalf.filled"
        case .aggressive: return "bolt.fill"
        case .stealthTLS: return "eye.slash"
        }
    }

    private func applyFormState(_ s: TLSFragmentParameterGenerator.FormState) {
        fragmentEnabled = s.fragmentEnabled
        packets = s.packetsXray
        if s.packetsXray.lowercased() != "tlshello" {
            tcpPacketsDraft = s.packetsXray
        }
        lengthRange = "\(s.lengthFrom)-\(s.lengthTo)"
        intervalRange = "\(s.intervalFrom)-\(s.intervalTo)"
        maxSplitRange = "\(s.maxSplitFrom)-\(s.maxSplitTo)"
        noiseEnabled = s.noiseEnabled
        noisePacketRange = "\(s.noisePacketFrom)-\(s.noisePacketTo)"
        noiseDelayRange = "\(s.noiseDelayFrom)-\(s.noiseDelayTo)"
    }
}
