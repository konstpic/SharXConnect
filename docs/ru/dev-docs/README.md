# Документация для разработчиков и панелей

Индекс разделов в духе [Happ dev-docs](https://www.happ.su/main/dev-docs). Разделы вроде **Android TV API** здесь не применимы — это клиент под Apple Network Extension.

## Интеграция

- [Диплинки `sharx://`](deep-links.md) — добавление подписки, импорт маршрутизации.
- [HTTP-запрос подписки](subscription-http.md) — `User-Agent`, заголовки устройства, ответ панели.
- [Тело подписки и вложенный routing](subscription-body-and-routing.md) — форматы списка узлов, извлечение профиля маршрутизации из JSON.
- [Схема `RoutingProfile`](routing-profile-schema.md) — поля JSON для панелей и диплинков.
- [Протоколы туннеля](protocols-and-vless-params.md) — какие outbound’ы строит клиент (VLESS, VMess, Trojan, Shadowsocks, Hysteria2, JSON passthrough).

## Код приложения

- [Архитектура репозитория](architecture.md) — таргеты, App Group, LibXray, поток данных.
- [Сборка под iPhone, iPad и Mac](apple-platforms.md) — Mac Catalyst, пересборка LibXray, entitlements.
- [VPN-тумблер в Пункте управления](control-center-widget.md) — `ControlWidget`, `AppIntent`, entitlements в widget target'е.

## Пользовательская документация

- [Руководство пользователя](../user-guide/README.md)

## English

- [Developer docs (EN)](../../en/dev-docs/README.md)
