# Документация для панелей и интеграции

Материалы для **авторов VPN-панелей и интеграторов**: как клиент запрашивает подписку, какие HTTP-заголовки и форматы тела ожидает, диплинки, JSON маршрутизации и поддерживаемые share-протоколы.

## Разделы

- [Диплинки `sharx://`](deep-links.md) — добавление подписки, импорт маршрутизации.
- [HTTP-запрос подписки](subscription-http.md) — `User-Agent`, заголовки устройства, ответ панели.
- [Тело подписки и вложенный routing](subscription-body-and-routing.md) — форматы списка узлов, извлечение профиля маршрутизации из JSON.
- [Схема `RoutingProfile`](routing-profile-schema.md) — поля JSON для панелей и диплинков.
- [Протоколы туннеля](protocols-and-vless-params.md) — какие outbound’ы строит клиент (VLESS, VMess, Trojan, Shadowsocks, Hysteria2, JSON passthrough).

## Пользовательская документация

- [Руководство пользователя](../user-guide/README.md)

## English

- [Developer docs (EN)](../../en/dev-docs/README.md)
