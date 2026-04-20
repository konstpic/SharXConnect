import SharXCore
import SwiftUI

// MARK: - Domain mapping (UI ↔ routeOrder string)

enum RouteOrderStep: String, CaseIterable, Identifiable, Equatable {
    case block
    case proxy
    case direct

    var id: String { rawValue }

    /// Парсит строку вида `block-proxy-direct`, если это ровно одна перестановка трёх токенов.
    static func parsePermutation(_ s: String) -> [RouteOrderStep]? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: "-").map { String($0).lowercased().trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3 else { return nil }
        let parsed = parts.compactMap { RouteOrderStep(rawValue: $0) }
        guard parsed.count == 3, Set(parsed.map(\.rawValue)).count == 3 else { return nil }
        return parsed
    }

    static func encode(_ steps: [RouteOrderStep]) -> String {
        steps.map(\.rawValue).joined(separator: "-")
    }

    var title: String {
        switch self {
        case .block: String(localized: "routing.step.block.title")
        case .proxy: String(localized: "routing.step.proxy.title")
        case .direct: String(localized: "routing.step.direct.title")
        }
    }

    var detail: String {
        switch self {
        case .block: String(localized: "routing.step.block.detail")
        case .proxy: String(localized: "routing.step.proxy.detail")
        case .direct: String(localized: "routing.step.direct.detail")
        }
    }

    var symbolName: String {
        switch self {
        case .block: "hand.raised.fill"
        case .proxy: "lock.shield.fill"
        case .direct: "arrow.right.circle.fill"
        }
    }

    static func humanSentence(steps: [RouteOrderStep]) -> String {
        guard steps.count == 3 else { return "" }
        let t = steps.map(\.title)
        return String(format: String(localized: "routing.chain.sentence_fmt"), t[0], t[1], t[2])
    }

    func dualEditorSpec() -> (title: String, subtitle: String, sites: RoutingRuleField, ip: RoutingRuleField) {
        switch self {
        case .block:
            (
                String(localized: "routing.step.block.rules_title"),
                String(localized: "routing.step.block.rules_subtitle"),
                .blockSites,
                .blockIP
            )
        case .proxy:
            (
                String(localized: "routing.step.proxy.rules_title"),
                String(localized: "routing.step.proxy.rules_subtitle"),
                .proxySites,
                .proxyIP
            )
        case .direct:
            (
                String(localized: "routing.step.direct.rules_title"),
                String(localized: "routing.step.direct.rules_subtitle"),
                .directSites,
                .directIP
            )
        }
    }
}

// MARK: - Высота строки для вертикального перестановщика

private enum RouteOrderReorderSlotHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let n = nextValue()
        if n > value { value = n }
    }
}

// MARK: - Порядок правил: редакторы и ручная перестановка

