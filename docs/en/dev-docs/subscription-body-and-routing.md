# Subscription body, directives and embedded routing

## Node list parsing

`SubscriptionParser.parse` consumes **plaintext** after HTTP. The app expects the subscription body in the clear (TLS protects the channel); there is no longer a separate client-side encryption layer.

Supported input shapes:

1. **Share-link lines** — one per line; recognised prefixes are `vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://` / `hysteria2://`. Node name is the URL-decoded fragment after `#`.
2. **Base64** — if the whole payload looks Base64-encoded, it is decoded and the JSON / line parsers run again.
3. **JSON** — if the root (or array elements) are sing-box / xray configs with `outbounds`, the parser picks the main proxy outbound (`tag: proxy`, otherwise the first supported one). The protocol field can be named **`protocol`** (Xray) or **`type`** (sing-box). The object is normalised to Xray form for LibXray (sing-box Trojan with `server` / `transport` is converted; a ready xray outbound is passed through). If outbounds are missing and the JSON leaves contain share-link strings, they are harvested and re-parsed.
4. **Free text** — if no line-based nodes are found, the body is scanned with a regex for embedded `vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://`, `hysteria2://` substrings (dedup by full string).

Errors:

- `emptyPayload` — empty after trim.
- `noRecognizedLinks` — no supported link type found.
- `receivedMarkupInsteadOfSubscription` — response starts like HTML (`<!DOCTYPE`, `<html` …). The client expects raw subscription text, not a web page.

**Note:** the tunnel only starts for supported protocols available in the current LibXray build — see [protocols-and-vless-params.md](protocols-and-vless-params.md).

---

## Subscription directives

The client reads the same set of `key: value` pairs from two places:

1. As **HTTP response headers** on the subscription response (names are case-insensitive).
2. As `#key: value` / `#key value` lines **at the top of the body** — *before* the first share link / base64 blob. Only the leading block is scanned; once a non-`#` line appears, directive parsing stops.

Both paths are accepted, but **the HTTP header wins** over a body directive when the same key is present in both places (`SubscriptionRefreshService.refresh` does `merged = body.merging(headers) { $1 }`). Reason: the header is harder to stale via CDN caches or panel templates and reflects server state more faithfully.

The authoritative registry of keys lives in `SubscriptionBodyDirectives.knownKeys` (all lowercase):

| Key | Value type | Effect | Storage |
|-----|------------|--------|---------|
| `profile-title` | `string` or `base64:<utf8>` | Overrides the subscription display name (card, settings screen). If empty / missing, the local name entered by the user is used. | `SubscriptionEntity.remoteDisplayName` |
| `subscription-userinfo` | raw Happ string (`upload=…; download=…; total=…; expire=…`) | Stored as-is for traffic / expiry rendering; parsed on the UI side. | `SubscriptionEntity.subscriptionUserInfoRaw` |
| `profile-update-interval` | integer **hours** | Panel hint for auto-refresh cadence. Effective interval = `max(userInterval, panelHours × 3600)` — the panel can only **slow down** refreshes compared to the user setting, never push them below 5 min. | `SubscriptionEntity.panelProfileUpdateIntervalHours` |
| `support-url` | URL | Shows a "Support" button on the card (Telegram / web / mailto …). Standard sanitisation applies: the URL must have a non-empty scheme. | `SubscriptionEntity.supportURLString` |
| `profile-web-page-url` | URL | "Website" button on the card — panel / user cabinet. | `SubscriptionEntity.webPageURLString` |
| `announce` | `string` or `base64:<utf8>` | Short panel announcement shown on the card. Text is trimmed to 200 characters. | `SubscriptionEntity.announceText` |
| `routing-enable` | bool (Happ semantics) | The panel can **disable** app-side routing for this subscription (`false` / `0` / `no` / `off` / any non-true token). `true` enables it. Missing key → `nil` (the app uses its global flag). | `SubscriptionEntity.panelRoutingEnabled` + `RoutingProfileStore.setRoutingEnabled` |
| `hide-source-url` | bool (Happ semantics) | `true` → the "Subscription settings" screen **hides** the source-URL section. The user cannot see or copy the URL. Deleting the whole subscription is still available. Missing key → value is preserved (a refresh without the directive does not reset a previously hidden URL). | `SubscriptionEntity.hideSourceURL` |

