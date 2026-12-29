import Foundation

struct QuotaRule: Codable, Equatable, Sendable {
    var low = false
    var threshold = 10
    var risk = false
    var recovery = false
}

struct QuotaNotice: Equatable, Sendable {
    enum Kind: String, Sendable { case low, risk, recovery }
    let kind: Kind
    let source: String
    let title: String
    let body: String
}

struct QuotaForecast: Equatable, Sendable {
    enum Status: Sendable { case sampling, ready, depleted, stale, awaitingReset }
    struct Point: Codable, Equatable, Sendable {
        let date: Date
        let percent: Int
    }

    var status: Status
    var points: [Point] = []
    var updatedAt: Date? { points.last?.date }
    var secondsRemaining: TimeInterval?
    var ratePerHour: Double?
    var interval: TimeInterval?
    var risk = false
}

/// Uses only successful allowance probes. A widget refresh or a session
/// estimate must never count as a fresh sample or confirm a recovery.
struct QuotaHistory {
    private static let key = "orbit.quota.history.1"
    private let preferences: UserDefaults?
    private var providers: [String: Provider]
    // Never trust a persisted reading until a new probe has completed.
    private var live: [String: Date] = [:]

    // Successive monthly billing periods can have different day counts.
    private func slot(_ limit: Allowance) -> Int {
        (28 * 1440 ... 31 * 1440).contains(limit.minutes) ? -1 : limit.minutes
    }

    private struct Provider: Codable {
        let origin: String
        let tier: String?
        var windows: [Int: Window] = [:]
        var awaitingRecovery = Set<Int>()
    }

    private struct Window: Codable {
        let renews: Date?
        var points: [QuotaForecast.Point] = []
        var sentLow = false
        var sentRisk = false
        var sentRecovery = false
        var previousRisk = false

        mutating func sample(_ limit: Allowance, at now: Date) {
            let short = limit.minutes <= 1440
            if let last = points.last, last.percent < limit.percent || now.timeIntervalSince(last.date) > 600 {
                // Keep the cycle's notification flags across sleep or a partial refill.
                points.removeAll()
                previousRisk = false
            }
            // Keep the full 5h curve and at most 24h for longer windows.
            let horizon: TimeInterval = short ? 5 * 3600 : 24 * 3600
            let spacing: TimeInterval = short ? 60 : 300
            points.removeAll { now.timeIntervalSince($0.date) > horizon }
            // Preserve the first point and a moving endpoint during manual refreshes.
            if points.count >= 2 && now.timeIntervalSince(points[points.count - 2].date) < spacing {
                points.removeLast()
            }
            points.append(.init(date: now, percent: limit.percent))
        }

        func forecast(_ limit: Allowance, now: Date) -> QuotaForecast {
            var result = QuotaForecast(status: .sampling, points: points)
            guard let last = points.last else { return result }
            if limit.percent == 0 {
                result.status = .depleted
                result.secondsRemaining = 0
                return result
            }
            let short = limit.minutes <= 1440
            let span: TimeInterval = short ? 3600 : 86400
            let recent = points.drop { last.date.timeIntervalSince($0.date) > span }
            guard recent.count >= 3, let first = recent.first else { return result }
            let elapsed = last.date.timeIntervalSince(first.date)
            let drop = first.percent - last.percent
            guard elapsed >= (short ? 300 : 1800), drop >= 2 else { return result }
            let seconds = Double(last.percent) * elapsed / Double(drop)
            let exhaustion = last.date.addingTimeInterval(seconds)
            result.status = .ready
            result.ratePerHour = Double(drop) * 3600 / elapsed
            result.interval = elapsed
            result.secondsRemaining = max(0, exhaustion.timeIntervalSince(now))
            result.risk = renews.map { exhaustion < $0 } ?? false
            return result
        }
    }

    init(preferences: UserDefaults? = nil) {
        self.preferences = preferences
        providers = preferences?.data(forKey: Self.key).flatMap {
            try? JSONDecoder().decode([String: Provider].self, from: $0)
        } ?? [:]
    }

    mutating func failed(_ source: String) {
        live[source] = nil
    }

