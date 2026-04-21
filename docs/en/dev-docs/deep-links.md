# Deep-Links

The app registers several URL schemes (see `CFBundleURLTypes` in
`AppInfo.plist`):

| Scheme | Role |
| --- | --- |
| `sharx://` | Primary SharX Connect scheme. Used by internal QR codes and by the docs. |
| `happ://` | Community alias, same deep-link shapes. Useful when migrating a user from Happ. |
| `incy://` | Community alias, same deep-link shapes. Useful when migrating a user from Incy. |

The list is kept in one place — `DeepLinkParser.supportedSchemes`. The same
list is shown to the user under **Settings → Supported URL schemes** (with
tap-to-copy templates).

Links with any of these schemes open from Safari, Mail, Telegram, QR codes
and any other iOS/macOS source that can hand a URL to the system.

Handler: `RootTabView.handleDeepLink(_:)`. Parser: `DeepLinkParser`.

> All examples below use `sharx://`, but each of them works identically
> with `happ://` and `incy://` — the parser iterates over
> `supportedSchemes` and resolves the host/path regardless of the prefix.

---

## Supported links

| Link | Description |
| --- | --- |
| `sharx://add?url=…&name=…` | Open the «Add subscription» form with the URL (and optional name) prefilled. |
| `sharx://routing/add/<base64>` | Show a confirmation sheet for a routing profile and persist it in the App Group. |

Anything else is silently ignored (legacy hosts `sxcrypt`, `crypt`,
`crypt2`, `crypt3`, `crypt4` and the `encrypted=1` query parameter
included — see [«Deprecated»](#deprecated) below).

---

## Add a subscription

### Format

```
sharx://add?url=<subscription_URL>&name=<name>
```

| Parameter | Required | Description |
| --- | --- | --- |
| `url` | yes | Subscription source URL. Must parse as a valid `URL`. Remember to percent-encode the value — raw `:/?&#` in the URL would break the deep-link itself. |
| `name` | no | Pre-fills the subscription name in the add form. Percent-encoding is supported (`%20` for a space, etc.). |

### Behaviour

1. `DeepLinkParser.parseAddSubscription` reads query items case-insensitively
   (`URL`, `Url`, `url` all work).
2. A modal **«Add subscription»** sheet (`AddSubscriptionForm`) appears with
   the URL and name prefilled.
3. The user can tweak the name/URL and hit «Add». From there it goes through
   the regular subscription pipeline (see [subscription-http.md](subscription-http.md)).

### Examples

Minimal — URL only:

```
sharx://add?url=https%3A%2F%2Fexample.com%2Fsub%2Fabc
```

With a name:

```
sharx://add?url=https%3A%2F%2Fexample.com%2Fsub%2Fabc&name=Work%20VPN
```

Non-ASCII name (UTF-8 + percent-encoding):

```
sharx://add?url=https%3A%2F%2Fexample.com%2Fsub%2Fabc&name=%D0%A0%D0%B0%D0%B1%D0%BE%D1%87%D0%B8%D0%B9
```

---

## Import a routing profile

### Format

```
sharx://routing/add/<payload>
```

`payload` is Base64 (including URL-safe `-` / `_`) of a JSON `RoutingProfile`
object (schema: [routing-profile-schema.md](routing-profile-schema.md)).
Decoding is handled by `RoutingAnnounceDecoder`.

### Limits

| Check | Limit | Error key |
| --- | --- | --- |
| Valid Base64 | — | `routing.error.base64` |
| Valid JSON | — | `routing.error.json` |
| Decoded payload size | 512 KiB | `routing.error.large` |

### Behaviour

1. `DeepLinkParser.parseRoutingAddPayload` slices off everything after
   `routing/add/` and passes the `payload` to the decoder.
2. On a successful decode the app shows a confirmation sheet
   (`RoutingImportConfirmView`).
3. On confirm, the profile is saved via `RoutingProfileStore.upsert` in the
   App Group (`group.com.sharxapps.connect`). From there it becomes visible
   to the PacketTunnel extension.
4. Importing a profile with the same `id` again **overwrites** the previous
   one — this is on purpose so that a single link can be reused for
   updates.

### Example

```
sharx://routing/add/eyJpZCI6InJvdXRpbmctMDEiLCJuYW1lIjoiQmFzZSIsInJ1bGVzIjpbXX0=
```

(Base64 decodes to `{"id":"routing-01","name":"Base","rules":[]}`.)

---

## Where links come from

The same `handleDeepLink(_:)` is invoked from three entry points:

| Source | Mechanism | Notes |
| --- | --- | --- |
| System `onOpenURL` | `WindowGroup { … }.onOpenURL` in `RootTabView` | Delivered by iOS/macOS when a third-party app opens our URL. |
| QR scanner | `QRCodeScannerView` → `NotificationCenter.post(.sharxInternalDeepLinkOpen)` | The user scans a QR code inside the app. |
| Clipboard / other internal | `NotificationCenter.post(.sharxInternalDeepLinkOpen)` | Any internal code path that got hold of a `URL` can route it through the common handler. |

This internal notification bridge exists because `onOpenURL` is not fired
when the URL came from anywhere other than the system deep-link pipeline
(QR scanner being the obvious example).

---

## What deep-links currently **don't** do

The app does **not** support:

- VPN control through links (`connect` / `disconnect` / `toggle` / `status`).
  Use the Control Center toggle (`VPNControlWidget` + `ToggleVPNIntent`) or
  the button in the app itself.
- Adding a server directly via a protocol link (`vless://`, `vmess://`,
  `trojan://`, `ss://`, `hysteria2://`, `socks://`, `wireguard://`). Servers
  come in through a subscription URL (`sharx://add?url=…`).
- Auto-updating routing profiles (`autorouting/…`, `onadd/…`). Imports are
  one-shot: the `sourceURL` is not stored and the app never re-fetches the
  profile on its own.

Please open an issue if any of these are important for your setup.

---

## Deprecated

Legacy support for «encrypted» links has been removed starting with 1.1:

| Before | Status |
| --- | --- |
| `sharx://sxcrypt/<base64>` | Removed. Subscription bodies are always fetched in plaintext over HTTPS. |
| `sharx://crypt/…`, `crypt2/…`, `crypt3/…`, `crypt4/…` | Removed. |
| `sharx://add?url=…&encrypted=1` | The `encrypted` query parameter is ignored. |

See also: [subscription-http.md](subscription-http.md),
[architecture.md](architecture.md).

---

[Версия на русском](../../ru/dev-docs/deep-links.md)
