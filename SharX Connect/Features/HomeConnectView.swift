import Combine
import NetworkExtension
import SharXCore
import SwiftData
import SwiftUI
import UIKit

/// Один экран: подключение, список подписок и серверов, тест задержки на месте.
struct HomeConnectView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(VPNManager.self) private var vpn
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sharxPalette) private var palette
    @Query(sort: \SubscriptionEntity.name) private var subscriptions: [SubscriptionEntity]

    @AppStorage("activeVPNSubscriptionId") private var activeVPNSubscriptionId: String = ""
    @AppStorage(ServerProbePreferences.methodKey) private var probeMethodRaw: String = ServerProbeService.ProbeMethod.tcpConnect.rawValue
    @AppStorage(ServerProbePreferences.displayStyleKey) private var probeDisplayStyleRaw: String = ServerProbeDisplayStyle.latency.rawValue

    @State private var banners = StatusBannerCenter.shared
    @State private var showAdd = false
    /// Предзаполнение URL при открытии формы (например, из буфера).
    @State private var subscriptionAddPrefillURL: URL?
    @State private var showSettings = false
    @State private var settingsGearRotationDegrees: Double = 0
    /// Свернутые блоки серверов (по id подписки).
    @State private var collapsedServerLists: Set<UUID> = []
    @State private var probeResults: [UUID: [ServerProbeService.LineResult]] = [:]
    @State private var probingIds: Set<UUID> = []
    @State private var connectSuccessFeedbackTick: Int = 0
    @State private var showQRScanner = false
    @State private var subscriptionSettingsRoute: SubscriptionSettingsRoute?

    @ScaledMetric(relativeTo: .title2) private var connectRingDiameter: CGFloat = 88
    @ScaledMetric(relativeTo: .title2) private var connectGlyphPointSize: CGFloat = 32

    private let refresh = SubscriptionRefreshService()

    private var probeMethod: ServerProbeService.ProbeMethod {
        ServerProbeService.ProbeMethod(rawValue: probeMethodRaw) ?? .tcpConnect
    }

    private var probeDisplayStyle: ServerProbeDisplayStyle {
        ServerProbeDisplayStyle(rawValue: probeDisplayStyleRaw) ?? .latency
    }

    private var activeSubscription: SubscriptionEntity? {
        guard let u = UUID(uuidString: activeVPNSubscriptionId) else { return subscriptions.first }
        return subscriptions.first { $0.id == u } ?? subscriptions.first
    }

    /// Строка, уникально идентифицирующая текущий активный узел (подписка + выбранный индекс + его имя).
    /// Используется в `.onChange` как триггер для переотправки Live Activity /
    /// Dynamic Island, когда пользователь сменил сервер без реконнекта.
    private var activeNodeIdentitySignature: String {
        guard let sub = activeSubscription, !sub.nodes.isEmpty else { return "" }
        let index = min(max(0, sub.selectedNodeIndex), sub.nodes.count - 1)
        return "\(sub.id.uuidString)#\(index)#\(sub.nodes[index].name)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: SharXTheme.Spacing.lg) {
                    connectHero

                    if subscriptions.isEmpty {
                        emptyState
                    } else {
                        subscriptionsStack
                    }
                }
                .padding(.horizontal, SharXTheme.Spacing.screenHorizontal)
                .padding(.bottom, SharXTheme.Spacing.screenBottom)
            }
            .scrollIndicators(.hidden)
            .sharxScreenBackground()
            .navigationTitle("home.nav_title")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(.spring(response: 0.52, dampingFraction: 0.78)) {
                            settingsGearRotationDegrees += 360
                        }
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .symbolRenderingMode(.hierarchical)
                            .rotationEffect(.degrees(settingsGearRotationDegrees))
                            .sharxPaletteIcon()
                    }
                    .accessibilityLabel("toolbar.settings")
                }
                ToolbarItem(placement: .principal) {
                    statusBannerHost
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("menu.scan_qr", systemImage: "qrcode.viewfinder") {
                            showQRScanner = true
                        }
                        Button("menu.paste_clipboard", systemImage: "doc.on.clipboard") {
                            pasteSubscriptionFromClipboard()
                        }
                        Button("menu.enter_manually", systemImage: "keyboard") {
                            subscriptionAddPrefillURL = nil
                            showAdd = true
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .symbolRenderingMode(.hierarchical)
                            .font(.title3)
                            .sharxPaletteIcon()
                    }
                    .accessibilityLabel("toolbar.add_subscription")
                }
            }
            .onAppear {
                if activeVPNSubscriptionId.isEmpty, let first = subscriptions.first {
                    activeVPNSubscriptionId = first.id.uuidString
                }
                refreshLiveActivitySharedPayload()
            }
            .onChange(of: activeVPNSubscriptionId) { _, _ in
                refreshLiveActivitySharedPayload()
                // Push the updated subscription/server name into a running
                // Live Activity so Dynamic Island's country flag reflects the
                // user's current selection without requiring a reconnect.
                if vpn.status == .connected || vpn.status == .connecting || vpn.status == .reasserting {
                    applyLiveActivity(status: vpn.status)
                }
            }
            .onChange(of: activeNodeIdentitySignature) { _, _ in
                refreshLiveActivitySharedPayload()
                if vpn.status == .connected || vpn.status == .connecting || vpn.status == .reasserting {
                    applyLiveActivity(status: vpn.status)
                }
            }
            .sheet(isPresented: $showAdd, onDismiss: {
                subscriptionAddPrefillURL = nil
            }) {
                AppThemedSheetRoot {
                    NavigationStack {
                        AddSubscriptionForm(initialURL: subscriptionAddPrefillURL) {
                            showAdd = false
                            subscriptionAddPrefillURL = nil
                        }
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                AppThemedSheetRoot(resetIdentityOnThemeChange: true) {
                    SettingsView()
                        .environment(vpn)
                        .environment(TunnelActivityLog.shared)
                }
            }
            .sheet(isPresented: $showQRScanner) {
                AppThemedSheetRoot {
                    NavigationStack {
                        QRCodeScannerView(
                            onCode: { code in
                                showQRScanner = false
                                applyScannedSubscriptionCode(code)
                            },
                            onCancel: {
                                showQRScanner = false
                            }
                        )
                        .ignoresSafeArea()
                        .navigationTitle("qr.title")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("common.close") {
                                    showQRScanner = false
                                }
                            }
                        }
                    }
                }
            }
            .sheet(item: $subscriptionSettingsRoute) { route in
                AppThemedSheetRoot {
                    NavigationStack {
                        if let sub = subscriptions.first(where: { $0.id == route.id }) {
                            SubscriptionSettingsView(entity: sub)
                        } else {
                            Text("subscription.not_found")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                Task { await runScheduledSubscriptionRefreshes() }
            }
            .onChange(of: vpn.status) { _, new in
                if new == .connected {
                    connectSuccessFeedbackTick &+= 1
                }
                applyLiveActivity(status: new)
            }
            .sensoryFeedback(.success, trigger: connectSuccessFeedbackTick)
        }
    }

    private var connectHero: some View {
        HStack(alignment: .top, spacing: SharXTheme.Spacing.md + 4) {
            connectHeroTextBlock
                .frame(maxWidth: .infinity, alignment: .leading)
            /// Без `ViewThatFits`: иначе при смене длины подписи переключалась колонка/стек и кнопка «прыгала».
            connectHeroControls
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(SharXTheme.Spacing.heroPadding)
        .background { SharXHeroCardBackground() }
    }

    private var connectHeroTextBlock: some View {
        VStack(alignment: .leading, spacing: SharXTheme.Spacing.sm) {
            let isConnected = vpn.status == .connected
            Text(vpn.statusLabel)
                .font(
                    palette.prefersMonospacedStatusFont
                        ? SharXTheme.Typography.statusTitle.monospaced()
                        : SharXTheme.Typography.statusTitle
                )
                .foregroundStyle(palette.statusTitleStyle(colorScheme: colorScheme, isConnected: isConnected))
                .multilineTextAlignment(.leading)
            statusSubtitleView
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .animation(nil, value: statusSubtitleIdentity)
            if vpn.status == .connected, vpn.sessionConnectedAt != nil {
                connectionUptimeLabel
            }
        }
    }

    private var connectHeroControls: some View {
        VStack(spacing: SharXTheme.Spacing.sm + 2) {
            ZStack {
                // Расходящиеся концентрические круги вокруг кнопки: включаются
                // во время `.connecting` (быстрая пульсация) и `.connected` /
                // `.reasserting` (спокойная). Чистая UI-анимация, звука нет.
                ConnectRippleView(
                    isActive: connectRippleIsActive,
                    isFast: vpn.status == .connecting,
                    color: connectRippleColor,
                    baseDiameter: connectRingDiameter
                )
                Button {
                    Task { await connectMainButtonTapped() }
                } label: {
                    connectMainButtonContent
                }
                .buttonStyle(.plain)
                .disabled(connectMainButtonDisabled)
                .animation(.spring(response: 0.48, dampingFraction: 0.72), value: vpn.status)
                .accessibilityLabel(mainButtonAccessibilityLabel)
            }
            // Фиксируем размер ZStack под размер кнопки + запас под анимацию,
            // чтобы волны не влияли на layout соседних элементов.
            .frame(width: connectRingDiameter + 48, height: connectRingDiameter + 48)

            if showDisconnectControl {
                Button("home.disconnect") {
                    Task { await vpn.disconnect() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
        }
    }

    private var connectRippleIsActive: Bool {
        switch vpn.status {
        case .connecting, .connected, .reasserting:
            return true
        default:
            return false
        }
    }

    private var connectRippleColor: Color {
        // В `connected` волна зелёная (как и сама кнопка), чтобы не было диссонанса.
        // В остальных активных состояниях — цвет палитры.
        if vpn.status == .connected {
            return .green
        }
        return palette == .system ? Color.accentColor : palette.accentColor(colorScheme: colorScheme)
    }

    /// Главная круглая кнопка работает как тумблер: в `.connected`/`.reasserting`
    /// по тапу — отключаемся, в остальных разрешённых состояниях — подключаемся.
    /// Раньше она всегда вызывала `connect`, и в подключённом состоянии тап по
    /// «красивому значку с молнией» визуально ничего не делал (а VPNManager.connect
    /// справедливо решал, что мы уже подключены, и ничего не предпринимал).
    private func connectMainButtonTapped() async {
        switch vpn.status {
        case .connected, .reasserting:
            await vpn.disconnect()
        default:
            await connectTapped()
        }
    }

    private var mainButtonAccessibilityLabel: LocalizedStringKey {
        switch vpn.status {
        case .connected, .reasserting:
            return "home.disconnect"
        default:
            return "home.connect"
        }
    }

    private var showDisconnectControl: Bool {
        vpn.status == .connected || vpn.status == .reasserting
    }

    private var connectMainButtonDisabled: Bool {
        if activeSubscription == nil || (activeSubscription?.nodes.isEmpty ?? true) {
            return true
        }
        switch vpn.status {
        case .connecting, .disconnecting:
            return true
        default:
            return false
        }
    }

    private var connectMainButtonContent: some View {
        let colors = connectButtonGradientColors
        let scale = connectMainButtonScale
        return ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: connectRingDiameter, height: connectRingDiameter)
                .shadow(color: colors.first?.opacity(0.35) ?? Color.accentColor.opacity(0.35), radius: 12, y: 6)
            switch vpn.status {
            case .connecting, .disconnecting:
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.15)
                    .transition(.scale.combined(with: .opacity))
            default:
                Image(systemName: connectBoltIconName)
                    .font(.system(size: connectGlyphPointSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .scaleEffect(scale)
    }

    private var connectMainButtonScale: CGFloat {
        switch vpn.status {
        case .connecting, .disconnecting:
            return 0.94
        case .connected:
            return 1.0
        default:
            return 1.0
        }
    }

    private var connectButtonGradientColors: [Color] {
        // Подключённое состояние всегда зелёное — это не «акцент», а
        // понятный статусный цвет, и мы не хотим его перекрашивать темой.
        // В остальных состояниях берём палитру: главная кнопка должна
        // чётко выглядеть «как тема».
        switch vpn.status {
        case .connected:
            return [Color.green, Color.green.opacity(0.72)]
        case .connecting, .disconnecting, .reasserting:
            let base = palette.primaryButtonGradient(colorScheme: colorScheme)
            return base.map { $0.opacity(0.72) }
        default:
            return palette.primaryButtonGradient(colorScheme: colorScheme)
        }
    }

    private var connectBoltIconName: String {
        // Раньше в «неподключённом» состоянии было `bolt.badge.automatic`,
        // у которого сбоку значок «A» (automatic) — оно к VPN-тумблеру не
        // относится и сбивало с толку. Оставляем обычную молнию.
        switch vpn.status {
        case .connected:
            return "bolt.fill"
        case .reasserting:
            return "bolt.horizontal.fill"
        default:
            return "bolt.fill"
        }
    }

    @ViewBuilder
    private var connectionUptimeLabel: some View {
        if let start = vpn.sessionConnectedAt {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(formatConnectionDuration(from: start, to: context.date))
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func formatConnectionDuration(from start: Date, to now: Date) -> String {
        let sec = max(0, Int(now.timeIntervalSince(start)))
        let h = sec / 3600
        let m = (sec % 3600) / 60
        let s = sec % 60
        if h > 0 {
            return String(format: String(localized: "home.uptime.full"), h, m, s)
        }
        return String(format: String(localized: "home.uptime.short"), m, s)
    }

    /// Стабильный ключ для отключения анимации при смене подписи.
    private var statusSubtitleIdentity: String {
        if subscriptions.isEmpty { return "hint" }
        if let sub = activeSubscription, !sub.nodes.isEmpty {
            let i = min(max(0, sub.selectedNodeIndex), sub.nodes.count - 1)
            let name = sub.nodes[i].name
            return "\(sub.id.uuidString)|\(i)|\(name)"
        }
        return "select"
    }

    /// Подпись под заголовком: подписка и выбранный сервер (не состояние туннеля — оно в `VPNManager.statusLabel`).
    @ViewBuilder
    private var statusSubtitleView: some View {
        if subscriptions.isEmpty {
            Text(String(localized: "home.status.hint_add_subscription"))
        } else if let sub = activeSubscription, !sub.nodes.isEmpty {
            let i = min(max(0, sub.selectedNodeIndex), sub.nodes.count - 1)
            let nodeName = sub.nodes[i].name
            VStack(alignment: .leading, spacing: 4) {
                Text(String(format: String(localized: "home.status.through_subscription_line_fmt"), sub.effectiveDisplayName))
                Text(nodeName)
            }
        } else {
            Text(String(localized: "home.status.select_server_below"))
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("home.empty.title", systemImage: "rectangle.stack.badge.plus")
        } description: {
            Text("home.empty.description")
        }
        .padding(.vertical, SharXTheme.Spacing.xl + 8)
    }

    private var subscriptionsStack: some View {
        VStack(alignment: .leading, spacing: SharXTheme.Spacing.md + 2) {
            ForEach(subscriptions) { sub in
                SubscriptionCard(
                    entity: sub,
                    serversExpanded: Binding(
                        get: { !collapsedServerLists.contains(sub.id) },
                        set: { expanded in
                            if expanded {
                                collapsedServerLists.remove(sub.id)
                            } else {
                                collapsedServerLists.insert(sub.id)
                            }
                        }
                    ),
                    probeRows: probeResults[sub.id],
                    isProbing: probingIds.contains(sub.id),
                    probeDisplayStyle: probeDisplayStyle,
                    isVPNTarget: sub.id == activeSubscription?.id,
                    onSelectNode: { index in
                        var t = Transaction()
                        t.animation = nil
                        withTransaction(t) {
                            sub.selectedNodeIndex = index
                            activeVPNSubscriptionId = sub.id.uuidString
                        }
                    },
                    onRefresh: {
                        await refreshSubscription(sub)
                    },
                    onSpeedTest: {
                        await runSpeedTest(for: sub)
                    },
                    onSubscriptionSettings: {
                        subscriptionSettingsRoute = SubscriptionSettingsRoute(id: sub.id)
                    }
                )
                .contextMenu {
                    Button(role: .destructive) {
                        let others = subscriptions.filter { $0.id != sub.id }
                        modelContext.delete(sub)
                        probeResults[sub.id] = nil
                        if activeVPNSubscriptionId == sub.id.uuidString {
                            activeVPNSubscriptionId = others.first?.id.uuidString ?? ""
                        }
                    } label: {
                        Label("subscription.delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    /// Пишет выбранную подписку/сервер в App Group, чтобы
    /// `ToggleVPNIntent` из Пункта управления увидел те же значения даже
    /// если `applyLiveActivity` ещё ни разу не срабатывал в этой сессии
    /// (например, пользователь добавил подписку и сразу потянул тумблер CC).
    private func refreshLiveActivitySharedPayload() {
        let sub = activeSubscription
        let serverName: String? = {
            guard let sub, !sub.nodes.isEmpty else { return nil }
            let i = min(max(0, sub.selectedNodeIndex), sub.nodes.count - 1)
            return sub.nodes[i].name
        }()
        SharXVPNSessionMetadataStore.save(
            SharXVPNSessionMetadata(
                subscriptionName: sub?.effectiveDisplayName ?? "",
                serverName: serverName ?? ""
            )
        )
    }

    private func applyLiveActivity(status: NEVPNStatus) {
        let sub = activeSubscription
        let serverName: String? = {
            guard let sub, !sub.nodes.isEmpty else { return nil }
            let i = min(max(0, sub.selectedNodeIndex), sub.nodes.count - 1)
            return sub.nodes[i].name
        }()
        let subscriptionName = sub?.effectiveDisplayName
        // Пишем актуальные имена в App Group, чтобы `ToggleVPNIntent`
        // (виджет/Пункт управления) мог показать ту же подписку/сервер,
        // когда Live Activity стартуется не из главного приложения.
        SharXVPNSessionMetadataStore.save(
            SharXVPNSessionMetadata(
                subscriptionName: subscriptionName ?? "",
                serverName: serverName ?? ""
            )
        )
        LiveActivityController.shared.apply(
            status: status,
            subscriptionName: subscriptionName,
            serverName: serverName,
            connectedAt: vpn.sessionConnectedAt
        )
    }

    private func connectTapped() async {
        guard let sub = activeSubscription, !sub.nodes.isEmpty else {
            banners.showError(String(localized: "error.select_subscription_server"))
            return
        }
        do {
            try TunnelConfigWriter.writeXrayConfig(for: sub)
            try await vpn.ensureProfileConfigured()
            try await vpn.connect()
        } catch {
            banners.showError(error.localizedDescription)
            TunnelActivityLog.shared.record(String(format: String(localized: "error.connect_failed_log_fmt"), error.localizedDescription))
        }
    }

    /// Хост компактной статус-плашки для principal-слота toolbar'а
    /// (между `gearshape.fill` и `plus.circle.fill`, над large-title
    /// «SharX»). Когда `banners.current == nil` — ZStack пустой, слот
    /// занимает нулевое пространство и не трогает layout.
    @ViewBuilder
    private var statusBannerHost: some View {
        ZStack {
            if let current = banners.current {
                StatusBannerOverlay(item: current, compact: true) {
                    banners.dismissCurrent()
                }
                .id(current.id)
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .top)
                            .combined(with: .opacity)
                            .combined(with: .scale(scale: 0.92, anchor: .top)),
                        removal: .move(edge: .top)
                            .combined(with: .opacity)
                            .combined(with: .scale(scale: 0.92, anchor: .top))
                    )
                )
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: banners.current?.id)
    }

    private func refreshSubscription(_ entity: SubscriptionEntity) async {
        let subName = entity.effectiveDisplayName
        await performSubscriptionRefresh(entity, subscriptionName: subName, announceStart: true)
    }

    @MainActor
    private func performSubscriptionRefresh(
        _ entity: SubscriptionEntity,
        subscriptionName: String,
        announceStart: Bool
    ) async {
        let groupKey = "refresh-\(entity.id.uuidString)"
        if announceStart {
            banners.enqueue(
                StatusBannerCenter.Item(
                    groupKey: groupKey,
                    style: .progress,
                    message: SubscriptionRefreshNotice.inProgressMessage(for: subscriptionName),
                    minDuration: 0.8
                )
            )
        }
        do {
            let outcome = try await refresh.refresh(entity, context: modelContext) { event in
                switch event {
                case let .routingImported(name, change, becameActive):
                    banners.enqueue(
                        StatusBannerCenter.Item(
                            style: .success,
                            message: SubscriptionRefreshNotice.routingImportedMessage(
                                profileName: name,
                                change: change,
                                becameActive: becameActive
                            ),
                            minDuration: 1.8
                        )
                    )
                case .geoDownloadStarted:
                    banners.enqueue(
                        StatusBannerCenter.Item(
                            groupKey: "geo-\(entity.id.uuidString)",
                            style: .progress,
                            message: SubscriptionRefreshNotice.geoInProgressMessage,
                            minDuration: 0.8
                        )
                    )
                case let .geoDownloadFinished(update):
                    if let msg = SubscriptionRefreshNotice.geoFinishedMessage(update) {
                        banners.enqueue(
                            StatusBannerCenter.Item(
                                groupKey: "geo-\(entity.id.uuidString)",
                                style: .success,
                                message: msg,
                                minDuration: 1.8
                            )
                        )
                    }
                }
            }
            banners.enqueue(
                StatusBannerCenter.Item(
                    groupKey: groupKey,
                    style: .success,
                    message: SubscriptionRefreshNotice.completedMessage(
                        subscriptionName: subscriptionName,
                        nodeCount: outcome.nodeCount
                    ),
                    minDuration: 1.8
                )
            )
        } catch {
            banners.showError(Self.localizedFetchError(error))
        }
    }

    /// Разворачивает `SubscriptionFetchError` в локализованную строку для
    /// баннера. Специальный случай — `deviceLimitReached` (Remnawave HWID).
    /// Остальные ошибки идут через штатный `localizedDescription`, чтобы
    /// сетевые/транспортные ошибки оставались читаемыми «как есть».
    static func localizedFetchError(_ error: Error) -> String {
        if let fetchError = error as? SubscriptionFetchError {
            switch fetchError {
            case .deviceLimitReached:
                return String(localized: "error.device_limit_reached")
            case .emptyResponseBody:
                return String(localized: "error.empty_response_body")
            default:
                break
            }
        }
        return error.localizedDescription
    }

    private func runSpeedTest(for sub: SubscriptionEntity) async {
        probingIds.insert(sub.id)
        let rows = await ServerProbeService.probeAll(nodes: sub.nodes, method: probeMethod)
        probeResults[sub.id] = rows
        probingIds.remove(sub.id)
    }

    private func applyScannedSubscriptionCode(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            banners.showError(String(localized: "error.qr_empty"))
            return
        }
        guard let url = URL(string: trimmed) else {
            banners.showError(String(localized: "error.qr_bad"))
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if DeepLinkParser.isSupportedScheme(url) {
            if let parsed = DeepLinkParser.parseAddSubscription(url) {
                autoAddSubscription(url: parsed.url, name: parsed.name)
                return
            }
            if DeepLinkParser.parseRoutingAddPayload(url) != nil {
                NotificationCenter.default.post(name: .sharxInternalDeepLinkOpen, object: url)
                return
            }
        }
        if ["http", "https"].contains(scheme), url.host != nil {
            autoAddSubscription(url: url)
            return
        }
        if let httpsURL = URL(string: "https://\(trimmed)"), httpsURL.host != nil {
            autoAddSubscription(url: httpsURL)
            return
        }
        banners.showError(String(localized: "error.qr_bad"))
    }

    @MainActor
    private func runScheduledSubscriptionRefreshes() async {
        let now = Date()
        for sub in subscriptions where sub.autoRefreshEnabled {
            let interval = TimeInterval(sub.effectiveAutoRefreshIntervalSeconds)
            guard let last = sub.lastFetched else { continue }
            if now.timeIntervalSince(last) >= interval {
                // Auto-refresh не поднимает progress-баннер, чтобы не будить пользователя
                // каждые N минут, но переиспользует тот же pipeline: если в ходе
                // обновления реально что-то изменилось (импорт routing / обновление geo),
                // соответствующие success-баннеры всё-таки покажутся.
                await performSubscriptionRefresh(
                    sub,
                    subscriptionName: sub.effectiveDisplayName,
                    announceStart: false
                )
            }
        }
    }

    private func pasteSubscriptionFromClipboard() {
        guard let raw = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            banners.showError(String(localized: "error.clipboard_empty"))
            return
        }
        if let url = URL(string: raw), DeepLinkParser.isSupportedScheme(url) {
            if let parsed = DeepLinkParser.parseAddSubscription(url) {
                autoAddSubscription(url: parsed.url, name: parsed.name)
                return
            }
            // `sharx://routing/add/<base64>` and any other internal deep link – route through
            // the same handler as `onOpenURL` in RootTabView so the user sees the confirmation sheet.
            if DeepLinkParser.parseRoutingAddPayload(url) != nil {
                NotificationCenter.default.post(name: .sharxInternalDeepLinkOpen, object: url)
                return
            }
            banners.showError(String(localized: "error.clipboard_bad_url"))
            return
        }
        // Inline share-links: пользователь мог скопировать одну или несколько
        // ссылок вида `vless://` / `vmess://` / `trojan://` / `ss://` / `hy2://`
        // (часто — напрямую с панели или из чата). `SubscriptionParser` уже
        // умеет это всё разбирать (включая base64-пакованные списки и
        // free-text с вкраплениями share-links), так что мы просто спрашиваем
        // у него: распарсилось ли хоть что-то. Если да — создаём inline-
        // подписку, сам refresh-сервис разберёт её локально без сетевых
        // запросов.
        if let inlineNodes = try? SubscriptionParser.parse(plaintext: raw), !inlineNodes.isEmpty {
            autoAddInlineSubscription(body: raw, firstNodeName: inlineNodes.first?.name)
            return
        }
        let parsed =
            URL(string: raw)
            ?? URL(string: "https://\(raw)")
        guard let url = parsed, let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host != nil
        else {
            banners.showError(String(localized: "error.clipboard_bad_url"))
            return
        }
        autoAddSubscription(url: url)
    }

    /// Создаёт `SubscriptionEntity`, где в `sourceURLString` лежит не HTTP-URL,
    /// а сами share-link'и. `SubscriptionRefreshService.refresh` детектит такой
    /// случай по префиксу и парсит тело локально, без сетевого запроса.
    /// Имя по умолчанию — имя первой распарсенной ноды (там обычно есть
    /// человекочитаемая метка со страной), иначе fallback на `subscription.default_name`.
    private func autoAddInlineSubscription(body: String, firstNodeName: String?) {
        let trimmedName = firstNodeName?.trimmingCharacters(in: .whitespaces) ?? ""
        let displayName = trimmedName.isEmpty
            ? String(localized: "subscription.default_name")
            : trimmedName
        let entity = SubscriptionEntity(
            name: displayName,
            sourceURLString: body
        )
        // Inline-подписку нет смысла показывать в настройках с сырым
        // `vless://…` в поле «URL источника». Скрываем, пользователь
        // при желании откроет сам файл модели — а из UI карточку редактирует
        // как обычно (имя, выбор сервера и т.п.).
        entity.hideSourceURL = true
        modelContext.insert(entity)
        if activeVPNSubscriptionId.isEmpty {
            activeVPNSubscriptionId = entity.id.uuidString
        }
        let entityID = entity.id
        let subName = entity.effectiveDisplayName
        Task { @MainActor in
            await performSubscriptionRefresh(entity, subscriptionName: subName, announceStart: true)
            if entity.lastFetched == nil {
                if let stale = subscriptions.first(where: { $0.id == entityID }) {
                    modelContext.delete(stale)
                }
                if activeVPNSubscriptionId == entityID.uuidString {
                    activeVPNSubscriptionId = subscriptions.first(where: { $0.id != entityID })?.id.uuidString ?? ""
                }
            }
        }
    }

    /// Creates a subscription entity directly (no form) and triggers a refresh.
    /// Used for QR scans and clipboard pastes: URL is already known, so asking the user
    /// to re-confirm a name in a modal is just friction. The name falls back to the panel
    /// hint (`sharx://add?name=`), then to the host, then to the localized default.
    /// On refresh failure the entity is removed and the error goes to the top banner.
    private func autoAddSubscription(url: URL, name: String? = nil) {
        let trimmedName = name?.trimmingCharacters(in: .whitespaces) ?? ""
        let displayName: String = {
            if !trimmedName.isEmpty { return trimmedName }
            if let host = url.host, !host.isEmpty { return host }
            return String(localized: "subscription.default_name")
        }()
        let entity = SubscriptionEntity(
            name: displayName,
            sourceURLString: url.absoluteString
        )
        modelContext.insert(entity)
        if activeVPNSubscriptionId.isEmpty {
            activeVPNSubscriptionId = entity.id.uuidString
        }
        let entityID = entity.id
        let subName = entity.effectiveDisplayName
        Task { @MainActor in
            await performSubscriptionRefresh(entity, subscriptionName: subName, announceStart: true)
            // If the refresh hard-errored, the entity never saved `lastFetched`.
            // Roll back so a failed fetch does not leave a broken card in the list.
            if entity.lastFetched == nil {
                if let stale = subscriptions.first(where: { $0.id == entityID }) {
                    modelContext.delete(stale)
                }
                if activeVPNSubscriptionId == entityID.uuidString {
                    activeVPNSubscriptionId = subscriptions.first(where: { $0.id != entityID })?.id.uuidString ?? ""
                }
            }
        }
    }
}

private struct SubscriptionSettingsRoute: Identifiable {
    let id: UUID
}

// MARK: - Connect ripple

/// Три концентрических круга, расходящихся от главной кнопки. Это
/// исключительно визуальный индикатор («звуковая волна»), звук не играет.
///
/// Логика:
/// - `isActive == false` — волны скрыты, таймер анимации не работает.
/// - `isFast == true` — период 1.1 сек (быстрая пульсация при `.connecting`).
/// - `isFast == false` — период 2.2 сек (спокойное дыхание при `.connected`).
///
/// Реализовано через `TimelineView(.animation)` + чистая математика фаз, а не
/// через цепочку `withAnimation` — это исключает «застревание» анимации при
/// смене палитры/темы и не требует ручного управления стейтом.
private struct ConnectRippleView: View {
    let isActive: Bool
    let isFast: Bool
    let color: Color
    let baseDiameter: CGFloat

    private let waveCount: Int = 3
    private let maxExtraDiameter: CGFloat = 56

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive)) { context in
            let now = context.date.timeIntervalSinceReferenceDate
            let period: Double = isFast ? 1.1 : 2.2
            ZStack {
                ForEach(0..<waveCount, id: \.self) { i in
                    let stagger = Double(i) / Double(waveCount)
                    let phase = (now / period + stagger).truncatingRemainder(dividingBy: 1.0)
                    let eased = 1 - pow(1 - phase, 2)
                    let diameter = baseDiameter + CGFloat(eased) * maxExtraDiameter
                    let stroke = max(0.0, 1.0 - eased)
                    Circle()
                        .stroke(
                            color.opacity(0.55 * stroke),
                            lineWidth: 2
                        )
                        .frame(width: diameter, height: diameter)
                }
            }
            .compositingGroup()
        }
        .opacity(isActive ? 1 : 0)
        .animation(.easeInOut(duration: 0.35), value: isActive)
        .allowsHitTesting(false)
    }
}

// MARK: - Subscription block

private struct SubscriptionCard: View {
    @Bindable var entity: SubscriptionEntity
    @Binding var serversExpanded: Bool
    var probeRows: [ServerProbeService.LineResult]?
    var isProbing: Bool
    var probeDisplayStyle: ServerProbeDisplayStyle
    var isVPNTarget: Bool
    var onSelectNode: (Int) -> Void
    var onRefresh: () async -> Void
    var onSpeedTest: () async -> Void
    var onSubscriptionSettings: () -> Void

    @Environment(\.sharxPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @State private var isRefreshing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: SharXTheme.Spacing.md - 4) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: SharXTheme.Spacing.sm) {
                            Text(entity.effectiveDisplayName)
                                .font(SharXTheme.Typography.cardTitle)
                            if isVPNTarget {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                                    .accessibilityLabel("subscription.active_badge")
                            }
                        }
                        SubscriptionUsageView(raw: entity.subscriptionUserInfoRaw)
                    }
                    Spacer(minLength: SharXTheme.Spacing.sm)
                    cardActionButtons
                }
                // Panel-supplied links and announcement span the full card width below
                // the title / actions row — keeping them inside the title column would
                // clip them to roughly half the card because of the actions stack on the right.
                subscriptionPanelLinks
                subscriptionAnnounceBanner
            }
            .padding(.horizontal, SharXTheme.Spacing.cardPaddingH)
            .padding(.top, SharXTheme.Spacing.cardPaddingV)
            .padding(.bottom, 10)

            Divider().opacity(0.35)

            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    serversExpanded.toggle()
                }
            } label: {
                HStack(spacing: SharXTheme.Spacing.sm) {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .rotationEffect(.degrees(serversExpanded ? 0 : -90))
                        .foregroundStyle(.secondary)
                        .sharxPaletteIcon(.secondary)
                        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: serversExpanded)
                    Text("subscription.servers")
                        .font(SharXTheme.Typography.sectionLabel)
                    Text("(\(entity.nodes.count))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, SharXTheme.Spacing.cardPaddingH)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if serversExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    if entity.nodes.isEmpty {
                        Text("subscription.no_servers")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(SharXTheme.Spacing.md)
                    } else {
                        ForEach(Array(entity.nodes.enumerated()), id: \.element.id) { index, node in
                            let isSelected = index == entity.selectedNodeIndex
                            let accent = palette.accentColor(colorScheme: colorScheme)
                            // Фон — мягкая заливка акцентного цвета темы. В светлой
                            // схеме нужна чуть меньшая плотность, чем в тёмной,
                            // иначе выделение «давит» на остальной контент.
                            let highlightFill = accent.opacity(colorScheme == .dark ? 0.18 : 0.12)
                            // Последний ряд обязан повторить нижнее скругление самой
                            // карточки (`sharxCardBackground(cornerRadius: .md)` ниже),
                            // иначе заливка выделения и левая акцент-полоска лезут
                            // прямыми углами за рамку карточки. Шапка подписки сидит
                            // над списком без скругления — поэтому первый ряд
                            // остаётся с прямыми углами сверху.
                            let isLast = index == entity.nodes.count - 1
                            let rowShape = UnevenRoundedRectangle(
                                topLeadingRadius: 0,
                                bottomLeadingRadius: isLast ? SharXTheme.Radius.md : 0,
                                bottomTrailingRadius: isLast ? SharXTheme.Radius.md : 0,
                                topTrailingRadius: 0,
                                style: .continuous
                            )
                            Button {
                                onSelectNode(index)
                            } label: {
                                HStack(spacing: SharXTheme.Spacing.md - 4) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(node.name)
                                            .font(.body.weight(isSelected ? .semibold : .medium))
                                            .foregroundStyle(.primary)
                                        Text(node.kind.rawValue.uppercased())
                                            .font(.caption2)
                                            .foregroundStyle(
                                                isSelected
                                                    ? AnyShapeStyle(accent)
                                                    : AnyShapeStyle(HierarchicalShapeStyle.tertiary)
                                            )
                                    }
                                    Spacer(minLength: SharXTheme.Spacing.sm)
                                    probeTrailingView(index: index)
                                }
                                .padding(.horizontal, SharXTheme.Spacing.cardPaddingH)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                                .background(isSelected ? highlightFill : Color.clear)
                                .overlay(alignment: .leading) {
                                    if isSelected {
                                        Rectangle()
                                            .fill(accent)
                                            .frame(width: 3)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .clipShape(rowShape)
                                .animation(.easeInOut(duration: 0.18), value: isSelected)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                            if index < entity.nodes.count - 1 {
                                Divider()
                                    .padding(.leading, SharXTheme.Spacing.cardPaddingH)
                                    .opacity(0.28)
                            }
                        }
                    }
                }
                // Без `.move(edge: .top)` при сворачивании: иначе список «улетает» вверх к краю экрана.
                .transition(.opacity)
            }
        }
        .sharxCardBackground(cornerRadius: SharXTheme.Radius.md)
    }

    /// Trailing action cluster: per-subscription settings, speed test, refresh.
    /// Extracted into a computed property so the title row stays readable after the
    /// panel-links / announce rows were moved below the header.
    private var cardActionButtons: some View {
        HStack(spacing: SharXTheme.Spacing.xs) {
            Button {
                onSubscriptionSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.semibold))
                    .sharxPaletteIcon()
            }
            .buttonStyle(.bordered)
            .tint(cardActionTint)
            .accessibilityLabel("subscription.settings")

            Button {
                Task { await onSpeedTest() }
            } label: {
                Group {
                    if isProbing {
                        ProgressView()
                            .scaleEffect(0.85)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Image(systemName: "speedometer")
                            .font(.body.weight(.semibold))
                            .sharxPaletteIcon()
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.22), value: isProbing)
            }
            .buttonStyle(.bordered)
            .tint(cardActionTint)
            .disabled(isProbing || entity.nodes.isEmpty)
            .accessibilityLabel("subscription.speed_test")

            Button {
                Task {
                    isRefreshing = true
                    await onRefresh()
                    isRefreshing = false
                }
            } label: {
                Group {
                    if isRefreshing {
                        ProgressView()
                            .scaleEffect(0.85)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.body.weight(.semibold))
                            .sharxPaletteIcon()
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.22), value: isRefreshing)
            }
            .buttonStyle(.bordered)
            .tint(cardActionTint)
            .disabled(isRefreshing)
            .accessibilityLabel("subscription.refresh")
        }
    }

    /// `.buttonStyle(.bordered)` на карточке с материалом рисует фон как
    /// `tint.opacity(~0.12)`. Для `system` оставляем дефолтный accentColor,
    /// чтобы не ломать исходный нейтральный вид. Для остальных палитр
    /// форсируем акцент палитры — иначе подложка кнопки часто выглядит
    /// «серой», потому что tint пробивается через материал вяло.
    private var cardActionTint: Color {
        palette == .system ? Color.accentColor : palette.accentColor(colorScheme: colorScheme)
    }

    /// Happ/Incy `support-url` + `profile-web-page-url`: compact chip row shown only when
    /// the panel advertised at least one of the links. Opens in Safari / default handler.
    @ViewBuilder
    private var subscriptionPanelLinks: some View {
        let support = entity.supportURL
        let website = entity.webPageURL
        if support != nil || website != nil {
            HStack(spacing: SharXTheme.Spacing.sm) {
                if let url = support {
                    panelLinkChip(
                        systemImage: panelLinkIcon(for: url, fallback: "lifepreserver.fill"),
                        titleKey: "subscription.panel.support",
                        url: url
                    )
                }
                if let url = website {
                    panelLinkChip(
                        systemImage: "globe",
                        titleKey: "subscription.panel.website",
                        url: url
                    )
                }
            }
            .padding(.top, 2)
        }
    }

    private func panelLinkIcon(for url: URL, fallback: String) -> String {
        let host = url.host?.lowercased() ?? ""
        if host.contains("t.me") || host.contains("telegram.me") || url.scheme?.lowercased() == "tg" {
            return "paperplane.fill"
        }
        return fallback
    }

    private func panelLinkChip(systemImage: String, titleKey: LocalizedStringKey, url: URL) -> some View {
        let accent: Color = palette == .system ? Color.accentColor : palette.accentColor(colorScheme: colorScheme)
        let fillOpacity: Double = palette == .system ? 0.14 : (colorScheme == .dark ? 0.22 : 0.16)
        return Link(destination: url) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                Text(titleKey)
                    .font(.caption.weight(.medium))
            }
            .padding(.horizontal, SharXTheme.Spacing.sm)
            .padding(.vertical, 5)
            .background(accent.opacity(fillOpacity))
            .foregroundStyle(accent)
            .overlay(
                Capsule()
                    .strokeBorder(accent.opacity(palette == .system ? 0 : 0.35), lineWidth: 0.8)
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Happ/Incy `announce`: small informational banner under the subscription title.
    @ViewBuilder
    private var subscriptionAnnounceBanner: some View {
        if let announce = entity.announceText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !announce.isEmpty
        {
            let accent: Color = palette == .system ? Color.accentColor : palette.accentColor(colorScheme: colorScheme)
            let fillOpacity: Double = palette == .system ? 0.10 : (colorScheme == .dark ? 0.18 : 0.12)
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "megaphone.fill")
                    .font(.caption)
                    .foregroundStyle(accent)
                    .padding(.top, 2)
                Text(announce)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, SharXTheme.Spacing.sm)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(accent.opacity(fillOpacity), in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(accent.opacity(palette == .system ? 0 : 0.30), lineWidth: 0.8)
            )
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func probeTrailingView(index: Int) -> some View {
        if isProbing {
            ProgressView()
                .scaleEffect(0.75)
                .frame(minWidth: 28, alignment: .trailing)
                .transition(.opacity)
        } else if let rows = probeRows, index < rows.count {
            let row = rows[index]
            Group {
                switch probeDisplayStyle {
                case .latency:
                    if let ms = row.latencyMs {
                        Text(String(format: String(localized: "latency.ms"), Int(ms)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else if let err = row.errorMessage {
                        Text(err)
                            .font(.caption2)
                            .foregroundStyle(Color(.systemRed))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .multilineTextAlignment(.trailing)
                            // Ограничиваем ширину ошибки, чтобы не выдавливать имя сервера.
                            .frame(maxWidth: 120, alignment: .trailing)
                    }
                case .statusIcons:
                    if row.latencyMs != nil {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.subheadline)
                            .accessibilityLabel("probe.status.ok")
                    } else {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.subheadline)
                            .accessibilityLabel("probe.status.fail")
                    }
                }
            }
            // Блок пинга занимает ровно свою ширину — Spacer в HStack берёт остаток,
            // так что имя сервера слева не сдавливается.
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}
