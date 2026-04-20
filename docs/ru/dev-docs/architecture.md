# Архитектура репозитория

## Модули и таргеты

| Компонент | Путь / bundle | Роль |
|-----------|----------------|------|
| **SharX Connect** | `SharX Connect/` | SwiftUI-приложение, SwiftData, диплинки, VPN UI. |
| **SharXPacketTunnel** | `SharXPacketTunnel/` | Расширение `NEPacketTunnelProvider`; LibXray, TUN. Bundle ID расширения в коде менеджера: `com.sharxapps.connect.SharXPacketTunnel`. |
| **SharXCore** | `SharXCore/Sources/SharXCore/` | Общая логика: парсинг подписки, crypto, профили маршрутизации, сборка JSON Xray, пути App Group, заголовки подписки. |

## App Group

Идентификатор: **`group.com.sharxapps.connect`** (`AppGroupPaths.suiteName`).

Файлы и каталоги:

| Путь (относительно контейнера) | Назначение |
|-------------------------------|------------|
| `xray.json` | Конфигурация Xray для туннеля |
| `geo/` | Каталог для `geoip.dat` / `geosite.dat` |
| `routing_profiles.json` | Документ с профилями маршрутизации |
| `tunnel_state.json` | Состояние/журнал туннеля (по коду runtime) |

Если контейнер недоступен, `AppGroupError.noContainer` содержит подсказку про настройку App Groups в Apple Developer и Xcode.

## Поток данных при подключении

1. Пользователь выбирает подписку и сервер в приложении.
2. `TunnelConfigWriter.writeXrayConfig` строит JSON через `XrayConfigBuilder` (узлы + опционально `RoutingProfileStore.load()`), пишет `xray.json` в App Group.
3. `VPNManager` запускает `NETunnelProviderSession` для расширения SharXPacketTunnel.
4. `PacketTunnelProvider` выставляет `NEDNSSettings`, поднимает TUN, передаёт fd в LibXray, вызывает `LibXrayTunnel.runFromAppGroup()`.

LibXray получает переменную окружения `xray.tun.fd` и JSON из App Group (`RunXrayFromJSON`).

## Данные подписок

Локальные сущности SwiftData (`SubscriptionEntity` и др.) живут в приложении; расширение читает уже готовый `xray.json`.

## Документация для интеграторов

- [README (оглавление)](README.md)
- [HTTP подписки](subscription-http.md) · [Диплинки](deep-links.md) · [Протоколы туннеля](protocols-and-vless-params.md)

[English version](../../en/dev-docs/architecture.md)
