import Foundation

/// Значения полей фрагментации (как в Happ): генератор и пресет по умолчанию.
public enum TLSFragmentParameterGenerator: Sendable {
    public struct FormState: Sendable, Equatable {
        public var fragmentEnabled: Bool
        /// Для Xray `fragment.packets`: `tlshello` или диапазон вроде `1-3`.
        public var packetsXray: String
        public var lengthFrom: Int
        public var lengthTo: Int
        public var intervalFrom: Int
        public var intervalTo: Int
        public var maxSplitFrom: Int
        public var maxSplitTo: Int
        public var noiseEnabled: Bool
        public var noisePacketFrom: Int
        public var noisePacketTo: Int
        public var noiseDelayFrom: Int
        public var noiseDelayTo: Int

        public init(
            fragmentEnabled: Bool = true,
            packetsXray: String = "tlshello",
            lengthFrom: Int = 100,
            lengthTo: Int = 200,
            intervalFrom: Int = 10,
            intervalTo: Int = 20,
            maxSplitFrom: Int = 1,
            maxSplitTo: Int = 3,
            noiseEnabled: Bool = false,
            noisePacketFrom: Int = 32,
            noisePacketTo: Int = 128,
            noiseDelayFrom: Int = 5,
            noiseDelayTo: Int = 25
        ) {
            self.fragmentEnabled = fragmentEnabled
            self.packetsXray = packetsXray
            self.lengthFrom = lengthFrom
            self.lengthTo = lengthTo
            self.intervalFrom = intervalFrom
            self.intervalTo = intervalTo
            self.maxSplitFrom = maxSplitFrom
            self.maxSplitTo = maxSplitTo
            self.noiseEnabled = noiseEnabled
            self.noisePacketFrom = noisePacketFrom
            self.noisePacketTo = noisePacketTo
            self.noiseDelayFrom = noiseDelayFrom
            self.noiseDelayTo = noiseDelayTo
        }
    }

    /// Близко к типичным значениям Happ: tlshello, длина/интервал, max split 1–3, шумы выкл.
    public static var happLikeDefaults: FormState {
        FormState(
            fragmentEnabled: true,
            packetsXray: "tlshello",
            lengthFrom: 100,
            lengthTo: 200,
            intervalFrom: 10,
            intervalTo: 20,
            maxSplitFrom: 1,
            maxSplitTo: 3,
            noiseEnabled: false,
            noisePacketFrom: 32,
            noisePacketTo: 128,
            noiseDelayFrom: 5,
            noiseDelayTo: 25
        )
    }

    // MARK: - Browser / DPI-bypass presets

    /// Известные профили фрагментации, подобранные под реальные паттерны
    /// браузеров и популярные DPI-обходчики. В отличие от `randomized()`
    /// эти значения проверены сообществом и чаще «пробивают» типовые
    /// DPI-установки (ТСПУ и т.п.), когда дефолтный `tlshello + 100-200`
    /// не справляется.
    public enum BrowserPreset: String, CaseIterable, Sendable, Identifiable {
        /// Балансированный дефолт: Client Hello + длинные фрагменты.
        /// Ок для лёгких DPI, большинство панелей так и поставляют.
        case happDefault
        /// Chrome-like: короткие TCP-фрагменты первых 1–3 пакетов,
        /// небольшие интервалы. Часто лучший вариант для ТСПУ.
        case chrome
        /// Firefox-like: средние фрагменты 1–3 пакетов с бо́льшими
        /// задержками — полезно там, где DPI ловит «слишком быстрый»
        /// обмен.
        case firefox
        /// Safari/iOS-like: расщепляется только Client Hello,
        /// фрагменты чуть больше чем у Chrome, с шумами для маскировки.
        case safari
        /// Edge-like: TCP-фрагментация с более широким диапазоном
        /// max-split, стабильный вариант для жёстких корпоративных DPI.
        case edge
        /// Zapret/GoodbyeDPI-агрессивный: минимальные куски первых
        /// 1–5 пакетов, нулевой интервал. Самая «пробивная», но иногда
        /// ломает стабильность соединения.
        case aggressive
        /// Стелс-TLS: tlshello + узкие длины + шумы. Подходит для
        /// маршрутов, где нужно именно скрыть сигнатуру Client Hello.
        case stealthTLS

        public var id: String { rawValue }

        /// Ключ для локализации в `Localizable.xcstrings`.
        public var localizationKey: String {
            "tls.preset.\(rawValue)"
        }
    }

