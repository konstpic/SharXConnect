import Foundation
@testable import SharXCore
import Testing

@Suite("TLS fragment parameter generator — presets and randomized")
struct TLSFragmentParameterGeneratorTests {
    @Test("All presets enable fragmentation, otherwise toolbar-picking one wouldn't do anything")
    func allPresetsEnableFragmentation() {
        for preset in TLSFragmentParameterGenerator.BrowserPreset.allCases {
            let s = TLSFragmentParameterGenerator.preset(preset)
            #expect(s.fragmentEnabled == true, "preset \(preset.rawValue) must enable fragmentation")
        }
    }

    @Test("Each preset has a consistent range (`from <= to`) for every numeric field")
    func allPresetRangesAreConsistent() {
        for preset in TLSFragmentParameterGenerator.BrowserPreset.allCases {
            let s = TLSFragmentParameterGenerator.preset(preset)
            #expect(s.lengthFrom <= s.lengthTo, "length range for \(preset.rawValue)")
            #expect(s.intervalFrom <= s.intervalTo, "interval range for \(preset.rawValue)")
            #expect(s.maxSplitFrom <= s.maxSplitTo, "maxSplit range for \(preset.rawValue)")
            #expect(s.noisePacketFrom <= s.noisePacketTo, "noise packet range for \(preset.rawValue)")
            #expect(s.noiseDelayFrom <= s.noiseDelayTo, "noise delay range for \(preset.rawValue)")
        }
    }

    @Test("Chrome / Firefox / Edge presets use a TCP packets range (not tlshello) as that's the whole point")
    func tcpPresetsUseNumericPacketsRange() {
        #expect(TLSFragmentParameterGenerator.preset(.chrome).packetsXray.contains("-"))
        #expect(TLSFragmentParameterGenerator.preset(.firefox).packetsXray.contains("-"))
        #expect(TLSFragmentParameterGenerator.preset(.edge).packetsXray.contains("-"))
        #expect(TLSFragmentParameterGenerator.preset(.aggressive).packetsXray.contains("-"))
    }

    @Test("Safari / StealthTLS / HappDefault target Client Hello via packets=\"tlshello\"")
    func tlshelloPresetsUseTlsHelloMode() {
        #expect(TLSFragmentParameterGenerator.preset(.safari).packetsXray == "tlshello")
        #expect(TLSFragmentParameterGenerator.preset(.stealthTLS).packetsXray == "tlshello")
        #expect(TLSFragmentParameterGenerator.preset(.happDefault).packetsXray == "tlshello")
    }

    @Test("Aggressive preset uses the tightest fragments (length from 1 — smallest possible chunk)")
    func aggressivePresetHasSmallestFragments() {
        let aggressive = TLSFragmentParameterGenerator.preset(.aggressive)
        #expect(aggressive.lengthFrom <= 5)
        #expect(aggressive.intervalFrom == 0)
    }

    @Test("Stealth TLS and Safari presets enable noise — that's why they're separate profiles")
    func stealthAndSafariEnableNoise() {
        #expect(TLSFragmentParameterGenerator.preset(.stealthTLS).noiseEnabled == true)
        #expect(TLSFragmentParameterGenerator.preset(.safari).noiseEnabled == true)
    }

    @Test("Preset localization keys follow the documented scheme `tls.preset.<rawValue>`")
    func presetLocalizationKeys() {
        for preset in TLSFragmentParameterGenerator.BrowserPreset.allCases {
            #expect(preset.localizationKey == "tls.preset.\(preset.rawValue)")
        }
    }

    @Test("randomized() produces a consistent, fragmentation-enabled FormState on every call")
    func randomizedIsSelfConsistent() {
        for _ in 0 ..< 32 {
            let s = TLSFragmentParameterGenerator.randomized()
            #expect(s.fragmentEnabled == true)
            #expect(s.lengthFrom <= s.lengthTo)
            #expect(s.intervalFrom <= s.intervalTo)
            #expect(s.maxSplitFrom <= s.maxSplitTo)
            #expect(s.noisePacketFrom <= s.noisePacketTo)
            #expect(s.noiseDelayFrom <= s.noiseDelayTo)
        }
    }
}
