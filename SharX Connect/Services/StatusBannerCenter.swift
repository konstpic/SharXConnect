import Foundation
import Observation

/// Поочерёдная очередь «всплывающих» баннеров вверху главного экрана.
///
/// Правила:
/// - Баннеры показываются по одному. Элементы добавляются в конец очереди и
///   перетекают друг в друга автоматически.
/// - У каждого элемента есть `minDuration` — минимальный показ до перехода к
///   следующему; это не даёт серии коротких ивентов (refresh подписки → импорт
///   роутинга → загрузка geo) мелькнуть за доли секунды.
/// - Ошибки **прерывают** очередь: текущий/будущие info/success-элементы
///   стираются, пользователь видит только ошибку и успевает её прочитать.
/// - Элемент с `progress = true` не дожидается `minDuration`: он «живёт»,
///   пока не пришёл следующий элемент с тем же `groupKey` (типично —
///   «Обновление подписки…» → «Подписка обновлена»).
@Observable
@MainActor
final class StatusBannerCenter {
    static let shared = StatusBannerCenter()

    struct Item: Identifiable, Equatable {
        enum Style: Equatable {
            case info
            case progress
            case success
            case error
        }

        let id: UUID
        let groupKey: String?
        let style: Style
        let message: String
        let minDuration: TimeInterval

        init(
            id: UUID = UUID(),
            groupKey: String? = nil,
            style: Style,
            message: String,
            minDuration: TimeInterval
        ) {
            self.id = id
            self.groupKey = groupKey
            self.style = style
            self.message = message
            self.minDuration = minDuration
        }

        var isProgress: Bool { style == .progress }
    }

    private(set) var current: Item?
    private var queue: [Item] = []
    private var advanceTask: Task<Void, Never>?
    private var shownAt: Date?

    private init() {}

    func enqueue(_ item: Item) {
        // Progress-ивент с тем же groupKey — сменяет «прогресс» на финал
        // напрямую, без ожидания minDuration у текущего прогресс-элемента.
        if let current, current.isProgress, let gk = item.groupKey, current.groupKey == gk {
            advanceTask?.cancel()
            show(item)
            return
        }

        // Сразу после ошибки копим очередь только если ошибка уже отошла.
        if current?.style == .error {
            // Ошибка «дотикает» свои 5 секунд, и она же вызовет advance — тогда
            // новые info/success элементы покажутся в обычном порядке.
            queue.append(item)
            return
        }

        queue.append(item)
        if current == nil {
            advance()
        }
    }

    /// Моментально показать ошибку, выкинув всё остальное из очереди. Ошибка
    /// держится `duration` и сама завершается.
    func showError(_ message: String, duration: TimeInterval = 5) {
        queue.removeAll()
        advanceTask?.cancel()
        let item = Item(style: .error, message: message, minDuration: duration)
        show(item)
    }

    /// Вызывается из UI, если пользователь тапнул по баннеру («закрыть»).
    func dismissCurrent() {
        advanceTask?.cancel()
        advance()
    }

    func clearAll() {
        queue.removeAll()
        advanceTask?.cancel()
        current = nil
        shownAt = nil
    }

    // MARK: - Private

    private func show(_ item: Item) {
        current = item
        shownAt = Date()
        advanceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(item.minDuration * 1_000_000_000))
            if Task.isCancelled { return }
            self?.advance()
        }
    }

    private func advance() {
        guard !queue.isEmpty else {
            current = nil
            shownAt = nil
            return
        }
        let next = queue.removeFirst()
        show(next)
    }
}