    func forecast(_ budget: Budget, _ limit: Allowance, now: Date = Date()) -> QuotaForecast {
        if let reset = limit.renews, reset <= now { return .init(status: .awaitingReset) }
        guard budget.sessionStamp == nil, let updated = live[budget.source],
              let provider = providers[budget.source], budget.tier == nil || provider.tier == budget.tier,
              let window = provider.windows[slot(limit)], window.renews == limit.renews,
              let last = window.points.last, last.date == updated, last.percent == limit.percent,
              (0...600).contains(now.timeIntervalSince(last.date)) else { return .init(status: .stale) }
        return window.forecast(limit, now: now)
    }

    @discardableResult
    mutating func record(_ budget: Budget, origin: String, rule: QuotaRule, quiet: Bool,
                         now: Date = Date(), language: OrbitLanguage = .english) -> [QuotaNotice] {
        let source = budget.source
        let limits = budget.limits
        let ids = Set(limits.map(slot))
        guard budget.sessionStamp == nil, !limits.isEmpty, ids.count == limits.count,
              limits.allSatisfy({ $0.minutes > 0 && (0...100).contains($0.percent) && ($0.renews ?? .distantFuture) > now })
        else { failed(source); return [] }

        var provider = providers[source] ?? Provider(origin: origin, tier: budget.tier)
        if provider.origin != origin || provider.tier != budget.tier {
            provider = Provider(origin: origin, tier: budget.tier)
        }
        let last = provider.windows.values.compactMap { $0.points.last?.date }.max()
        if let last, now <= last { return [] }
        let previousLive = live[source]
        live[source] = now
        var notices = [QuotaNotice]()
        provider.windows = provider.windows.filter { id, value in
            ids.contains(id) || now.timeIntervalSince(value.points.last?.date ?? .distantPast) <= 86400
        }
        // Losing one of two Codex windows is not evidence that the agent recovered.
        if limits.contains(where: { $0.percent == 0 }) {
            provider.awaitingRecovery.formUnion(ids)
            provider.awaitingRecovery.formUnion(provider.windows.keys)
        }
        for limit in limits {
            var window = provider.windows[slot(limit)] ?? Window(renews: limit.renews)
            let old = window.points.last
            if window.renews != limit.renews || (limit.renews == nil && limit.percent > (old?.percent ?? 100)) {
                window = Window(renews: limit.renews)
            }
            if previousLive != old?.date { window.previousRisk = false }
            window.sample(limit, at: now)
            if rule.low && !quiet && !window.sentLow && limit.percent <= rule.threshold {
                notices.append(.init(kind: .low, source: source,
                    title: language.text("\(source) is low on quota", "\(source) 额度不足"),
                    body: language.text("\(limit.percent)% of your \(limit.label) quota remains.",
                                        "\(limit.label) 额度剩余 \(limit.percent)%。")))
                window.sentLow = true
            }
            let risk = rule.risk && !window.sentRisk && window.forecast(limit, now: now).risk
            if risk && window.previousRisk && !quiet {
                notices.append(.init(kind: .risk, source: source,
                    title: language.text("\(source) quota may run out early", "\(source) 额度可能提前耗尽"),
                    body: language.text("At this rate, your \(limit.label) quota may run out before it resets.",
                                        "按近期用量，\(limit.label) 额度预计会在重置前耗尽。")))
                window.sentRisk = true
            }
            window.previousRisk = risk
            provider.windows[slot(limit)] = window
        }
        if !provider.awaitingRecovery.isEmpty && provider.awaitingRecovery.isSubset(of: ids)
            && limits.allSatisfy({ $0.percent > 0 }) && (!quiet || !rule.recovery) {
            if rule.recovery && provider.windows.values.contains(where: { !$0.sentRecovery }) {
                notices.append(.init(kind: .recovery, source: source,
                    title: language.text("\(source) quota restored", "\(source) 额度已恢复"),
                    body: language.text("All quota windows are available again. You can resume work.",
                                        "各周期额度均可用，可以继续工作。")))
                for id in ids { provider.windows[id]?.sentRecovery = true }
            }
            provider.awaitingRecovery.removeAll()
        }
        providers[source] = provider
        if let preferences, let data = try? JSONEncoder().encode(providers) {
            preferences.set(data, forKey: Self.key)
        }
        return notices
    }
}
