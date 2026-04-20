import Foundation

enum DeepLinkParser {
    /// `sharx://add?url=...&name=...`
    static func parseAddSubscription(_ url: URL) -> (url: URL, name: String?)? {
        guard url.scheme?.lowercased() == "sharx" else { return nil }
        guard url.host?.lowercased() == "add" else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems
        else {
            return nil
        }
        var dict: [String: String] = [:]
        for item in items {
            if let v = item.value {
                dict[item.name.lowercased()] = v
            }
        }
        guard let urlString = dict["url"],
              let subURL = URL(string: urlString)
        else {
            return nil
        }
        let name = dict["name"].flatMap { $0.removingPercentEncoding }
        return (subURL, name)
    }

    /// `sharx://routing/add/<base64(JSON)>` — сегмент после `add/`.
    static func parseRoutingAddPayload(_ url: URL) -> String? {
        guard url.scheme?.lowercased() == "sharx" else { return nil }
        guard url.host?.lowercased() == "routing" else { return nil }
        let comps = url.pathComponents
        guard comps.count >= 3,
              comps[1].lowercased() == "add"
        else {
            return nil
        }
        return comps.dropFirst(2).joined(separator: "/")
    }
}
