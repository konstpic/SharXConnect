# VPN-тумблер в Пункте управления (Control Center Widget)

Пункт управления iOS 18+ умеет размещать кастомные *Controls* от сторонних приложений. `SharX Connect` добавляет туда тумблер `SharX VPN`, который запускает/останавливает туннель прямо из Control Center, **не открывая приложение**.

## Архитектура

Всё живёт в target'е виджетов `SharXConnectWidgets`:

| Файл | Назначение |
|------|-----------|
| `SharXConnectWidgets/VPNControlWidget.swift` | `ControlWidget` с `ControlWidgetToggle`. Текущее состояние поставляет `VPNControlValueProvider`. |
| `SharXConnectWidgets/ToggleVPNIntent.swift` | `AppIntent` (`SetValueIntent`) — выполняется в extension'е, дергает `NETunnelProviderManager` напрямую. |
| `SharXConnectWidgets/SharXConnectWidgetBundle.swift` | Добавляет `VPNControlWidget()` в `WidgetBundle` (под `@available(iOS 18.0, *)`). |
| `SharXConnectWidgets/SharXConnectWidgets.entitlements` | Entitlements для расширения: Network Extension + VPN API + App Group. |

Intent **не открывает приложение** (`openAppWhenRun = false`), поэтому всё переключение происходит внутри процесса виджетов. Для этого extension'у нужен **тот же набор capability**, что и основному приложению:

```xml
<key>com.apple.developer.networking.networkextension</key>
<array><string>packet-tunnel-provider</string></array>
<key>com.apple.developer.networking.vpn.api</key>
<array><string>allow-vpn</string></array>
<key>com.apple.security.application-groups</key>
<array><string>group.com.sharxapps.connect</string></array>
```

`VPNControlProvider` ищет менеджер с `providerBundleIdentifier = com.sharxapps.connect.SharXPacketTunnel` (совпадает с `VPNManager.extensionBundleID` в главном приложении). Если такого профиля ещё нет (первый запуск без выбранной подписки) — intent возвращает ошибку `VPNControlError.profileNotConfigured`; пользователь увидит её в Control Center и откроет приложение, чтобы настроить подключение.

## Что нужно сделать в Apple Developer Portal

Bundle ID `com.sharxapps.connect.SharXConnectWidgets` — расширение виджетов — должен получить те же capability, что и основное приложение. По умолчанию при создании app-extension'а Xcode добавляет их автоматически (team `Q3M9UTRJTA`, automatic signing), но **Network Extension capability у виджет-расширений не ставится из коробки**.

Шаги в [Apple Developer Portal](https://developer.apple.com/account/resources/identifiers/list):

1. **Identifiers → `com.sharxapps.connect.SharXConnectWidgets`**
2. Включить capability **Network Extensions**, выбрать `Packet Tunnel`.
3. Включить capability **App Groups**, привязать к `group.com.sharxapps.connect`.
4. *(опционально, для точности)* включить **Personal VPN** → `allow-vpn`. Для Control Widget это не всегда обязательно, но отражает факт обращения к `NEVPNManager`/`NETunnelProviderManager` API.
5. Сохранить. Если signing automatic, Xcode подхватит обновлённый профиль при следующей сборке.

При **manual signing** (например, при подготовке архива под TestFlight):

1. Там же в Developer Portal перейти **Profiles → Distribution** и пересоздать provisioning-профиль для `com.sharxapps.connect.SharXConnectWidgets`, выбрав обновлённый App ID.
2. Скачать `.mobileprovision`, открыть двойным кликом — Xcode поставит его в `~/Library/MobileDevice/Provisioning Profiles/`.
3. В Xcode → таргет `SharXConnectWidgets` → **Signing & Capabilities** указать новый профиль.

## Как пользователь добавит тумблер

1. Open Control Center (свайп с правого верхнего угла).
2. Long-press по пустому месту → `+` в левом верхнем углу.
3. **Add a Control** → найти `SharX VPN` в списке.
4. Поместить в любое место раскладки.

После этого один тап в Control Center переключает VPN. Иконка тумблера зелёная, когда туннель `connected / connecting / reasserting`, и серая — когда `disconnected / invalid`. Значение обновляется через `currentValue()` у `VPNControlValueProvider` по запросу системы (Control Center перезапрашивает его при открытии).

## Что работает одинаково в iPhone, iPad и Mac Catalyst

Все три целевые платформы используют один и тот же `ControlWidget`. В Mac Catalyst Control Widget не показывается в Control Center macOS (это чисто iOS-фича), но и **ломать сборку не должен** — код защищён `@available(iOS 18.0, *)`.

## Что дальше (не реализовано)

- **Выбор подписки/сервера прямо из Control Center** — потребовал бы `AppShortcut` + `AppEntity` с подписками, плюс persistence слой, доступный из extension'а. Сейчас widget только включает/выключает уже выбранный профиль.
- **Локализация** — строки `control.vpn.*` лежат в `SharX Connect/Localizable.xcstrings` (основной app bundle), но extension видит свой `Bundle.main`. SwiftUI `LocalizedStringResource` подбирается из widget bundle через `SWIFT_EMIT_LOC_STRINGS = YES`; при первой сборке Xcode создаст в widget target'е собственный `Localizable.xcstrings` с ключами `control.vpn.*`, куда надо будет продублировать переводы (или вынести в SharXCore по образцу `SharXVPNActivityLocalization`).
