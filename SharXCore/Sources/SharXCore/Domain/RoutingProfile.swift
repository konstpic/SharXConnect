import Foundation

/// Профиль маршрутизации из анонса `sharx://routing/add/<base64(JSON)>`, заголовка `routing` (Happ / Incy) или из ответа подписки.
/// Булевы поля в JSON часто приходят строками `"true"` / `"false"`.
public struct RoutingProfile: Codable, Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var globalProxy: Bool
    public var routeOrder: String
    public var remoteDNSType: String
    public var remoteDNSDomain: String
    public var remoteDNSIP: String
    public var domesticDNSType: String
    public var domesticDNSDomain: String
    public var domesticDNSIP: String
    public var geoipURL: String
    public var geositeURL: String
    public var lastUpdated: String
    public var dnsHosts: [String: String]
    public var directSites: [String]
    public var directIP: [String]
    public var proxySites: [String]
    public var proxyIP: [String]
    public var blockSites: [String]
    public var blockIP: [String]
    public var domainStrategy: String
    public var fakeDNS: Bool
    public var useChunkFiles: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name = "Name"
        case globalProxy = "GlobalProxy"
        case routeOrder = "RouteOrder"
        case remoteDNSType = "RemoteDNSType"
        case remoteDNSDomain = "RemoteDNSDomain"
        case remoteDNSIP = "RemoteDNSIP"
        case domesticDNSType = "DomesticDNSType"
        case domesticDNSDomain = "DomesticDNSDomain"
        case domesticDNSIP = "DomesticDNSIP"
        case geoipURL = "Geoipurl"
        case geositeURL = "Geositeurl"
        case lastUpdated = "LastUpdated"
        case dnsHosts = "DnsHosts"
        case directSites = "DirectSites"
        case directIP = "DirectIp"
        case proxySites = "ProxySites"
        case proxyIP = "ProxyIp"
        case blockSites = "BlockSites"
        case blockIP = "BlockIp"
        case domainStrategy = "DomainStrategy"
        case fakeDNS = "FakeDNS"
        case useChunkFiles = "UseChunkFiles"
    }

    public init(
        id: UUID = UUID(),
        name: String,
        globalProxy: Bool,
        routeOrder: String,
        remoteDNSType: String,
        remoteDNSDomain: String,
        remoteDNSIP: String,
        domesticDNSType: String,
        domesticDNSDomain: String,
        domesticDNSIP: String,
        geoipURL: String,
        geositeURL: String,
        lastUpdated: String,
        dnsHosts: [String: String],
        directSites: [String],
        directIP: [String],
        proxySites: [String],
        proxyIP: [String],
        blockSites: [String],
        blockIP: [String],
        domainStrategy: String,
        fakeDNS: Bool,
        useChunkFiles: Bool
    ) {
        self.id = id
        self.name = name
        self.globalProxy = globalProxy
        self.routeOrder = routeOrder
        self.remoteDNSType = remoteDNSType
        self.remoteDNSDomain = remoteDNSDomain
        self.remoteDNSIP = remoteDNSIP
        self.domesticDNSType = domesticDNSType
        self.domesticDNSDomain = domesticDNSDomain
        self.domesticDNSIP = domesticDNSIP
        self.geoipURL = geoipURL
        self.geositeURL = geositeURL
        self.lastUpdated = lastUpdated
        self.dnsHosts = dnsHosts
        self.directSites = directSites
        self.directIP = directIP
        self.proxySites = proxySites
        self.proxyIP = proxyIP
        self.blockSites = blockSites
        self.blockIP = blockIP
        self.domainStrategy = domainStrategy
        self.fakeDNS = fakeDNS
        self.useChunkFiles = useChunkFiles
    }

    /// Шаблон нового профиля в UI.
    public static func newTemplate(name: String = "") -> RoutingProfile {
        RoutingProfile(
            id: UUID(),
            name: name,
            globalProxy: true,
            routeOrder: "block-proxy-direct",
            remoteDNSType: "DoH",
            remoteDNSDomain: "",
            remoteDNSIP: "",
            domesticDNSType: "DoU",
            domesticDNSDomain: "",
            domesticDNSIP: "",
            geoipURL: "",
            geositeURL: "",
            lastUpdated: "",
            dnsHosts: [:],
            directSites: [],
            directIP: [],
            proxySites: [],
            proxyIP: [],
            blockSites: [],
            blockIP: [],
            domainStrategy: "IPIfNonMatch",
            fakeDNS: false,
            useChunkFiles: true
        )
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        globalProxy = Self.decodeBool(c, key: .globalProxy)
        routeOrder = try c.decodeIfPresent(String.self, forKey: .routeOrder) ?? ""
        remoteDNSType = try c.decodeIfPresent(String.self, forKey: .remoteDNSType) ?? ""
        remoteDNSDomain = try c.decodeIfPresent(String.self, forKey: .remoteDNSDomain) ?? ""
        remoteDNSIP = try c.decodeIfPresent(String.self, forKey: .remoteDNSIP) ?? ""
        domesticDNSType = try c.decodeIfPresent(String.self, forKey: .domesticDNSType) ?? ""
        domesticDNSDomain = try c.decodeIfPresent(String.self, forKey: .domesticDNSDomain) ?? ""
        domesticDNSIP = try c.decodeIfPresent(String.self, forKey: .domesticDNSIP) ?? ""
        geoipURL = try c.decodeIfPresent(String.self, forKey: .geoipURL) ?? ""
        geositeURL = try c.decodeIfPresent(String.self, forKey: .geositeURL) ?? ""
        lastUpdated = try c.decodeIfPresent(String.self, forKey: .lastUpdated) ?? ""
        dnsHosts = try Self.decodeStringDict(c, key: .dnsHosts)
        directSites = try Self.decodeStringArray(c, key: .directSites)
        directIP = try Self.decodeStringArray(c, key: .directIP)
        proxySites = try Self.decodeStringArray(c, key: .proxySites)
        proxyIP = try Self.decodeStringArray(c, key: .proxyIP)
        blockSites = try Self.decodeStringArray(c, key: .blockSites)
        blockIP = try Self.decodeStringArray(c, key: .blockIP)
        domainStrategy = try c.decodeIfPresent(String.self, forKey: .domainStrategy) ?? ""
        fakeDNS = Self.decodeBool(c, key: .fakeDNS)
        useChunkFiles = Self.decodeBool(c, key: .useChunkFiles)
    }

    private static func decodeBool(_ c: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) -> Bool {
        if let b = try? c.decode(Bool.self, forKey: key) { return b }
        if let s = try? c.decode(String.self, forKey: key) {
            return s.lowercased() == "true" || s == "1"
        }
        return false
    }

    private static func decodeStringArray(_ c: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) throws -> [String] {
        if let arr = try? c.decode([String].self, forKey: key) { return arr }
        return []
    }

    private static func decodeStringDict(_ c: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) throws -> [String: String] {
        if let d = try? c.decode([String: String].self, forKey: key) { return d }
        return [:]
    }

    /// Адреса для `NEDNSSettings` (только явные IP из профиля; иначе публичные DNS по умолчанию).
    public func tunnelNEDNSServerAddresses() -> [String] {
        var ips: [String] = []
        for raw in [remoteDNSIP, domesticDNSIP] {
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { ips.append(s) }
        }
        return ips.isEmpty ? ["1.1.1.1", "8.8.8.8"] : ips
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(globalProxy ? "true" : "false", forKey: .globalProxy)
        try c.encode(routeOrder, forKey: .routeOrder)
        try c.encode(remoteDNSType, forKey: .remoteDNSType)
        try c.encode(remoteDNSDomain, forKey: .remoteDNSDomain)
        try c.encode(remoteDNSIP, forKey: .remoteDNSIP)
        try c.encode(domesticDNSType, forKey: .domesticDNSType)
        try c.encode(domesticDNSDomain, forKey: .domesticDNSDomain)
        try c.encode(domesticDNSIP, forKey: .domesticDNSIP)
        try c.encode(geoipURL, forKey: .geoipURL)
        try c.encode(geositeURL, forKey: .geositeURL)
        try c.encode(lastUpdated, forKey: .lastUpdated)
        try c.encode(dnsHosts, forKey: .dnsHosts)
        try c.encode(directSites, forKey: .directSites)
        try c.encode(directIP, forKey: .directIP)
        try c.encode(proxySites, forKey: .proxySites)
        try c.encode(proxyIP, forKey: .proxyIP)
        try c.encode(blockSites, forKey: .blockSites)
        try c.encode(blockIP, forKey: .blockIP)
        try c.encode(domainStrategy, forKey: .domainStrategy)
        try c.encode(fakeDNS ? "true" : "false", forKey: .fakeDNS)
        try c.encode(useChunkFiles ? "true" : "false", forKey: .useChunkFiles)
    }
}

