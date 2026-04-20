# Тело подписки, директивы и вложенный routing

## Парсинг списка узлов

`SubscriptionParser.parse` принимает **plaintext** после HTTP. Приложение ожидает тело подписки в открытом виде (TLS защищает канал); отдельного слоя шифрования ответа у клиента больше нет.

Поддерживается:

1. **Строки со share-ссылками** — по одной на строку; распознаются префиксы `vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://` / `hysteria2://`. Имя узла — фрагмент после `#` (URL-decoded).
2. **Base64** — если весь текст похож на Base64, он декодируется; затем снова пробуются JSON и построчный разбор.
3. **JSON** — если корень или элементы массива — конфиги sing-box/xray с `outbounds`, выбирается основной proxy-outbound (`tag: proxy` или первый из поддерживаемых протоколов). Поле протокола может называться **`protocol`** (Xray) или **`type`** (sing-box). Объект приводится к форме Xray для LibXray (sing-box Trojan с полями `server` / `transport` конвертируется; готовый xray-outbound передаётся как есть). Если вместо outbounds только строки со ссылками — они собираются листьями JSON и снова разбираются как share-ссылки.
4. **Свободный текст** — если построчно узлов нет, из текста **regex-ом** вытягиваются подстроки `vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://`, `hysteria2://` (без дубликатов по полной строке).

Ошибки:

- `emptyPayload` — пусто после trim.
- `noRecognizedLinks` — нет ни одной из поддерживаемых ссылок.
- `receivedMarkupInsteadOfSubscription` — ответ начинается как HTML (`<!DOCTYPE`, `<html` …). Клиент ожидает сырой текст подписки, не веб-страницу.

**Важно:** для перечисленных протоколов туннель строится, если соответствующий outbound поддерживается текущим Xray в LibXray — см. [protocols-and-vless-params.md](protocols-and-vless-params.md).

---

## Директивы подписки

Клиент читает один и тот же набор `key: value`-пар двумя путями:

1. Как **HTTP-заголовки ответа** на запрос подписки (имена регистронезависимы).
2. Как `#key: value` / `#key value` **в начале тела** подписки — *до* первой share-ссылки / base64-блока. Сканируется только leading-блок: после первой не-`#` строки разбор директив останавливается.

Оба способа равноправны, но **HTTP-заголовок побеждает** body-директиву при совпадении ключа (`SubscriptionRefreshService.refresh` делает `merged = body.merging(headers) { $1 }`). Это потому, что на заголовок труднее повлиять через CDN-кэш / шаблоны на панели — он чётче отражает состояние сервера.

Реестр поддерживаемых ключей живёт в `SubscriptionBodyDirectives.knownKeys` (lowercase):

| Ключ | Тип значения | Что делает | Куда попадает |
|------|--------------|------------|---------------|
| `profile-title` | `string` или `base64:<utf8>` | Переопределяет имя подписки в UI (карточка, экран настроек). Если пусто/не прислано — используется локальное имя, введённое пользователем. | `SubscriptionEntity.remoteDisplayName` |
| `subscription-userinfo` | сырая Happ-строка (`upload=…; download=…; total=…; expire=…`) | Сохраняется как есть для отображения трафика и срока. Парсится на стороне UI. | `SubscriptionEntity.subscriptionUserInfoRaw` |
| `profile-update-interval` | целое число **часов** | Рекомендация панели по частоте автообновления. Итоговый интервал = `max(userInterval, panelHours × 3600)` — сервер может только **увеличить** частоту, но не уменьшить пользовательский выбор ниже 5 минут. | `SubscriptionEntity.panelProfileUpdateIntervalHours` |
| `support-url` | URL | Включает в карточке кнопку «Поддержка» (Telegram/web/mailto…). Применяются обычные правила sanitize: схема должна быть не пустой. | `SubscriptionEntity.supportURLString` |
| `profile-web-page-url` | URL | Кнопка «Сайт» в карточке — на страницу панели/кабинета пользователя. | `SubscriptionEntity.webPageURLString` |
| `announce` | `string` или `base64:<utf8>` | Короткое объявление панели, отображается в карточке. Текст обрезается до 200 символов. | `SubscriptionEntity.announceText` |
| `routing-enable` | bool (Happ semantics) | Панель может **выключить** app-side routing для подписки (`false` / `0` / `no` / `off` / любой не-true token). Если `true` — routing включён. Если ключ не пришёл — значение `nil` (приложение использует свой глобальный флаг). | `SubscriptionEntity.panelRoutingEnabled` + `RoutingProfileStore.setRoutingEnabled` |
| `hide-source-url` | bool (Happ semantics) | `true` → на экране «Настройки подписки» **не показывать** секцию с URL источника. Пользователь не увидит и не скопирует URL. Удалить подписку целиком всё ещё можно. Если ключ не пришёл — значение сохраняется прежним (не сбрасывается на refresh). | `SubscriptionEntity.hideSourceURL` |

