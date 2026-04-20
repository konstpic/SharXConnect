# Developer documentation

Index similar to [Happ dev-docs](https://www.happ.su/main/dev-docs). Topics such as **Android TV API** are not applicable (Apple Network Extension client only).

## Integration

- [Deep links `sharx://`](deep-links.md) — add subscription, routing import.
- [Subscription HTTP request](subscription-http.md) — `User-Agent`, device headers, panel response.
- [Subscription body and embedded routing](subscription-body-and-routing.md) — node list formats, routing extraction from JSON.
- [`RoutingProfile` schema](routing-profile-schema.md) — JSON fields for panels and deep links.
- [Tunnel protocols](protocols-and-vless-params.md) — outbound types the client builds (VLESS, VMess, Trojan, Shadowsocks, Hysteria2, JSON passthrough).

## App codebase

- [Repository architecture](architecture.md) — targets, App Group, LibXray, data flow.
- [Control Center VPN toggle](control-center-widget.md) — `ControlWidget`, `AppIntent`, widget-target entitlements.

## End-user docs

- [User guide](../user-guide/README.md)

## Russian

- [Документация для разработчиков (RU)](../../ru/dev-docs/README.md)
