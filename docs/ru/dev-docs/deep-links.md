# Deep-Links

Приложение регистрирует несколько URL-схем (см. `CFBundleURLTypes` в
`AppInfo.plist`):

| Схема | Роль |
| --- | --- |
| `sharx://` | Основная схема SharX Connect. Используется во внутренних QR-кодах и в документации. |
| `happ://` | Совместимый alias — принимает те же форматы deep-link'ов. Пригодится при миграции пользователя с Happ. |
| `incy://` | Совместимый alias — принимает те же форматы deep-link'ов. Пригодится при миграции пользователя с Incy. |

Список схем поддерживается в одном месте — `DeepLinkParser.supportedSchemes`.
На экране **Настройки → Поддерживаемые URL-схемы** этот же список отображается
пользователю (с возможностью скопировать шаблоны).

Ссылки любой из этих схем открываются из Safari, Mail, Telegram, QR-кодов
и любого источника, который умеет передавать URL в iOS/macOS.

Обработчик: `RootTabView.handleDeepLink(_:)`, парсер: `DeepLinkParser`.

> Все примеры ниже используют `sharx://`, но каждый из них работает
> идентично с `happ://` и `incy://` — парсер идёт по `supportedSchemes`
> и выбирает host/path независимо от префикса.

---

## Поддерживаемые ссылки

| Ссылка | Описание |
| --- | --- |
| `sharx://add?url=…&name=…` | Открыть форму добавления подписки с предзаполненным URL (и опционально именем). |
| `sharx://routing/add/<base64>` | Показать подтверждение импорта профиля маршрутизации и сохранить его в App Group. |

Всё остальное приложение молча игнорирует (устаревшие хосты `sxcrypt`,
`crypt`, `crypt2`, `crypt3`, `crypt4` и параметр `encrypted=1` в том числе — см.
раздел [«Устаревшее»](#устаревшее) ниже).

---

## Добавление подписки

### Формат

```
sharx://add?url=<URL_подписки>&name=<имя>
```

| Параметр | Обязательный | Описание |
| --- | --- | --- |
| `url` | да | URL источника подписки. Должен парситься как `URL`. Значение нужно percent-encode'ить, иначе символы `:/?&#` сломают сам deep-link. |
| `name` | нет | Предзаполнение имени подписки в форме добавления. Поддерживается percent-encoding (`%20` для пробела и т.д.). |

### Поведение

1. Парсер (`DeepLinkParser.parseAddSubscription`) читает query-параметры
   регистронезависимо (`URL`, `Url`, `url` — всё работает).
2. Открывается модальная форма **«Добавить подписку»** (`AddSubscriptionForm`) с
   предзаполненными URL и именем.
3. Пользователь может поправить имя/URL и нажать «Добавить» — дальше работает
   обычный пайплайн подписки (см. [subscription-http.md](subscription-http.md)).

### Примеры

Минимальный — только URL:

```
sharx://add?url=https%3A%2F%2Fexample.com%2Fsub%2Fabc
```

С именем:

```
sharx://add?url=https%3A%2F%2Fexample.com%2Fsub%2Fabc&name=Work%20VPN
```

С русским именем (UTF-8 + percent-encoding):

```
sharx://add?url=https%3A%2F%2Fexample.com%2Fsub%2Fabc&name=%D0%A0%D0%B0%D0%B1%D0%BE%D1%87%D0%B8%D0%B9
```

---

## Импорт профиля маршрутизации

### Формат

```
sharx://routing/add/<payload>
```

`payload` — Base64 (в том числе URL-safe: символы `-` и `_`) JSON объекта
`RoutingProfile` (схема: [routing-profile-schema.md](routing-profile-schema.md)).
Декодирование выполняет `RoutingAnnounceDecoder`.

### Ограничения

| Проверка | Лимит | Ошибка |
| --- | --- | --- |
| Валидный Base64 | — | `routing.error.base64` |
| Валидный JSON | — | `routing.error.json` |
| Размер после декодирования | 512 KiB | `routing.error.large` |

### Поведение

1. `DeepLinkParser.parseRoutingAddPayload` вырезает всё после `routing/add/` и
   отдаёт `payload` декодеру.
2. Если декодирование успешно — показывается подтверждение импорта
   (`RoutingImportConfirmView`).
3. По подтверждению профиль сохраняется через `RoutingProfileStore.upsert`
   в App Group (`group.com.sharxapps.connect`), и после этого он доступен
   PacketTunnel-расширению.
4. Повторный импорт профиля с тем же `id` **перезаписывает** существующий —
   это специально, чтобы удобно было раздавать обновления одной и той же
   ссылкой.

### Пример

```
sharx://routing/add/eyJpZCI6InJvdXRpbmctMDEiLCJuYW1lIjoi0JHQsNC30LAiLCJydWxlcyI6W119
```

(Base64 декодируется в
`{"id":"routing-01","name":"База","rules":[]}`.)

---

## Откуда приходят ссылки

Один и тот же `handleDeepLink(_:)` вызывается из трёх мест:

| Источник | Механизм | Комментарий |
| --- | --- | --- |
| Системный `onOpenURL` | `WindowGroup { … }.onOpenURL` в `RootTabView` | Ссылка приходит от iOS/macOS при открытии из стороннего приложения. |
| QR-сканер | `QRCodeScannerView` → `NotificationCenter.post(.sharxInternalDeepLinkOpen)` | Сканирование QR-кода внутри приложения. |
| Буфер обмена / другие внутренние источники | `NotificationCenter.post(.sharxInternalDeepLinkOpen)` | Любой внутренний код, который получил `URL`, может перенаправить его на общий обработчик. |

Такой внутренний мост нужен, потому что `onOpenURL` не вызывается, если URL
пришёл не от системного deep-link пайплайна (например, пользователь отсканировал
QR внутри приложения).

---

## Что deep-link'и сейчас **не** делают

На текущей версии приложение не поддерживает:

- Управление VPN по ссылке (`connect` / `disconnect` / `toggle` / `status`).
  Используйте тумблер Пункта управления (`VPNControlWidget` +
  `ToggleVPNIntent`) или кнопку в приложении.
- Добавление конфигурации напрямую по протокольной ссылке (`vless://`,
  `vmess://`, `trojan://`, `ss://`, `hysteria2://`, `socks://`,
  `wireguard://`). Добавляйте сервер через URL подписки
  (`sharx://add?url=…`).
- Автообновляемые профили маршрутизации (`autorouting/…`, `onadd/…`) —
  сейчас импорт одноразовый, `sourceURL` не сохраняется, приложение само
  профиль не обновляет.

Если какая-то из этих возможностей критична — заведите issue.

---

## Устаревшее

Историческая поддержка «зашифрованных» ссылок удалена начиная с версии 1.1:

| Было | Статус |
| --- | --- |
| `sharx://sxcrypt/<base64>` | Удалено. Тело подписки всегда загружается по HTTPS в открытом виде. |
| `sharx://crypt/…`, `crypt2/…`, `crypt3/…`, `crypt4/…` | Удалено. |
| `sharx://add?url=…&encrypted=1` | Параметр `encrypted` игнорируется. |

См. также: [subscription-http.md](subscription-http.md),
[architecture.md](architecture.md).

---

[English version](../../en/dev-docs/deep-links.md)
