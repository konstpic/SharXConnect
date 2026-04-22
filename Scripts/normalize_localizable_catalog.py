#!/usr/bin/env python3
"""Keep semantic String Catalog keys, drop auto-indexed Cyrillic-literal keys, merge UI strings."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG_PATH = ROOT / "SharX Connect" / "Localizable.xcstrings"

# Keys we keep from the old catalog: ASCII semantic IDs (with dots).
KEEP_KEY = re.compile(r"^[a-zA-Z][a-zA-Z0-9_.-]*$")
HAS_CYRILLIC = re.compile(r"[\u0400-\u04FF]")


def unit(en: str, ru: str) -> dict:
    return {
        "localizations": {
            "en": {"stringUnit": {"state": "translated", "value": en}},
            "ru": {"stringUnit": {"state": "translated", "value": ru}},
        }
    }


# (key, en, ru) — full app surface + new namespaces.
PAIRS: list[tuple[str, str, str]] = [
    ("common.cancel", "Cancel", "Отмена"),
    ("common.create", "Create", "Создать"),
    ("common.delete", "Delete", "Удалить"),
    ("common.done", "Done", "Готово"),
    ("common.error", "Error", "Ошибка"),
    ("common.save", "Save", "Сохранить"),
    ("common.search", "Search", "Поиск"),
    ("common.yes", "Yes", "Да"),
    ("common.no", "No", "Нет"),
    ("common.em_dash", "—", "—"),
    ("subscription_detail.title", "Subscription", "Подписка"),
    ("subscription_detail.interval", "Interval", "Интервал"),
    ("subscription_detail.section_refresh", "Updates", "Обновление"),
    ("subscription_detail.url_section", "URL", "URL"),
    ("subscription_detail.field_name", "Name", "Название"),
    (
        "subscription_detail.panel_min_hours",
        "The panel requested at least %lld hours between refreshes (Profile-Update-Interval). The app will not refresh sooner.",
        "Панель указала минимум %lld ч между обновлениями (заголовок Profile-Update-Interval). Фактический интервал не будет короче.",
    ),
    (
        "subscription_detail.refresh_footer",
        "On subscription fetch the app sends the header X-SharX-Refresh-Planned-Seconds — the panel may use it in rules.",
        "При запросе подписки в HTTP уходит заголовок X-SharX-Refresh-Planned-Seconds — панель может учитывать его в правилах.",
    ),
    ("subscription_detail.interval.300", "5 min", "5 мин"),
    ("subscription_detail.interval.900", "15 min", "15 мин"),
    ("subscription_detail.interval.1800", "30 min", "30 мин"),
    ("subscription_detail.interval.3600", "1 h", "1 ч"),
    ("subscription_detail.interval.7200", "2 h", "2 ч"),
    ("subscription_detail.interval.14400", "4 h", "4 ч"),
    ("subscription_detail.interval.43200", "12 h", "12 ч"),
    ("subscription_detail.interval.86400", "24 h", "24 ч"),
    ("subscription_detail.interval.604800", "7 days", "7 дн"),
    ("subscription_detail.interval.custom_secs", "%lld s", "%lld с"),
    ("tls.enable", "Enable fragmentation", "Включить фрагментацию"),
    (
        "tls.intro",
        "Splits traffic at the Xray level (`freedom.fragment`). For TLS, TLS Hello mode is common; packet range splits TCP by packet indices.",
        "Делит трафик на уровне Xray (`freedom.fragment`). Для TLS чаще используют режим TLS Hello; диапазон пакетов — сегментация TCP по номерам пакетов.",
    ),
    ("tls.section_packets", "Packets", "Кол-во пакетов"),
    ("tls.mode.tlshello", "TLS Hello", "TLS Hello"),
    ("tls.mode.tcp_range", "TCP range", "Диапазон TCP"),
    ("tls.caption_tlshello", "Mode tlshello — split Client Hello.", "Режим: tlshello — фрагментация Client Hello."),
    ("tls.tcp_range_placeholder", "Range (e.g. 1–3)", "Диапазон (напр. 1–3)"),
    (
        "tls.packets_footer",
        "Happ often shows “tlshello / 1–3”: here you use pure TLS Hello or your own TCP range for Xray `packets`.",
        "В Happ часто показывают как «tlshello / 1–3»: здесь либо чистый TLS Hello, либо свой диапазон TCP для поля `packets` в Xray.",
    ),
    ("tls.section_fragment", "Fragment", "Фрагмент"),
    ("tls.field.length", "Fragment length, bytes (min–max)", "Длина фрагмента, байты (мин–макс)"),
    ("tls.field.interval", "Interval, ms (min–max)", "Интервал, мс (мин–макс)"),
    ("tls.field.max_split", "Max fragment count (min–max)", "Макс. кол-во фрагментов (мин–макс)"),
    ("tls.enable_noise", "Add noise", "Включить шумы"),
    ("tls.section_noise", "Noise", "Шумы"),
    (
        "tls.noise_footer",
        "Noise is added to `freedom.settings.noises` (type rand) as supported by Xray-core.",
        "Шумы добавляются в `freedom.settings.noises` (тип rand), как поддерживает ядро Xray.",
    ),
    ("tls.title", "TLS fragmentation", "Фрагментация TLS"),
    ("tls.a11y.random", "Random parameters", "Случайные параметры"),
    ("tls.a11y.happ_defaults", "Happ-like defaults", "Как в Happ по умолчанию"),
    ("tls.field.noise_packet", "Noise packet size, bytes (min–max)", "Размер шума rand, байты (мин–макс)"),
    ("tls.field.noise_delay", "Noise delay, ms (min–max)", "Задержка шума, мс (мин–макс)"),
    ("legal.nav.terms", "Terms & conditions", "Оферта и условия"),
    ("legal.nav.core", "Core & open source", "Ядро и открытый код"),
    ("legal.core.card_title", "Xray-core", "Xray-core"),
    ("legal.section.substance", "Summary", "Суть"),
    ("legal.section.responsibility", "Responsibility", "Ответственность"),
    ("legal.section.liability_cap", "Limitation of liability", "Ограничение ответственности"),
    (
        "legal.intro",
        "This text describes how you use SharX Connect. It is not legal advice. By installing and using the app you confirm you read these points.",
        "Настоящий текст — информация об использовании приложения SharX Connect. Он не заменяет индивидуальную юридическую консультацию. Устанавливая и используя приложение, вы подтверждаете, что ознакомились с этими положениями.",
    ),
    (
        "legal.essence",
        "SharX Connect is an app on your device to set up a secure connection using your subscriptions and servers. The app does not sell internet access or act as a telecom operator. You decide where traffic goes and which services you use.",
        "SharX Connect — приложение на вашем устройстве для настройки защищённого соединения по данным ваших подписок и серверов.\n\nПриложение не продаёт доступ в интернет и не является оператором связи. Куда уходит трафик и какие сервисы вы используете, определяете вы.",
    ),
    (
        "legal.responsibility",
        "You agree to follow the laws of your country and the countries where you use services. You alone assess whether tunneling and specific resources are lawful. Developers and rights holders do not control third-party subscriptions, servers, or links and are not responsible for users’ or third parties’ actions.",
        "Вы обязуетесь соблюдать законодательство страны вашего пребывания и страны использования сервисов. Вы самостоятельно оцениваете законность использования туннелирования и работы с конкретными ресурсами.\n\nРазработчики и правообладатели приложения не контролируют содержание сторонних подписок, серверов и ссылок и не несут ответственности за действия пользователей и третьих лиц.",
    ),
    (
        "legal.disclaimer",
        "The app is provided “as is” without warranties of uninterrupted operation, fitness for a particular purpose, or meeting expectations. Third-party names and logos belong to their owners.",
        "Приложение предоставляется «как есть», без каких-либо явных или подразумеваемых гарантий относительно непрерывности работы, пригодности для конкретных целей или соответствия ожиданиям.\n\nНазвания продуктов и логотипы третьих сторон принадлежат их правообладателям.",
    ),
    (
        "legal.core.intro",
        "The tunnel uses the open-source Xray-core.",
        "Туннель использует открытое ядро Xray-core.",
    ),
    (
        "legal.core.body",
        "Routing and supported protocols. License and components are in the project repository.",
        "Маршрутизация и поддерживаемые протоколы. Лицензия и состав — в репозитории проекта.",
    ),
    ("legal.link.repo", "Xray-core repository", "Репозиторий Xray-core"),
    ("legal.link.release", "Xray-core release v26.3.27", "Релиз Xray-core v26.3.27"),
    ("logs.nav_title", "Logs & statistics", "Логи и статистика"),
    ("logs.section_level", "Xray log level", "Уровень логов Xray"),
    ("logs.section_stats", "Statistics", "Статистика"),
    ("logs.section_log", "Log", "Журнал"),
    ("logs.level.picker_label", "Xray log level", "Уровень логов Xray"),
    (
        "logs.level.footnote",
        "Applied on the next VPN reconnect. Debug/info produce a lot of output and should be used only for short troubleshooting sessions.",
        "Применяется при следующем подключении VPN. Debug/info порождают много записей — включайте только для короткой диагностики.",
    ),
    ("logs.level.debug", "Debug", "Debug"),
    ("logs.level.info", "Info", "Info"),
    ("logs.level.warning", "Warning", "Warning"),
    ("logs.level.error", "Error", "Error"),
    ("logs.level.none", "Off", "Выкл."),
    ("logs.stat.state", "Status", "Состояние"),
    ("logs.stat.uptime", "Connected", "В сети"),
    ("logs.stat.routing", "Routing", "Маршрутизация"),
    ("logs.stat.routing_on", "On", "Включена"),
    ("logs.stat.routing_off", "Off", "Выключена"),
    ("logs.stat.profile", "Profile", "Профиль"),
    ("logs.stat.last_error", "Last error", "Последняя ошибка"),
    (
        "logs.empty",
        "No entries yet — connect to VPN or open this section after some actions.",
        "Пока нет записей — подключитесь к VPN или откройте этот раздел после действий.",
    ),
    ("logs.clear", "Clear log", "Очистить журнал"),
    ("logs.copy_summary", "Copy summary", "Скопировать сводку"),
    ("logs.summary.app_fmt", "SharX Connect %@", "SharX Connect %@"),
    ("logs.summary.vpn_fmt", "VPN: %@", "VPN: %@"),
    ("logs.summary.routing_fmt", "Routing: %@", "Маршрутизация: %@"),
    ("logs.summary.routing_on", "on", "вкл"),
    ("logs.summary.routing_off", "off", "выкл"),
    ("logs.summary.profile_fmt", "profile: %@", "профиль: %@"),
    ("logs.summary.profile_empty", "profile: —", "профиль: —"),
    ("logs.summary.error_fmt", "Error: %@", "Ошибка: %@"),
    ("logs.summary.section_log", "— Log —", "— Журнал —"),
    ("routing.nav_title", "Routing", "Маршрутизация"),
    ("routing.toggle_title", "Routing", "Маршрутизация"),
    (
        "routing.toggle_subtitle",
        "Turn off to stop using saved profiles.",
        "Выключите, чтобы не использовать сохранённые профили.",
    ),
    ("routing.section.general", "General", "Общие"),
    (
        "routing.disabled_notice",
        "Profiles are saved but not used.",
        "Профили сохранены, но не используются.",
    ),
    ("routing.empty_title", "No profiles", "Нет профилей"),
    (
        "routing.empty_desc",
        "Add a profile with “+” in the section header, or refresh your subscription.",
        "Добавьте профиль кнопкой «+» в заголовке секции или обновите подписку.",
    ),
    ("routing.remove_all_title", "Delete all routing profiles?", "Удалить все профили маршрутизации?"),
    ("routing.remove_all_delete", "Delete all", "Удалить всё"),
    ("routing.new_profile_title", "New profile", "Новый профиль"),
    (
        "routing.new_profile_message",
        "Enter a name or leave empty for “New profile”.",
        "Введите название или оставьте пустым — будет «Новый профиль».",
    ),
    (
        "routing.remove_all_message",
        "The settings file will be cleared. VPN will fall back to default rules.",
        "Файл настроек будет очищен. Для VPN снова будут использоваться правила по умолчанию.",
    ),
    ("routing.section_profiles", "Profiles", "Профили"),
    ("routing.section_names", "Profile names", "Имена профилей"),
    ("routing.new_profile_a11y", "New profile", "Новый профиль"),
    ("routing.edit_names_a11y", "Edit profile names", "Редактировать названия профилей"),
    ("routing.delete_all_menu", "Delete all profiles…", "Удалить все профили…"),
    ("routing.more_actions_a11y", "More actions", "Другие действия"),
    ("routing.active_vpn_a11y", "This profile is active for VPN", "Этот профиль выбран для VPN"),
    (
        "routing.active_routing_paused_a11y",
        "Profile is selected, routing is off in settings",
        "Профиль выбран, маршрутизация выключена в настройках",
    ),
    ("routing.set_active_a11y", "Make this profile active for VPN", "Сделать этот профиль активным для VPN"),
    (
        "routing.row_routing_off_hint",
        "Selected, but routing is off",
        "Выбран, но маршрутизация выключена",
    ),
    ("routing.import.nav", "Import routing", "Импорт маршрутизации"),
    (
        "routing.import.note",
        "The profile will be saved and applied on the next connection.",
        "Профиль будет сохранён и применится при следующем подключении.",
    ),
    ("routing.import.section_profile", "Profile", "Профиль"),
    ("routing.import.field.name", "Name", "Имя"),
    ("routing.import.field.global_proxy", "All traffic through VPN", "Весь трафик через VPN"),
    ("routing.import.field.domain_strategy", "Domain mode", "Режим для имён"),
    ("routing.import.field.updated", "Updated", "Обновлено"),
    ("routing.chain.order_title", "Rule order", "Порядок правил"),
    ("routing.home.order_title", "Rule order", "Порядок правил"),
    (
        "routing.home.order_hint",
        "Site and address lists are configured under “Strategy & mode” — tap a chain step.",
        "Списки сайтов и адресов задаются в «Стратегия и режим» — нажмите на шаг цепочки.",
    ),
    ("routing.strategy.nav", "Strategy", "Стратегия"),
    (
        "routing.strategy.intro",
        "Configure whether all traffic uses VPN, rule order, and how domains are handled.",
        "Здесь задаётся, весь ли трафик через VPN, порядок правил и поведение для имён сайтов.",
    ),
    ("routing.strategy.all_vpn", "All traffic through VPN", "Весь трафик через VPN"),
    (
        "routing.strategy.split_hint",
        "If off, traffic outside rules goes direct (split tunnel).",
        "Если выключено, трафик вне правил пойдёт напрямую (сплит-туннель).",
    ),
    ("routing.strategy.custom_order_text", "Custom order as text", "Свой порядок текстом"),
    (
        "routing.strategy.custom_order_hint",
        "Only if you were given a ready-made order string.",
        "Только если вам передали готовую строку порядка.",
    ),
    ("routing.strategy.mode_custom", "Custom mode string", "Своя строка режима"),
    (
        "routing.strategy.mode_custom_hint",
        "If you were given a non-standard value.",
        "Если вам задали нестандартное значение.",
    ),
    ("routing.strategy.picker_mode", "Mode", "Режим"),
    ("routing.strategy.domain_mode_a11y", "Domain strategy mode", "Режим стратегии домена"),
    ("routing.strategy.fake_dns", "Fake DNS", "Fake DNS"),
    ("routing.strategy.use_geo_lists", "Use downloaded lists", "Использовать загруженные списки"),
    (
        "routing.strategy.geo_hint",
        "Lists are configured under “Geo files”.",
        "Списки настраиваются в разделе «Гео-файлы».",
    ),
    ("routing.strategy.save", "Save", "Сохранить"),
    ("routing.dns.nav", "DNS", "DNS"),
    (
        "routing.dns.intro",
        "Choose which name servers the tunnel uses.",
        "Здесь задаётся, какие серверы имён использовать в туннеле.",
    ),
    ("routing.dns.section_primary", "Primary DNS", "Основной DNS"),
    ("routing.dns.section_secondary", "Secondary DNS", "Дополнительный DNS"),
    (
        "routing.dns.hosts_hint",
        "Each line: hostname and address separated by a space.",
        "Каждая строка: имя сайта и адрес через пробел.",
    ),
    ("routing.dns.static_hosts", "Static hosts", "Статические хосты"),
    ("routing.geo.nav", "Geo files", "Гео-файлы"),
    (
        "routing.geo.intro",
        "Enter URLs for country / site-category lists. The app downloads them when you tap the button.",
        "Укажите ссылки на списки для правил по странам и категориям сайтов. Приложение скачает их при нажатии кнопки.",
    ),
    ("routing.geo.section_urls", "Download URLs", "Ссылки для скачивания"),
    ("routing.geo.downloading", "Downloading geo files…", "Скачивание гео-файлов…"),
    ("routing.geo.download_button", "Download from links", "Скачать по ссылкам"),
    ("routing.geo.network_hint", "Internet access is required.", "Нужен доступ в интернет."),
    ("routing.geo.section_local", "On device", "На устройстве"),
    ("routing.geo.save_links", "Save URLs to profile", "Сохранить ссылки в профиль"),
    (
        "routing.dual.sites_hint",
        "One value per line: domain or category from the catalog.",
        "По одному значению на строку: домен или категория из каталога.",
    ),
    ("routing.dual.catalog_hint", "Open the catalog with the top-right button.", "Каталог открывается кнопкой справа вверху."),
    ("routing.dual.sites_header", "Sites & domains", "Сайты и домены"),
    ("routing.dual.sites_count", "Non-empty lines: %lld", "Непустых строк: %lld"),
    (
        "routing.dual.ip_hint",
        "One IP or range per line.",
        "IP или диапазон — по одному на строку.",
    ),
    ("routing.dual.ip_header", "IPs & networks", "IP и сети"),
    ("routing.dual.catalog", "Catalog", "Каталог"),
    ("routing.geosite.loaded", "Loaded category list from file", "Используется загруженный список категорий"),
    (
        "routing.geosite.builtin_only",
        "List from settings is not loaded — built-in hints only",
        "Список из настроек не загружен — только встроенные подсказки",
    ),
    ("routing.geosite.nav", "Categories", "Категории"),
    ("routing.chain.summary", "Sites: %lld · IP: %lld", "Сайты: %lld · IP: %lld"),
    ("routing.chain.custom_order", "Custom order", "Свой порядок"),
    ("routing.chain.drag_a11y", "Reorder: %@", "Перетащить: %@"),
    (
        "routing.chain.step_a11y",
        "%@, sites %lld, IP %lld",
        "%@, сайты %lld, IP %lld",
    ),
    ("routing.home.card.summary", "Summary", "Сводка"),
    ("routing.home.card.settings", "Settings", "Настройки"),
    ("routing.home.metric.vpn", "Through VPN", "Через VPN"),
    ("routing.home.metric.direct", "Direct", "Напрямую"),
    ("routing.home.metric.block", "Block", "Блок"),
    ("routing.home.pill_lists", "Lists", "Списки"),
    ("routing.home.nav.strategy", "Strategy & mode", "Стратегия и режим"),
    ("routing.home.nav.geo", "Geo files", "Гео-файлы"),
    ("routing.home.nav.dns", "DNS & domains", "DNS и домены"),
    (
        "routing.home.dns.subtitle",
        "Remote and home DNS, static hosts.",
        "Удалённый и домашний DNS, хосты.",
    ),
    ("routing.home.nav.profile", "Profile", "Профиль"),
    ("routing.home.strategy.subtitle_fallback", "Strategy & order", "Стратегия и порядок"),
    ("routing.home.route.default", "Default order", "Порядок по умолчанию"),
    ("routing.home.route.custom", "Custom rule order", "Свой порядок правил"),
    ("routing.home.geo.links_set", "Links set", "Ссылки заданы"),
    ("routing.home.geo.add_links", "Add links", "Добавьте ссылки"),
    ("routing.geo.error_save", "Couldn’t save", "Ошибка сохранения"),
    ("routing.geo.error_download", "Couldn’t download", "Ошибка загрузки"),
    ("routing.dns.field_type", "Type", "Тип"),
    ("routing.dns.field_address", "Address or domain", "Адрес или домен"),
    ("routing.dns.field_ip", "IP", "IP"),
    ("routing.dns.field_domain", "Domain", "Домен"),
    ("routing.dns.field_note", "Note (optional)", "Заметка (необязательно)"),
    ("routing.geo.field_geoip", "GeoIP list URL", "Ссылка на список по IP"),
    ("routing.geo.field_geosite", "Geosite list URL", "Ссылка на список по сайтам"),
    ("routing.geo.label_ip_list", "IP list", "Список по IP"),
    ("routing.geo.label_sites_list", "Sites list", "Список по сайтам"),
    ("routing.strategy.card_traffic", "Traffic", "Трафик"),
    ("routing.strategy.card_rule_order", "Rule order", "Порядок правил"),
    ("routing.strategy.card_domain", "Domain strategy", "Стратегия домена"),
    ("routing.strategy.card_extra", "More", "Дополнительно"),
    ("routing.strategy.field_order_line", "Order string", "Строка порядка"),
    (
        "routing.strategy.domain_detail.ipif_non_match",
        "Match by domain first; on failure, match by IP.",
        "Сначала сопоставление по домену, при неудаче — по IP.",
    ),
    (
        "routing.strategy.domain_detail.as_is",
        "Use the domain as in the original request.",
        "Использовать домен как в исходном запросе.",
    ),
    (
        "routing.strategy.domain_detail.ip_on_demand",
        "When needed, the name is resolved according to the mode rules.",
        "При необходимости имя превращается в адрес по правилам режима.",
    ),
    (
        "routing.strategy.validation_empty_order",
        "Enter a non-empty rule order or turn off custom order.",
        "Укажите непустой порядок правил или отключите режим «свой порядок».",
    ),
    (
        "routing.strategy.validation_empty_domain",
        "Select a domain strategy or enter a custom value.",
        "Укажите стратегию домена или выберите предустановку.",
    ),
    (
        "routing.chain.reorder_hint",
        "Drag up or down to change order.",
        "Потяните вверх или вниз, чтобы поменять порядок",
    ),
    ("routing.step.block.title", "Block", "Блок"),
    ("routing.step.proxy.title", "VPN", "VPN"),
    ("routing.step.direct.title", "Direct", "Напрямую"),
    ("routing.step.block.detail", "Deny", "Запрет"),
    ("routing.step.proxy.detail", "Through tunnel", "Через туннель"),
    ("routing.step.direct.detail", "Bypass VPN", "Мимо VPN"),
    (
        "routing.chain.sentence_fmt",
        "First “%1$@”, then “%2$@”, then “%3$@”.",
        "Сначала «%1$@», затем «%2$@», затем «%3$@».",
    ),
    ("routing.step.block.rules_title", "Block", "Заблокировать"),
    (
        "routing.step.block.rules_subtitle",
        "Sites and addresses that must not load.",
        "Сайты и адреса, которые не должны открываться.",
    ),
    ("routing.step.proxy.rules_title", "Through VPN", "Через VPN"),
    (
        "routing.step.proxy.rules_subtitle",
        "Sites and addresses over the secure connection.",
        "Сайты и адреса через защищённое соединение.",
    ),
    ("routing.step.direct.rules_title", "Direct", "Напрямую"),
    (
        "routing.step.direct.rules_subtitle",
        "Bypass VPN: these sites and addresses go outside the tunnel.",
        "Обход VPN: эти сайты и адреса без туннеля.",
    ),
    (
        "routing.chain.instruction_reordering",
        "Drag a row up or down. Tap “Done” to open lists again.",
        "Перетащите строку вверх или вниз. Нажмите «Готово», чтобы снова открывать списки.",
    ),
    (
        "routing.chain.instruction_editing",
        "Tap a rule to manage sites and addresses. Order — with the button below.",
        "Нажмите правило, чтобы задать сайты и адреса. Порядок — кнопкой ниже.",
    ),
    ("routing.chain.change_order", "Change order", "Изменить порядок"),
    (
        "tunnel.error.no_nodes",
        "This subscription has no servers to connect with.",
        "В подписке нет серверов для подключения.",
    ),
    (
        "vpn.manager.load_error_fmt",
        "VPN load error: %@",
        "Ошибка загрузки VPN: %@",
    ),
    ("vpn.manager.no_manager", "VPN manager unavailable.", "Нет менеджера VPN"),
    (
        "vpn.manager.simulator_unsupported",
        "VPN (Packet Tunnel) does not work in the iOS Simulator — the usual error is “IPC failed”. Use an iPhone or iPad to connect.",
        "VPN (Packet Tunnel) в iOS Simulator не работает — типичная ошибка «IPC failed». Подключайтесь с iPhone или iPad.",
    ),
    (
        "qr.camera_denied",
        "No camera access. Allow it in Settings → SharX Connect.",
        "Нет доступа к камере. Разрешите в Настройках → SharX Connect.",
    ),
    ("probe.error.port", "Port", "Порт"),
    ("probe.error.timeout", "Timeout", "Таймаут"),
    ("probe.error.bad_url", "Cannot parse URL", "Не разобрать URL"),
    (
        "subscription.traffic.no_data",
        "Traffic: no data (refresh subscription)",
        "Трафик: нет данных (обновите подписку)",
    ),
    ("subscription.traffic.limit_prefix", "limit %@", "лимит %@"),
    ("subscription.traffic.until_prefix", "until %@", "до %@"),
    ("routing.geo.no_file", "no file", "нет файла"),
    ("routing.geo.no_app_dir", "No access to the app container.", "Нет доступа к каталогу приложения."),
    ("routing.geo.bad_url", "Invalid URL.", "Некорректный URL."),
    ("routing.geo.http_status_fmt", "Server returned code %lld.", "Сервер вернул код %lld."),
]

SUPPLEMENT = {k: unit(en, ru) for k, en, ru in PAIRS}


def main() -> int:
    data = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    old_strings = data.get("strings", {})
    kept: dict[str, dict] = {}
    for k, v in old_strings.items():
        if not k or not KEEP_KEY.match(k):
            continue
        if HAS_CYRILLIC.search(k):
            continue
        kept[k] = v
    # Supplement overwrites / adds fresh translations
    kept.update(SUPPLEMENT)
    data["strings"] = dict(sorted(kept.items(), key=lambda x: x[0].lower()))
    data["sourceLanguage"] = "en"
    data["version"] = "1.0"
    CATALOG_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {len(kept)} keys to {CATALOG_PATH}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
