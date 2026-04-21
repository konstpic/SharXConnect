import Foundation

/// Скачивает `geoip.dat` / `geosite.dat` из полей `RoutingProfile` в папку App Group `geo/`
/// и хранит метаданные, чтобы не перекачивать одинаковый контент на каждом refresh подписки.
///
/// Проверка «нужно ли обновлять»:
/// 1. URL сменился с последней успешной загрузки (или файла нет физически).
/// 2. Иначе сравнивается `RoutingProfile.LastUpdated` — если панель прислала более позднее значение,
///    качаем заново.
///
/// Сервис идемпотентен: если файлы уже свежие, `update(for:)` возвращает пустой `updated`.
public enum GeoDataDownloader: Sendable {
    /// HTTP timeout одного файла. Длинные ответы панелей ломают автообновление — лучше
    /// упасть с ошибкой, чем держать очередь refresh'ей часами.
    public static let downloadTimeout: TimeInterval = 180

    public struct Update: Sendable, Equatable {
        public var geoipDownloaded: Bool
        public var geositeDownloaded: Bool
        public var errors: [String]

        public var didUpdateAnything: Bool { geoipDownloaded || geositeDownloaded }

        public init(geoipDownloaded: Bool = false, geositeDownloaded: Bool = false, errors: [String] = []) {
            self.geoipDownloaded = geoipDownloaded
            self.geositeDownloaded = geositeDownloaded
            self.errors = errors
        }
    }

    /// Мини-БД «что мы уже скачали по этому профилю». Лежит в `geo/metadata.json`.
    /// Версионируем явно, на будущее.
    public struct Metadata: Codable, Sendable, Equatable {
        public struct Entry: Codable, Sendable, Equatable {
            public var geoipURL: String
            public var geositeURL: String
            /// `LastUpdated` из профиля на момент успешной загрузки.
            public var lastUpdated: String

            public init(geoipURL: String = "", geositeURL: String = "", lastUpdated: String = "") {
                self.geoipURL = geoipURL
                self.geositeURL = geositeURL
                self.lastUpdated = lastUpdated
            }
        }

        public var version: Int
        public var entries: [String: Entry]

        public init(version: Int = 1, entries: [String: Entry] = [:]) {
            self.version = version
            self.entries = entries
        }
    }

    // MARK: - Public API

    /// Если у профиля указаны URL и их контент мог измениться, скачивает `geoip.dat`/`geosite.dat`.
    /// Отдаёт результат (какие файлы были обновлены), чтобы UI мог показать баннер.
    @discardableResult
    public static func update(for profile: RoutingProfile, force: Bool = false) async -> Update {
        let gip = profile.geoipURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let gsite = profile.geositeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !gip.isEmpty || !gsite.isEmpty else { return Update() }

        guard let geoDir = AppGroupPaths.geoDataDirectoryURL else {
            return Update(errors: ["No App Group directory for geo files"])
        }
        do {
            _ = try AppGroupPaths.ensureContainer()
            try FileManager.default.createDirectory(at: geoDir, withIntermediateDirectories: true)
        } catch {
            return Update(errors: [error.localizedDescription])
        }

        var metadata = loadMetadata()
        let key = profile.id.uuidString
        let previous = metadata.entries[key] ?? Metadata.Entry()

        var update = Update()

        let geoipPath = geoDir.appendingPathComponent("geoip.dat", isDirectory: false)
        if !gip.isEmpty {
            let needIP = force
                || !FileManager.default.fileExists(atPath: geoipPath.path)
                || previous.geoipURL != gip
                || isNewerThan(profile.lastUpdated, than: previous.lastUpdated)
            if needIP {
                if let error = await download(urlString: gip, to: geoipPath) {
                    update.errors.append(error)
                } else {
                    update.geoipDownloaded = true
                }
            }
        }

        let geositePath = geoDir.appendingPathComponent("geosite.dat", isDirectory: false)
        if !gsite.isEmpty {
            let needSite = force
                || !FileManager.default.fileExists(atPath: geositePath.path)
                || previous.geositeURL != gsite
                || isNewerThan(profile.lastUpdated, than: previous.lastUpdated)
            if needSite {
                if let error = await download(urlString: gsite, to: geositePath) {
                    update.errors.append(error)
                } else {
                    update.geositeDownloaded = true
                }
            }
        }

        // Persist metadata only if at least one leg completed cleanly; partial success still tracked
        // so the untouched leg is not needlessly re-downloaded on the next refresh.
        if update.didUpdateAnything {
            metadata.entries[key] = Metadata.Entry(
                geoipURL: gip,
                geositeURL: gsite,
                lastUpdated: profile.lastUpdated
            )
            saveMetadata(metadata)
        }

        return update
    }

    /// Удаляет запись метаданных при удалении профиля (файлы `geoip.dat` / `geosite.dat` общие и не трогаем).
    public static func forgetProfile(id: UUID) {
        var metadata = loadMetadata()
        if metadata.entries.removeValue(forKey: id.uuidString) != nil {
            saveMetadata(metadata)
        }
    }

    // MARK: - Internal

    /// Unix-timestamp строка (`"1712345678"` или ISO-8601 — оба попадаются у панелей): «новый > старый».
    /// Непустое vs пустое → всегда «новее». Идентичные → «не новее».
    static func isNewerThan(_ lhs: String, than rhs: String) -> Bool {
        let a = lhs.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = rhs.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return false }
        if b.isEmpty { return true }
        if a == b { return false }
        if let ai = Double(a), let bi = Double(b) {
            return ai > bi
        }
        let iso = ISO8601DateFormatter()
        if let ad = iso.date(from: a), let bd = iso.date(from: b) {
            return ad > bd
        }
        // Последний шанс: строковое сравнение (ISO-подобные отформатированные даты сортируются корректно).
        return a > b
    }

    private static func download(urlString: String, to dest: URL) async -> String? {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else {
            return "Invalid geo URL: \(urlString)"
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = downloadTimeout
        do {
            let (tmp, response) = try await URLSession.shared.download(for: request)
            if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
                return "HTTP \(http.statusCode) for \(url.absoluteString)"
            }
            let parent = dest.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            // `URLSession.download` deletes its temp file when the tuple is released — copy, don't move.
            try FileManager.default.copyItem(at: tmp, to: dest)
            try? FileManager.default.removeItem(at: tmp)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private static var metadataURL: URL? {
        AppGroupPaths.geoDataDirectoryURL?.appendingPathComponent("metadata.json", isDirectory: false)
    }

    private static func loadMetadata() -> Metadata {
        guard let url = metadataURL,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(Metadata.self, from: data)
        else {
            return Metadata()
        }
        return decoded
    }

    private static func saveMetadata(_ metadata: Metadata) {
        guard let url = metadataURL else { return }
        do {
            let parent = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(metadata)
            try data.write(to: url, options: [.atomic])
        } catch {
            // Не смогли записать — не страшно, в следующий раз просто перекачаем.
        }
    }
}