extension RoutingProfile: Identifiable {}

/// Хранилище нескольких профилей в App Group.
public struct RoutingProfilesDocument: Codable, Sendable, Equatable {
    public var profiles: [RoutingProfile]
    public var activeProfileId: UUID?
    /// Если `false`, `RoutingProfileStore.load()` возвращает `nil` — для VPN используются встроенные правила.
    public var routingEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case profiles
        case activeProfileId
        case routingEnabled
    }

    public init(profiles: [RoutingProfile] = [], activeProfileId: UUID? = nil, routingEnabled: Bool = true) {
        self.profiles = profiles
        self.activeProfileId = activeProfileId
        self.routingEnabled = routingEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profiles = try c.decodeIfPresent([RoutingProfile].self, forKey: .profiles) ?? []
        activeProfileId = try c.decodeIfPresent(UUID.self, forKey: .activeProfileId)
        routingEnabled = try c.decodeIfPresent(Bool.self, forKey: .routingEnabled) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(profiles, forKey: .profiles)
        try c.encodeIfPresent(activeProfileId, forKey: .activeProfileId)
        try c.encode(routingEnabled, forKey: .routingEnabled)
    }
}

public enum RoutingAnnounceError: Error, Sendable {
    case invalidBase64
    case invalidJSON
    case payloadTooLarge
}

