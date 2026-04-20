# Repository architecture

## Targets and modules

| Component | Path / bundle | Role |
|-----------|---------------|------|
| **SharX Connect** | `SharX Connect/` | SwiftUI app, SwiftData, deep links, VPN UI. |
| **SharXPacketTunnel** | `SharXPacketTunnel/` | `NEPacketTunnelProvider` extension; LibXray, TUN. Extension bundle ID referenced in code: `com.sharxapps.connect.SharXPacketTunnel`. |
| **SharXCore** | `SharXCore/Sources/SharXCore/` | Shared logic: subscription parsing, crypto, routing profiles, Xray JSON builder, App Group paths, subscription HTTP headers. |

## App Group

Identifier: **`group.com.sharxapps.connect`** (`AppGroupPaths.suiteName`).

Files and directories:

| Relative path | Purpose |
|---------------|---------|
| `xray.json` | Xray JSON for the tunnel |
| `geo/` | Optional `geoip.dat` / `geosite.dat` |
| `routing_profiles.json` | Routing profiles document |
| `tunnel_state.json` | Tunnel runtime state (as used by the codebase) |

If the container URL is unavailable, `AppGroupError.noContainer` includes guidance for enabling App Groups in Apple Developer / Xcode.

## Connect flow

1. The user picks a subscription and server in the app.
2. `TunnelConfigWriter.writeXrayConfig` builds JSON via `XrayConfigBuilder` (nodes + optional `RoutingProfileStore.load()`), writes `xray.json` to the App Group.
3. `VPNManager` starts the `NETunnelProviderSession` for the SharXPacketTunnel extension.
4. `PacketTunnelProvider` applies `NEDNSSettings`, brings up TUN, passes the fd to LibXray, then calls `LibXrayTunnel.runFromAppGroup()`.

LibXray reads the `xray.tun.fd` environment variable and the JSON payload from the App Group (`RunXrayFromJSON`).

## Subscription data

SwiftData entities live in the app process; the extension consumes the generated `xray.json` only.

## Integration docs index

- [README (index)](README.md)
- [Subscription HTTP](subscription-http.md) · [Deep links](deep-links.md) · [Tunnel protocols](protocols-and-vless-params.md)

[Версия на русском](../../ru/dev-docs/architecture.md)
