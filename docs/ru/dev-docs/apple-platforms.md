# Сборка под iPhone, iPad и Mac

Одно приложение поддерживает три платформы Apple:

| Платформа | Механизм |
|-----------|----------|
| **iPhone / iPadOS** | Нативный iOS-таргет (`SDKROOT = iphoneos`, `TARGETED_DEVICE_FAMILY = "1,2"`). |
| **macOS (Apple Silicon)** | [Mac Catalyst](https://developer.apple.com/mac-catalyst/) — тот же код и UI, упакованный как macOS-приложение. |

Нативного AppKit-таргета нет, и отдельной сборки под Intel Mac тоже. Если понадобится — см. раздел «Что дальше» внизу.

## Включение Mac в Xcode

Поддержка Mac Catalyst включена в `project.pbxproj` для двух таргетов:

- `SharX Connect` (приложение) — `SUPPORTS_MACCATALYST = YES`
- `SharXPacketTunnel` (расширение Packet Tunnel) — `SUPPORTS_MACCATALYST = YES`
- `SharXConnectWidgets` (виджеты) — `SUPPORTS_MACCATALYST = NO`, встраивается только в iOS-сборку

Виджеты Catalyst не поддерживают: `ActivityKit.ActivityAttributes` на Mac Catalyst помечен
`@available(macCatalyst, unavailable)`, поэтому Live Activity/Dynamic Island работают только
на iPhone/iPad. Чтобы главный таргет не пытался вложить iOS-only `.appex` в Catalyst-бандл,
widget-embed и target-dependency проброшены с `platformFilter = ios`.

Ключевые build-настройки:

```
SUPPORTS_MACCATALYST = YES / NO                    // см. таблицу выше
SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO         // исключаем native macOS destination
DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER = NO  // оставляем тот же bundle id
MACOSX_DEPLOYMENT_TARGET = 26.0                    // минимальный macOS, покрывает 26.2+
IPHONEOS_DEPLOYMENT_TARGET = 26.3                  // для Mac Catalyst мапится в macOS 26
```

Увеличить охват macOS (вплоть до 15.x) можно, снизив `MACOSX_DEPLOYMENT_TARGET` и
синхронно опустив `IPHONEOS_DEPLOYMENT_TARGET` до соответствующей iOS-версии из
[Mac Catalyst version compatibility](https://developer.apple.com/documentation/uikit/creating_a_mac_version_of_your_ipad_app).

`SUPPORTED_PLATFORMS` и `SDKROOT` не переопределяем — Xcode при `SUPPORTS_MACCATALYST = YES`
сам добавляет `macosx` в список платформ только для Catalyst-варианта.

В Xcode схема сборки (`SharX Connect.xcscheme`) хранится в `xcuserdata/` и не в git.
Чтобы увидеть **My Mac (Mac Catalyst)** в списке destination:

1. Открыть проект в Xcode 26+.
2. Выбрать таргет `SharX Connect` → вкладка **General** → раздел **Supported Destinations**.
3. Убедиться, что в списке есть `iPhone`, `iPad`, `Mac (Mac Catalyst)`. При необходимости нажать **+** и добавить Mac Catalyst.
4. В верхней панели Xcode в селекторе destination выбрать **My Mac (Mac Catalyst)**.

## Пересборка LibXray под Mac Catalyst

Бинарная библиотека [XTLS/libXray](https://github.com/XTLS/libXray) (Go) поставляется как
`Vendor/LibXrayLocal/LibXray.xcframework`. По умолчанию xcframework содержит срезы:

- `ios-arm64` — iPhone/iPad
- `ios-arm64_x86_64-simulator` — iOS Simulator
- `ios-arm64_x86_64-maccatalyst` — Mac Catalyst

Если в репозитории лежит xcframework без Catalyst-среза — Xcode даст ошибку линковки в духе
«while building for Mac Catalyst, no library for this architecture». Пересобрать можно так:

```bash
# обычный дефолт (ios + iossimulator + maccatalyst)
./Scripts/build-libxray-ios.sh

# кастомный набор целей (см. upstream apple_gomobile.py)
LIBXRAY_TARGETS="ios,iossimulator,maccatalyst" ./Scripts/build-libxray-ios.sh
```

Скрипт патчит upstream-файл `build/app/apple_gomobile.py` и прогоняет
`python3 build/main.py apple gomobile`. Требуется `go`, `python3`, Xcode с
iOS Simulator runtime (`brew install go python3`).

Манифест `Vendor/LibXrayLocal/Package.swift` указывает платформы `.iOS(.v18)` и `.macCatalyst(.v18)`.

## Entitlements и provisioning

Для iOS и Mac Catalyst используются **разные** entitlements-файлы — Mac App Store
требует App Sandbox, а sandbox-контейнер на macOS обязывает префиксовать App Group
Id значением Team Id. Xcode подцепляет нужный файл через variant-настройку
`CODE_SIGN_ENTITLEMENTS[sdk=macosx*]`:

| Таргет | iOS (iphoneos) | Mac Catalyst (macosx) |
|--------|----------------|------------------------|
| `SharX Connect` | `SharX Connect/SharX Connect.entitlements` | `SharX Connect/SharX Connect.Catalyst.entitlements` |
| `SharXPacketTunnel` | `SharXPacketTunnel/SharXPacketTunnel.entitlements` | `SharXPacketTunnel/SharXPacketTunnel.Catalyst.entitlements` |
| `SharXConnectWidgets` | `SharXConnectWidgets/SharXConnectWidgets.entitlements` | не собирается под Catalyst |

Отличия Catalyst-файлов:

- `com.apple.security.app-sandbox = true` (обязателен для Mac App Store).
- `com.apple.security.network.client/server = true` (иначе sandbox рубит VPN-сокеты).
- `com.apple.security.application-groups` → `$(TeamIdentifierPrefix)group.com.sharxapps.connect`
  (на sandboxed macOS короткое имя без префикса не работает; на iOS, наоборот,
  каноничное имя — без префикса, поэтому iOS-entitlements оставлены как есть).
- `com.apple.security.files.user-selected.read-only = true` (используется при
  импорте файлов через системный picker).

Ключ App Group в коде тоже условный: `AppGroupPaths.suiteName` под
`#if targetEnvironment(macCatalyst)` возвращает `Q3M9UTRJTA.group.com.sharxapps.connect`,
под iOS — `group.com.sharxapps.connect`. Литералы должны совпадать с тем, что
написано в entitlements конкретного slice'а.

С чем нужно сверить учётку Apple Developer (team `Q3M9UTRJTA`):

- Capability **Network Extensions** → `packet-tunnel-provider` (на всех трёх Bundle Id).
- Capability **App Groups** → `group.com.sharxapps.connect` (короткое имя в портале;
  team prefix для Catalyst Xcode добавляет сам через `$(TeamIdentifierPrefix)`).
- Capability **Personal VPN** → `allow-vpn` (только у main-app).
- Для main-app на Catalyst в `AppInfo.plist` зафиксирован
  `LSApplicationCategoryType = public.app-category.utilities` — Mac App Store
  отказывает в upload'е без этого ключа (ошибка ITMS-90242).

## Типовые ошибки

### «While building for macOS, no library for this platform was found»

Значит Xcode выбрал **native macOS** destination (не Mac Catalyst) и пытается линковать
xcframework под платформой `macOS`, которой в LibXray нет. В текущем проекте native macOS
выключен (`SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO`), поэтому такая destination
не должна появляться. Если всё-таки появилась:

1. `Product → Clean Build Folder` (⇧⌘K).
2. В селекторе destination выбрать **Any Mac (Mac Catalyst)** или **My Mac (Mac Catalyst)** —
   а не просто «My Mac».
3. Проверить, что в build settings таргета не переопределены `SUPPORTED_PLATFORMS`
   и `SDKROOT`.

### «While building for Mac Catalyst, no library for this platform was found»

Xcframework собран без Catalyst-среза. Запустить `./Scripts/build-libxray-ios.sh`
и убедиться, что в `Vendor/LibXrayLocal/LibXray.xcframework/Info.plist` есть
`LibraryIdentifier` с суффиксом `maccatalyst`.

### «Xcode doesn't support My Mac's macOS X.Y»

Destination помечен как Ineligible — Xcode старее, чем SDK твоего macOS.
Лечится обновлением Xcode до версии, поддерживающей свежий macOS SDK,
либо откатом macOS. На сборку под `Any Mac (Mac Catalyst)` (archive/`.ipa`) это не влияет,
мешает только запуску на локальной машине.

## Что работает «из коробки»

- `NEPacketTunnelProvider` — работает в Mac Catalyst без изменений кода.
- `UIPasteboard`, `UIDevice`, `AVCaptureSession`, `WidgetKit` — работают в Catalyst.
- Сканер QR (`QRCodeScannerView`): `AVCaptureDevice.default(for: .video)` возвращает `nil`,
  если у Mac нет камеры — `guard else { return }` это покрывает.

## Что дальше (не реализовано)

- **Intel Mac**: сейчас MacOSX-таргет Catalyst собирается на arm64+x86_64, если gomobile
  собрал оба (LibXrayMacCatalyst). Практически не тестировалось.
- **Нативный macOS-таргет** (AppKit/SwiftUI без Catalyst): потребовал бы System Extension
  вместо app-extension для VPN, отдельную конфигурацию виджетов и UI-адаптацию. Не планируется.