/// Декодирование сегмента URL после `.../add/` в `RoutingProfile`.
public enum RoutingAnnounceDecoder: Sendable {
    public static let maxDecodedByteCount = 512 * 1024

    public static func decodeProfile(base64Payload: String) throws -> RoutingProfile {
        let trimmed = base64Payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw RoutingAnnounceError.invalidBase64
        }
        var s = trimmed
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let pad = 4 - s.count % 4
        if pad != 4 {
            s.append(String(repeating: "=", count: pad))
        }
        guard let data = Data(base64Encoded: s, options: [.ignoreUnknownCharacters]) else {
            throw RoutingAnnounceError.invalidBase64
        }
        guard data.count <= maxDecodedByteCount else {
            throw RoutingAnnounceError.payloadTooLarge
        }
        do {
            return try JSONDecoder().decode(RoutingProfile.self, from: data)
        } catch {
            throw RoutingAnnounceError.invalidJSON
        }
    }
}

/// Сохранение и загрузка в App Group (основное приложение и extension).
public enum RoutingProfileStore {
    private static let lock = NSLock()

    /// Активный профиль для туннеля (как раньше `load()`).
    public static func load() -> RoutingProfile? {
        let doc = loadDocument()
        guard doc.routingEnabled else { return nil }
        guard let aid = doc.activeProfileId else { return nil }
        return doc.profiles.first { $0.id == aid }
    }

    public static func loadDocument() -> RoutingProfilesDocument {
        lock.lock()
        defer { lock.unlock() }
        migrateLegacyIfNeededUnlocked()
        guard let url = AppGroupPaths.routingProfilesDocumentURL,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              var doc = try? JSONDecoder().decode(RoutingProfilesDocument.self, from: data)
        else {
            return RoutingProfilesDocument()
        }
        if let a = doc.activeProfileId, !doc.profiles.contains(where: { $0.id == a }) {
            doc.activeProfileId = doc.profiles.first?.id
        }
        return doc
    }

    public static func saveDocument(_ document: RoutingProfilesDocument) throws {
        lock.lock()
        defer { lock.unlock() }
        _ = try AppGroupPaths.ensureContainer()
        guard let url = AppGroupPaths.routingProfilesDocumentURL else {
            throw AppGroupError.noContainer
        }
        let data = try JSONEncoder().encode(document)
        try data.write(to: url, options: [.atomic])
    }