### Парсинг значений

- **Bool (`routing-enable`, `hide-source-url`)** — `SubscriptionBodyDirectives.parseBool`. `true` / `1` / `yes` / `on` (case-insensitive, с trim) → `true`. Любое другое **не-пустое** значение → `false`. Пустое/отсутствует → `nil` (не трогать состояние).
- **`base64:<...>` prefix** (`profile-title`, `announce`) — `SubscriptionBodyDirectives.decodeMaybeBase64`. Снимает префикс, декодирует UTF-8; при ошибке возвращает `nil` (значение игнорируется). Префикс регистронезависим, допускается любой whitespace после двоеточия.
- **Интервал** (`profile-update-interval`) — `SubscriptionFetcher.parseProfileUpdateIntervalHours`: строго `Int > 0`, иначе `nil`.

### Пример body с leading-директивами

```text
#profile-title: base64:0JzQvtGPINC/0L7QtNC/0LjRgdC60LA=
#subscription-userinfo: upload=123; download=456; total=10737418240; expire=1735689600
#profile-update-interval: 12
#support-url: https://t.me/my_support_bot
#profile-web-page-url: https://panel.example.com/cabinet
#announce: base64:0J3QsCDQvdC10LTQtdC70Y8g0YLQtdGF0YDQsNCx0L7RgtGL
#routing-enable: true
#hide-source-url: true
vless://uuid@example.com:443?security=reality&type=tcp#de-node
vless://uuid@example.com:443?security=reality&type=tcp#nl-node
```

### Пример эквивалентного HTTP-ответа

```http
HTTP/1.1 200 OK
Content-Type: text/plain; charset=utf-8
profile-title: base64:0JzQvtGPINC/0L7QtNC/0LjRgdC60LA=
subscription-userinfo: upload=123; download=456; total=10737418240; expire=1735689600
profile-update-interval: 12
support-url: https://t.me/my_support_bot
profile-web-page-url: https://panel.example.com/cabinet
announce: base64:0J3QsCDQvdC10LTQtdC70Y8g0YLQtdGF0YDQsNCx0L7RgtGL
routing-enable: true
hide-source-url: true

vless://uuid@example.com:443?security=reality&type=tcp#de-node
vless://uuid@example.com:443?security=reality&type=tcp#nl-node
```

### Совместимость с Happ / Incy

Набор имён, разделители (`key: value` или `key value` с одним пробелом) и семантика bool — совместимы с панелями, ориентированными на клиенты Happ / Incy. Ключ `hide-source-url` — специфичен для SharX Connect, но имя подобрано в том же стиле, и панель может отдавать его всем клиентам безопасно: клиенты, которые ключ не знают, просто его проигнорируют.

---

## Вложенный профиль маршрутизации в JSON

`SubscriptionRoutingExtractor.extract` ищет профиль маршрутизации **внутри JSON** тела подписки, не заменяя парсер узлов.

Кандидаты ключей верхнего уровня (регистр имени не важен):

- `routing`, `routingProfile`, `Routing`, `routing_profile`
- `announce`, `routing_announce`, `routingAnnounce`

Значение может быть:

- **Строка Base64** — декодируется через `RoutingAnnounceDecoder` (тот же формат, что payload в `sharx://routing/add/…`).
- **Вложенный JSON-объект** — декодируется как `RoutingProfile`.

Если в корне JSON есть поле `GlobalProxy` / `globalProxy`, весь объект трактуется как `RoutingProfile`.

После успешного извлечения профиль передаётся в `RoutingProfileStore.upsert` (имя пустое подставляется из отображаемого имени подписки при необходимости).

---

## См. также

- [HTTP-запрос](subscription-http.md)
- [Схема RoutingProfile](routing-profile-schema.md)
- [Протоколы туннеля](protocols-and-vless-params.md)

[English version](../../en/dev-docs/subscription-body-and-routing.md)