    /// Возвращает `FormState` для выбранного пресета. Все пресеты
    /// включают `fragmentEnabled = true`; `noiseEnabled` управляется
    /// индивидуально — там, где шумы реально помогают.
    public static func preset(_ preset: BrowserPreset) -> FormState {
        switch preset {
        case .happDefault:
            return happLikeDefaults

        case .chrome:
            return FormState(
                fragmentEnabled: true,
                packetsXray: "1-3",
                lengthFrom: 10, lengthTo: 50,
                intervalFrom: 1, intervalTo: 8,
                maxSplitFrom: 1, maxSplitTo: 3,
                noiseEnabled: false,
                noisePacketFrom: 32, noisePacketTo: 128,
                noiseDelayFrom: 5, noiseDelayTo: 25
            )

        case .firefox:
            return FormState(
                fragmentEnabled: true,
                packetsXray: "1-3",
                lengthFrom: 20, lengthTo: 100,
                intervalFrom: 5, intervalTo: 15,
                maxSplitFrom: 1, maxSplitTo: 3,
                noiseEnabled: false,
                noisePacketFrom: 32, noisePacketTo: 128,
                noiseDelayFrom: 5, noiseDelayTo: 25
            )

        case .safari:
            return FormState(
                fragmentEnabled: true,
                packetsXray: "tlshello",
                lengthFrom: 30, lengthTo: 80,
                intervalFrom: 3, intervalTo: 12,
                maxSplitFrom: 2, maxSplitTo: 5,
                noiseEnabled: true,
                noisePacketFrom: 48, noisePacketTo: 160,
                noiseDelayFrom: 8, noiseDelayTo: 30
            )

        case .edge:
            return FormState(
                fragmentEnabled: true,
                packetsXray: "1-5",
                lengthFrom: 5, lengthTo: 30,
                intervalFrom: 3, intervalTo: 10,
                maxSplitFrom: 1, maxSplitTo: 4,
                noiseEnabled: false,
                noisePacketFrom: 32, noisePacketTo: 128,
                noiseDelayFrom: 5, noiseDelayTo: 25
            )

        case .aggressive:
            return FormState(
                fragmentEnabled: true,
                packetsXray: "1-5",
                lengthFrom: 1, lengthTo: 10,
                intervalFrom: 0, intervalTo: 5,
                maxSplitFrom: 1, maxSplitTo: 3,
                noiseEnabled: false,
                noisePacketFrom: 16, noisePacketTo: 64,
                noiseDelayFrom: 1, noiseDelayTo: 5
            )

        case .stealthTLS:
            return FormState(
                fragmentEnabled: true,
                packetsXray: "tlshello",
                lengthFrom: 6, lengthTo: 24,
                intervalFrom: 2, intervalTo: 10,
                maxSplitFrom: 2, maxSplitTo: 6,
                noiseEnabled: true,
                noisePacketFrom: 24, noisePacketTo: 96,
                noiseDelayFrom: 3, noiseDelayTo: 20
            )
        }
    }

    /// Случайный набор в разумных пределах (для подбора под DPI).
    public static func randomized() -> FormState {
        var rng = SystemRandomNumberGenerator()
        let tlsMode = Bool.random(using: &rng)
        let packets: String
        if tlsMode {
            packets = "tlshello"
        } else {
            let a = Int.random(in: 1 ... 3, using: &rng)
            let b = Int.random(in: max(a, 2) ... 8, using: &rng)
            packets = "\(a)-\(b)"
        }
        let lf = Int.random(in: 60 ... 140, using: &rng)
        let lt = Int.random(in: max(lf + 20, 160) ... 320, using: &rng)
        let df = Int.random(in: 4 ... 18, using: &rng)
        let dt = Int.random(in: max(df, 12) ... 45, using: &rng)
        let sf = Int.random(in: 1 ... 2, using: &rng)
        let st = Int.random(in: max(sf, 3) ... 8, using: &rng)
        let noiseOn = Bool.random(using: &rng)
        let npf = Int.random(in: 16 ... 64, using: &rng)
        let npt = Int.random(in: max(npf + 8, 80) ... 200, using: &rng)
        let ndf = Int.random(in: 3 ... 12, using: &rng)
        let ndt = Int.random(in: max(ndf, 15) ... 40, using: &rng)
        return FormState(
            fragmentEnabled: true,
            packetsXray: packets,
            lengthFrom: lf,
            lengthTo: lt,
            intervalFrom: df,
            intervalTo: dt,
            maxSplitFrom: sf,
            maxSplitTo: st,
            noiseEnabled: noiseOn,
            noisePacketFrom: npf,
            noisePacketTo: npt,
            noiseDelayFrom: ndf,
            noiseDelayTo: ndt
        )
    }
}
