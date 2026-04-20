import Foundation

/// Проверка JSON для xray перед записью в App Group / передачей в LibXray.
///
/// **Аудит LibXray:** в продакшен-сборке это локальный ``binaryTarget`` (`Vendor/LibXrayLocal/LibXray.xcframework`),
/// собранный из [XTLS/libXray](https://github.com/XTLS/libXray) без исходников в этом репозитории — поведение рантайма
/// не проверяется статически. Поэтому здесь жёстко
/// валидируем **наш** сгенерированный JSON: один inbound `tun`, без секции `api` и прочих локальных
/// inbound-протоколов в духе [обсуждения неаутентифицированного localhost SOCKS в клиентах](https://habr.com/ru/articles/1020080/).
public enum XrayGeneratedConfigValidator: Sendable {
    /// Ключи верхнего уровня xray, которые не должны появляться в конфиге SharX (расширяем по мере необходимости).
    private static let forbiddenRootKeys: Set<String> = [
        "api",
        "metrics",
    ]

    public static func validateSharXTunnelConfigJSON(_ data: Data) throws {
        let root: [String: Any]
        do {
            guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw XrayConfigValidationError.notJSONObject
            }
            root = parsed
        } catch let error as XrayConfigValidationError {
            throw error
        } catch {
            throw XrayConfigValidationError.jsonParse(error)
        }

        for key in forbiddenRootKeys where root[key] != nil {
            throw XrayConfigValidationError.forbiddenTopLevelKey(key)
        }

        guard let inbounds = root["inbounds"] as? [Any] else {
            throw XrayConfigValidationError.inboundsMissing
        }
        guard inbounds.count == 1 else {
            throw XrayConfigValidationError.inboundCount(inbounds.count)
        }
        guard let inbound = inbounds[0] as? [String: Any] else {
            throw XrayConfigValidationError.inboundNotObject
        }

        let tag = inbound["tag"] as? String
        let proto = (inbound["protocol"] as? String)?.lowercased()
        guard tag == "tun-in", proto == "tun" else {
            throw XrayConfigValidationError.inboundNotTun(tag: tag, protocol: inbound["protocol"] as? String)
        }
    }
}

public enum XrayConfigValidationError: Error, Sendable, LocalizedError {
    case notJSONObject
    case jsonParse(Error)
    case forbiddenTopLevelKey(String)
    case inboundsMissing
    case inboundCount(Int)
    case inboundNotObject
    case inboundNotTun(tag: String?, protocol: String?)

    public var errorDescription: String? {
        switch self {
        case .notJSONObject:
            return "The tunnel configuration is not a JSON object."
        case .jsonParse(let underlying):
            return "Failed to parse the tunnel configuration JSON: \(underlying.localizedDescription)"
        case let .forbiddenTopLevelKey(key):
            return "Top-level parameter “\(key)” is not allowed in the configuration."
        case .inboundsMissing:
            return "The configuration is missing or has an invalid inbounds array."
        case let .inboundCount(n):
            return "Expected exactly one inbound (tun); got \(n)."
        case .inboundNotObject:
            return "An inbounds entry must be an object."
        case let .inboundNotTun(tag, proto):
            let t = tag ?? "—"
            let p = proto ?? "—"
            return "The only inbound must be tun with tag tun-in; current tag=\(t), protocol=\(p)."
        }
    }
}
