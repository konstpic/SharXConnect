# Developer documentation (panel integration)

These pages are for **VPN panel authors and integrators**: how the client fetches subscriptions, which HTTP headers and body formats are accepted, deep links, routing JSON, and supported share-link protocols.

## Topics

- [Deep links `sharx://`](deep-links.md) — add subscription, routing import.
- [Subscription HTTP request](subscription-http.md) — `User-Agent`, device headers, panel response.
- [Subscription body and embedded routing](subscription-body-and-routing.md) — node list formats, routing extraction from JSON.
- [`RoutingProfile` schema](routing-profile-schema.md) — JSON fields for panels and deep links.
- [Tunnel protocols](protocols-and-vless-params.md) — outbound types the client builds (VLESS, VMess, Trojan, Shadowsocks, Hysteria2, JSON passthrough).

## End-user docs

- [User guide](../user-guide/README.md)

## Russian

- [Документация для разработчиков (RU)](../../ru/dev-docs/README.md)
