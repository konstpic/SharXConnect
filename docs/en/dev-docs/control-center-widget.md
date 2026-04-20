# VPN toggle in Control Center (Control Center Widget)

iOS 18+ allows third-party apps to expose custom *Controls* in Control Center. `SharX Connect` ships a `SharX VPN` toggle that starts/stops the tunnel straight from Control Center — **without opening the app**.

## Architecture

Everything lives in the `SharXConnectWidgets` target:

| File | Role |
|------|------|
| `SharXConnectWidgets/VPNControlWidget.swift` | `ControlWidget` with `ControlWidgetToggle`. Current state is supplied by `VPNControlValueProvider`. |
| `SharXConnectWidgets/ToggleVPNIntent.swift` | `AppIntent` (`SetValueIntent`) — runs inside the extension and drives `NETunnelProviderManager` directly. |
| `SharXConnectWidgets/SharXConnectWidgetBundle.swift` | Adds `VPNControlWidget()` to the `WidgetBundle` (guarded by `@available(iOS 18.0, *)`). |
| `SharXConnectWidgets/SharXConnectWidgets.entitlements` | Extension entitlements: Network Extension + VPN API + App Group. |

The intent **does not open the app** (`openAppWhenRun = false`), so toggling happens entirely inside the widgets process. For that to work the extension needs the **same capabilities as the main app**:

```xml
<key>com.apple.developer.networking.networkextension</key>
<array><string>packet-tunnel-provider</string></array>
<key>com.apple.developer.networking.vpn.api</key>
<array><string>allow-vpn</string></array>
<key>com.apple.security.application-groups</key>
<array><string>group.com.sharxapps.connect</string></array>
```

`VPNControlProvider` looks for a manager whose `providerBundleIdentifier` equals `com.sharxapps.connect.SharXPacketTunnel` (matching `VPNManager.extensionBundleID` in the main app). If the profile doesn't exist yet (fresh install, no subscription picked), the intent throws `VPNControlError.profileNotConfigured` and Control Center surfaces the error to the user, who then opens the app to configure.

## What to set up in Apple Developer Portal

The widget extension bundle ID `com.sharxapps.connect.SharXConnectWidgets` must carry the same capabilities as the main app. Automatic signing with team `Q3M9UTRJTA` handles most of this, but **Network Extensions is not enabled on widget extension bundle IDs by default**.

Steps in [Apple Developer Portal](https://developer.apple.com/account/resources/identifiers/list):

1. **Identifiers → `com.sharxapps.connect.SharXConnectWidgets`**.
2. Enable the **Network Extensions** capability and tick `Packet Tunnel`.
3. Enable **App Groups**, bind to `group.com.sharxapps.connect`.
4. *(optional, for accuracy)* enable **Personal VPN** → `allow-vpn`. Not strictly required for Control Widgets, but aligns with the `NEVPNManager`/`NETunnelProviderManager` API usage.
5. Save. With automatic signing, Xcode will pick up the refreshed profile at the next build.

For **manual signing** (e.g. TestFlight archive preparation):

1. In the same Developer Portal, go to **Profiles → Distribution** and regenerate the provisioning profile for `com.sharxapps.connect.SharXConnectWidgets` with the updated App ID.
2. Download the `.mobileprovision`, double-click to install it into `~/Library/MobileDevice/Provisioning Profiles/`.
3. In Xcode → `SharXConnectWidgets` target → **Signing & Capabilities**, point to the new profile.

## How users add the toggle

1. Open Control Center (swipe down from the top-right corner).
2. Long-press on an empty area → `+` top-left.
3. **Add a Control** → find `SharX VPN`.
4. Place it anywhere in the layout.

After that, a single tap in Control Center toggles VPN. The tumbler icon is green while the tunnel is `connected / connecting / reasserting`, and grey while `disconnected / invalid`. The value is refreshed through `VPNControlValueProvider.currentValue()` whenever the system asks (Control Center re-queries on open).

## Cross-platform note

All three supported Apple platforms compile the same `ControlWidget`. On Mac Catalyst, Control Widgets are not surfaced in macOS Control Center (iOS-only feature), but the code is `@available(iOS 18.0, *)`-gated and doesn't break the build.

## Not yet implemented

- **Picking subscription/server directly from Control Center** — would require `AppShortcut` + `AppEntity` for subscriptions, plus a persistence layer reachable from the extension. The widget currently only toggles the already-selected profile.
- **Localization** — the `control.vpn.*` strings live in `SharX Connect/Localizable.xcstrings` (main app bundle), but the extension sees its own `Bundle.main`. SwiftUI's `LocalizedStringResource` falls back to the widget bundle through `SWIFT_EMIT_LOC_STRINGS = YES`; on the first build Xcode creates a per-widget `Localizable.xcstrings` with `control.vpn.*` keys — the translations there have to be mirrored (or factored into SharXCore similar to `SharXVPNActivityLocalization`).