    public static func setActiveProfile(id: UUID?) throws {
        var doc = loadDocument()
        if let id {
            guard doc.profiles.contains(where: { $0.id == id }) else { return }
            doc.activeProfileId = id
        } else {
            doc.activeProfileId = nil
        }
        try saveDocument(doc)
    }

    /// Глобально включает или выключает применение профилей маршрутизации к VPN.
    public static func setRoutingEnabled(_ enabled: Bool) throws {
        var doc = loadDocument()
        doc.routingEnabled = enabled
        try saveDocument(doc)
    }

    /// Добавить или обновить профиль. Совпадение по `id` или по непустому `name`.
    /// Активный профиль назначается только если до этого список был пуст.
    /// - Returns: Canonical profile id after merge (for `setActiveProfile`).
    @discardableResult
    public static func upsert(_ profile: RoutingProfile) throws -> UUID {
        var doc = loadDocument()
        let hadNoProfiles = doc.profiles.isEmpty
        var p = profile
        let nameTrim = p.name.trimmingCharacters(in: .whitespacesAndNewlines)

        if let i = doc.profiles.firstIndex(where: { $0.id == p.id }) {
            doc.profiles[i] = p
        } else if !nameTrim.isEmpty,
                  let i = doc.profiles.firstIndex(where: {
                      $0.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(nameTrim) == .orderedSame
                  })
        {
            p.id = doc.profiles[i].id
            doc.profiles[i] = p
        } else {
            doc.profiles.append(p)
        }

        if hadNoProfiles {
            doc.activeProfileId = p.id
        }
        try saveDocument(doc)
        return p.id
    }

    public static func updateProfile(_ profile: RoutingProfile) throws {
        var doc = loadDocument()
        guard let i = doc.profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        doc.profiles[i] = profile
        try saveDocument(doc)
    }

    public static func removeProfile(id: UUID) throws {
        var doc = loadDocument()
        doc.profiles.removeAll { $0.id == id }
        if doc.activeProfileId == id {
            doc.activeProfileId = doc.profiles.first?.id
        }
        try saveDocument(doc)
        GeoDataDownloader.forgetProfile(id: id)
    }

    /// Удалить все профили и файл документа (и зачистить legacy).
    public static func remove() throws {
        lock.lock()
        defer { lock.unlock() }
        if let url = AppGroupPaths.routingProfilesDocumentURL, FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        if let leg = AppGroupPaths.routingProfileLegacyURL, FileManager.default.fileExists(atPath: leg.path) {
            try? FileManager.default.removeItem(at: leg)
        }
    }

    /// Добавить новый профиль из шаблона и вернуть его id.
    @discardableResult
    public static func appendNewProfile(_ profile: RoutingProfile) throws -> UUID {
        var doc = loadDocument()
        let hadNoProfiles = doc.profiles.isEmpty
        var p = profile
        if doc.profiles.contains(where: { $0.id == p.id }) {
            p.id = UUID()
        }
        doc.profiles.append(p)
        if hadNoProfiles || doc.activeProfileId == nil {
            doc.activeProfileId = p.id
        }
        try saveDocument(doc)
        return p.id
    }

    private static func migrateLegacyIfNeededUnlocked() {
        guard let newUrl = AppGroupPaths.routingProfilesDocumentURL,
              let legacyUrl = AppGroupPaths.routingProfileLegacyURL
        else { return }
        if FileManager.default.fileExists(atPath: newUrl.path) { return }
        guard FileManager.default.fileExists(atPath: legacyUrl.path),
              let data = try? Data(contentsOf: legacyUrl),
              let profile = try? JSONDecoder().decode(RoutingProfile.self, from: data)
        else { return }
        let doc = RoutingProfilesDocument(profiles: [profile], activeProfileId: profile.id)
        guard let encoded = try? JSONEncoder().encode(doc) else { return }
        try? encoded.write(to: newUrl, options: [.atomic])
        try? FileManager.default.removeItem(at: legacyUrl)
    }
}