### Value parsing

- **Bool (`routing-enable`, `hide-source-url`)** — `SubscriptionBodyDirectives.parseBool`. `true` / `1` / `yes` / `on` (case-insensitive, trimmed) → `true`. Any other **non-empty** value → `false`. Empty / missing → `nil` (do not touch state).
- **`base64:<...>` prefix** (`profile-title`, `announce`) — `SubscriptionBodyDirectives.decodeMaybeBase64`. The prefix is stripped and the payload is UTF-8 decoded; on failure the value is ignored (`nil`). The prefix is case-insensitive; any whitespace after the colon is allowed.
- **Interval** (`profile-update-interval`) — `SubscriptionFetcher.parseProfileUpdateIntervalHours`: strictly `Int > 0`, otherwise `nil`.

### Example body with leading directives

```text
#profile-title: base64:TXkgVlBO
#subscription-userinfo: upload=123; download=456; total=10737418240; expire=1735689600
#profile-update-interval: 12
#support-url: https://t.me/my_support_bot
#profile-web-page-url: https://panel.example.com/cabinet
#announce: base64:SGVsbG8sIHRoaXMgaXMgYW4gYW5ub3VuY2VtZW50
#routing-enable: true
#hide-source-url: true
vless://uuid@example.com:443?security=reality&type=tcp#de-node
vless://uuid@example.com:443?security=reality&type=tcp#nl-node
```

### Equivalent HTTP response

```http
HTTP/1.1 200 OK
Content-Type: text/plain; charset=utf-8
profile-title: base64:TXkgVlBO
subscription-userinfo: upload=123; download=456; total=10737418240; expire=1735689600
profile-update-interval: 12
support-url: https://t.me/my_support_bot
profile-web-page-url: https://panel.example.com/cabinet
announce: base64:SGVsbG8sIHRoaXMgaXMgYW4gYW5ub3VuY2VtZW50
routing-enable: true
hide-source-url: true

vless://uuid@example.com:443?security=reality&type=tcp#de-node
vless://uuid@example.com:443?security=reality&type=tcp#nl-node
```

### Happ / Incy compatibility

Key names, separators (`key: value` or `key value` with a single space) and the boolean semantics are compatible with panels targeting Happ / Incy clients. The `hide-source-url` key is SharX Connect-specific but follows the same naming style, and a panel can safely advertise it to every client: clients that don't know the key simply ignore it.

---

## Embedded routing profile in JSON

`SubscriptionRoutingExtractor.extract` looks for a routing profile **inside a JSON body**, without replacing the node parser.

Top-level candidate keys (case-insensitive):

- `routing`, `routingProfile`, `Routing`, `routing_profile`
- `announce`, `routing_announce`, `routingAnnounce`

Value may be:

- **Base64 string** — decoded via `RoutingAnnounceDecoder` (same format as the payload in `sharx://routing/add/…`).
- **Nested JSON object** — decoded as `RoutingProfile`.

If the root JSON has a `GlobalProxy` / `globalProxy` field, the whole object is treated as a `RoutingProfile`.

On successful extraction the profile is handed to `RoutingProfileStore.upsert` (an empty name is back-filled from the subscription display name when needed).

---

## See also

- [HTTP request](subscription-http.md)
- [RoutingProfile schema](routing-profile-schema.md)
- [Tunnel protocols](protocols-and-vless-params.md)

[Russian version](../../ru/dev-docs/subscription-body-and-routing.md)