struct RouteOrderRulesFlowView: View {
    let profileId: UUID
    @Binding var steps: [RouteOrderStep]
    var onChildSaved: () -> Void = {}
    /// Родитель может отключить прокрутку (например `ScrollView`), пока активен перенос строк.
    var onReorderModeChange: ((Bool) -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var lineStats: [RouteOrderStep: (sites: Int, ip: Int)] = [:]
    @State private var orderChangeTick: Int = 0
    @State private var isReorderingRules = false
    /// Активный жест: строка не переставляется в модели до отпускания — только смещения, без дёрганого `ForEach`.
    @State private var reorderSession: (step: RouteOrderStep, startIndex: Int, dy: CGFloat)? = nil
    /// Высота одной строки + интервал между строками (для расчёта, на сколько позиций сдвинули).
    @State private var reorderSlotHeight: CGFloat = 84

    var body: some View {
        VStack(alignment: .leading, spacing: SharXTheme.Spacing.md) {
            Text(isReorderingRules
                ? String(localized: "routing.chain.instruction_reordering")
                : String(localized: "routing.chain.instruction_editing"))
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer(minLength: 0)
                Button {
                    isReorderingRules.toggle()
                    onReorderModeChange?(isReorderingRules)
                    if isReorderingRules {
                        orderChangeTick &+= 1
                    } else {
                        reorderSession = nil
                    }
                } label: {
                    Label(
                        isReorderingRules ? String(localized: "common.done") : String(localized: "routing.chain.change_order"),
                        systemImage: isReorderingRules ? "checkmark.circle.fill" : "arrow.up.arrow.down.circle"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            VStack(spacing: SharXTheme.Spacing.sm) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { _, step in
                    let spec = step.dualEditorSpec()
                    let stats = lineStats[step] ?? (0, 0)
                    if isReorderingRules {
                        reorderingRow(step: step, sitesCount: stats.sites, ipCount: stats.ip)
                            .background {
                                GeometryReader { g in
                                    Color.clear.preference(
                                        key: RouteOrderReorderSlotHeightKey.self,
                                        value: g.size.height + SharXTheme.Spacing.sm
                                    )
                                }
                            }
                    } else {
                        NavigationLink {
                            RoutingDualRulesEditorView(
                                profileId: profileId,
                                title: spec.title,
                                subtitle: spec.subtitle,
                                sitesField: spec.sites,
                                ipField: spec.ip,
                                onSaved: {
                                    refreshLineStats()
                                    onChildSaved()
                                }
                            )
                        } label: {
                            ruleFlowRow(step: step, sitesCount: stats.sites, ipCount: stats.ip, showChevron: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .animation(
                isReorderingRules ? .spring(response: 0.38, dampingFraction: 0.86) : nil,
                value: steps
            )

            Text(RouteOrderStep.humanSentence(steps: steps))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .animation(.easeInOut(duration: 0.2), value: steps)
        }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.85), trigger: orderChangeTick)
        .onAppear {
            refreshLineStats()
        }
        .onChange(of: steps) { _, _ in
            refreshLineStats()
        }
        .onPreferenceChange(RouteOrderReorderSlotHeightKey.self) { h in
            if h > 1 { reorderSlotHeight = h }
        }
    }

    private func reorderSlot() -> CGFloat {
        max(reorderSlotHeight, 44)
    }

    /// Меняется только при смене «целевой щели» — по нему анимируем соседние строки, не каждый кадр `dy`.
    private var reorderShiftAnimationToken: Int {
        guard let s = reorderSession else { return -1 }
        let preview = reorderPreviewIndex(start: s.startIndex, dy: s.dy)
        return s.startIndex * 16 + preview
    }

    /// Целевая позиция по числу полных пройденных слотов (без `rounded`, чтобы не дёргаться на границе половины слота).
    private func reorderPreviewIndex(start: Int, dy: CGFloat) -> Int {
        let slot = reorderSlot()
        guard slot > 0 else { return start }
        let delta = Int((dy / slot).rounded(.towardZero))
        return min(max(start + delta, 0), steps.count - 1)
    }

    private func reorderOffsetY(for step: RouteOrderStep) -> CGFloat {
        guard let session = reorderSession else { return 0 }
        guard let i = steps.firstIndex(of: step) else { return 0 }
        let slot = reorderSlot()
        let preview = reorderPreviewIndex(start: session.startIndex, dy: session.dy)
        if session.step == step {
            return session.dy
        }
        if session.startIndex < preview {
            if i > session.startIndex, i <= preview { return -slot }
        } else if session.startIndex > preview {
            if i >= preview, i < session.startIndex { return slot }
        }
        return 0
    }

    private func reorderingRow(step: RouteOrderStep, sitesCount: Int, ipCount: Int) -> some View {
        let isLifted = reorderSession?.step == step
        return HStack(alignment: .center, spacing: SharXTheme.Spacing.sm) {
            Image(systemName: "line.3.horizontal")
                .font(.body.weight(.semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 28, alignment: .center)
                .accessibilityHidden(true)

            ruleFlowRow(step: step, sitesCount: sitesCount, ipCount: ipCount, showChevron: false)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .offset(y: reorderOffsetY(for: step))
        .animation(
            isLifted ? nil : .spring(response: 0.36, dampingFraction: 0.84),
            value: reorderShiftAnimationToken
        )
        .zIndex(isLifted ? 1 : 0)
        .shadow(color: .black.opacity(isLifted ? 0.12 : 0), radius: isLifted ? 8 : 0, y: isLifted ? 4 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(format: String(localized: "routing.chain.drag_a11y"), step.title))
        .accessibilityHint(String(localized: "routing.chain.reorder_hint"))
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    if reorderSession == nil {
                        guard let start = steps.firstIndex(of: step) else { return }
                        reorderSession = (step, start, value.translation.height)
                    } else if let sess = reorderSession, sess.step == step {
                        reorderSession = (sess.step, sess.startIndex, value.translation.height)
                    }
                }
                .onEnded { value in
                    guard let sess = reorderSession, sess.step == step else {
                        reorderSession = nil
                        return
                    }
                    let preview = reorderPreviewIndex(start: sess.startIndex, dy: value.translation.height)
                    if preview != sess.startIndex {
                        moveStep(from: sess.startIndex, to: preview)
                        orderChangeTick &+= 1
                    }
                    reorderSession = nil
                }
        )
    }

    /// Сдвигает элемент с индекса `from` на позицию `to` (как в массиве до перемещения).
    private func moveStep(from fromIndex: Int, to toIndex: Int) {
        guard steps.indices.contains(fromIndex), steps.indices.contains(toIndex), fromIndex != toIndex else { return }
        var a = steps
        var f = fromIndex
        if f < toIndex {
            while f < toIndex {
                a.swapAt(f, f + 1)
                f += 1
            }
        } else {
            while f > toIndex {
                a.swapAt(f, f - 1)
                f -= 1
            }
        }
        steps = a
    }

    private func ruleFlowRow(step: RouteOrderStep, sitesCount: Int, ipCount: Int, showChevron: Bool) -> some View {
        HStack(spacing: SharXTheme.Spacing.md) {
            Image(systemName: step.symbolName)
                .font(.title3.weight(.semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(chipForeground(step))
                .frame(width: 32, alignment: .center)
            VStack(alignment: .leading, spacing: 4) {
                Text(step.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(String(format: String(localized: "routing.chain.summary"), sitesCount, ipCount))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .sharxPaletteIcon(.secondary)
            }
        }
        .padding(.horizontal, SharXTheme.Spacing.md - 2)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: SharXTheme.Radius.sm, style: .continuous)
                .fill(chipBackground(step))
                .overlay {
                    RoundedRectangle(cornerRadius: SharXTheme.Radius.sm, style: .continuous)
                        .strokeBorder(chipForeground(step).opacity(0.35), lineWidth: 1)
                }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(format: String(localized: "routing.chain.step_a11y"), step.title, sitesCount, ipCount))
    }

    private func refreshLineStats() {
        guard let p = RoutingProfileStore.loadDocument().profiles.first(where: { $0.id == profileId }) else { return }
        var next: [RouteOrderStep: (sites: Int, ip: Int)] = [:]
        for s in RouteOrderStep.allCases {
            let spec = s.dualEditorSpec()
            let sites = spec.sites.get(p).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
            let ip = spec.ip.get(p).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
            next[s] = (sites, ip)
        }
        lineStats = next
    }

    private func chipBackground(_ step: RouteOrderStep) -> Color {
        switch step {
        case .block: SharXTheme.Routing.blockChipBackground(colorScheme: colorScheme)
        case .proxy: SharXTheme.Routing.proxyChipBackground(colorScheme: colorScheme)
        case .direct: SharXTheme.Routing.directChipBackground(colorScheme: colorScheme)
        }
    }

    private func chipForeground(_ step: RouteOrderStep) -> Color {
        switch step {
        case .block: SharXTheme.Routing.blockAccent(colorScheme: colorScheme)
        case .proxy: SharXTheme.Routing.proxyAccent(colorScheme: colorScheme)
        case .direct: SharXTheme.Routing.directAccent(colorScheme: colorScheme)
        }
    }
}

// MARK: - Compact row (импорт, сводки)

struct RouteOrderMiniChainView: View {
    let routeOrder: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let parsed = RouteOrderStep.parsePermutation(routeOrder) {
                HStack(spacing: 6) {
                    ForEach(Array(parsed.enumerated()), id: \.offset) { _, step in
                        HStack(spacing: 4) {
                            Image(systemName: step.symbolName)
                                .font(.caption2.weight(.bold))
                                .symbolRenderingMode(.hierarchical)
                            Text(step.title)
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(miniForeground(step))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background {
                            Capsule()
                                .fill(miniBackground(step))
                        }
                    }
                }
            } else if routeOrder.isEmpty {
                Text("common.em_dash")
                    .foregroundStyle(.tertiary)
            } else {
                Text("routing.chain.custom_order")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func miniForeground(_ step: RouteOrderStep) -> Color {
        switch step {
        case .block: SharXTheme.Routing.blockAccent(colorScheme: colorScheme)
        case .proxy: SharXTheme.Routing.proxyAccent(colorScheme: colorScheme)
        case .direct: SharXTheme.Routing.directAccent(colorScheme: colorScheme)
        }
    }

    private func miniBackground(_ step: RouteOrderStep) -> Color {
        switch step {
        case .block: SharXTheme.Routing.blockChipBackground(colorScheme: colorScheme)
        case .proxy: SharXTheme.Routing.proxyChipBackground(colorScheme: colorScheme)
        case .direct: SharXTheme.Routing.directChipBackground(colorScheme: colorScheme)
        }
    }
}
