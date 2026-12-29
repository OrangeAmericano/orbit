import Foundation

@main
struct QuotaHistoryChecks {
    static let start = Date(timeIntervalSince1970: 1_800_000_000)
    static let on = QuotaRule(low: true, threshold: 10, risk: true, recovery: true)

    static func minute(_ value: Int) -> Date { start.addingTimeInterval(Double(value) * 60) }

    static func sample(_ remaining: Int, reset: Int? = 420, weekly: Int? = nil, tier: String? = nil,
                       snapshot: Bool = false, duration: Int = 300) -> Budget {
        var limits = [Allowance(minutes: duration, percent: remaining, renews: reset.map(minute))]
        if let weekly { limits.append(Allowance(minutes: 10080, percent: weekly, renews: minute(10080))) }
        return Budget(source: "Codex", tier: tier, limits: limits, credits: nil, activity: nil,
                      sessionStamp: snapshot ? start : nil)
    }

    static func trajectory() {
        var history = QuotaHistory()
        for t in 0...300 {
            let remaining = t <= 240 ? 100 - t * 28 / 240 : 72 - (t - 240) / 2
            let budget = sample(remaining, weekly: 80)
            let notices = history.record(budget, origin: "codex", rule: QuotaRule(), quiet: false, now: minute(t))
            precondition(notices.isEmpty)
        }
        let budget = sample(42, weekly: 80)
        let limit = budget.limits[0]
        let result = history.forecast(budget, limit, now: minute(300))
        precondition(result.status == .ready && result.risk)
        precondition(result.interval == 3600 && result.ratePerHour == 30)
        precondition(result.secondsRemaining == 84 * 60)
        precondition(result.points.count == 301 && result.updatedAt == minute(300))
        precondition(history.forecast(budget, limit, now: minute(301)).secondsRemaining == 83 * 60)
        precondition(history.forecast(budget, budget.limits[1], now: minute(300)).status == .sampling)
        precondition(history.forecast(budget, limit, now: minute(311)).status == .stale)
        precondition(history.forecast(budget, limit, now: minute(420)).status == .awaitingReset)
        history.failed("Codex")
        precondition(history.forecast(budget, limit, now: minute(301)).status == .stale)
        history.record(budget, origin: "codex", rule: on, quiet: false, now: minute(312))
        precondition(history.forecast(budget, limit, now: minute(312)).points.count == 1)
        for t in 313...640 {
            history.record(sample(42, reset: 720), origin: "codex", rule: on, quiet: false, now: minute(t))
        }
        let next = sample(42, reset: 720)
        let plateau = history.forecast(next, next.limits[0], now: minute(640))
        precondition(plateau.status == .sampling && plateau.points.first?.date == minute(340))
    }

    static func weekly() {
        var history = QuotaHistory()
        for t in stride(from: 0, through: 1500, by: 5) {
            history.record(sample(90 - t / 120, reset: 1800, duration: 10080), origin: "codex",
                           rule: on, quiet: true, now: minute(t))
        }
        let budget = sample(78, reset: 1800, duration: 10080)
        let result = history.forecast(budget, budget.limits[0], now: minute(1500))
        precondition(result.updatedAt == minute(1500) && result.points.first?.date == minute(60))
        precondition(result.interval == 86400 && result.ratePerHour == 0.5)
        precondition(result.status == .ready && !result.risk && result.secondsRemaining == 156 * 3600)
    }

    static func warnings() {
        for language in OrbitLanguage.allCases {
            var localized = QuotaHistory()
            let notice = localized.record(sample(5), origin: "codex", rule: on, quiet: false,
                                          now: minute(0), language: language).first
            precondition(notice?.title == language.text("Codex is low on quota", "Codex 额度不足"))
        }
        var history = QuotaHistory()
        func feed(_ t: Int, _ remaining: Int, quiet: Bool = false, reset: Int? = 420) -> [QuotaNotice.Kind] {
            history.record(sample(remaining, reset: reset), origin: "codex", rule: on, quiet: quiet, now: minute(t)).map(\.kind)
        }
        for t in 0...5 { precondition(feed(t, 80 - t).isEmpty) }
        history.failed("Codex")
        precondition(feed(6, 74).isEmpty)
        precondition(feed(7, 73) == [.risk])
        precondition(feed(8, 72).isEmpty)
        precondition(feed(9, 10, quiet: true).isEmpty)
        precondition(feed(10, 9) == [.low])
        precondition(feed(11, 8).isEmpty)
        precondition(feed(12, 0).isEmpty)
        let empty = sample(0)
        precondition(history.forecast(empty, empty.limits[0], now: minute(12)).status == .depleted)
        precondition(feed(13, 40, quiet: true).isEmpty)
        precondition(feed(14, 39) == [.recovery])
        precondition(feed(15, 0).isEmpty && feed(16, 45).isEmpty)
        precondition(feed(17, 10, reset: 520) == [.low])
        precondition(feed(18, 0, reset: 520).isEmpty)
        precondition(feed(19, 80, reset: 820) == [.recovery])
        precondition(feed(20, 5, quiet: true, reset: 920).isEmpty)
        precondition(feed(21, 70, reset: 930).isEmpty)
        for t in 22...30 { precondition(feed(t, 80 - t, reset: nil).isEmpty) }
        let unknown = sample(50, reset: nil)
        let result = history.forecast(unknown, unknown.limits[0], now: minute(30))
        precondition(result.status == .ready && !result.risk)
    }

    static func recovery() {
        var history = QuotaHistory()
        let rule = QuotaRule(recovery: true)
        func feed(_ t: Int, _ budget: Budget, origin: String = "codex", quiet: Bool = false) -> [QuotaNotice.Kind] {
            history.record(budget, origin: origin, rule: rule, quiet: quiet, now: minute(t)).map(\.kind)
        }
        precondition(feed(0, sample(0, weekly: 0)).isEmpty)
        precondition(feed(1, sample(90)).isEmpty)
        precondition(feed(2, sample(90, weekly: 0)).isEmpty)
        precondition(feed(3, sample(95, weekly: 92, snapshot: true)).isEmpty)
        precondition(feed(4, sample(95, reset: 4, weekly: 92)).isEmpty)
        precondition(feed(5, sample(95, weekly: 92), quiet: true).isEmpty)
        precondition(feed(6, sample(95, weekly: 92)) == [.recovery])
        precondition(feed(7, sample(94, weekly: 90)).isEmpty)
        precondition(feed(8, sample(0, tier: "Gemini")).isEmpty)
        precondition(feed(9, sample(70, tier: "Other")).isEmpty)
        precondition(feed(10, sample(0), origin: "grok").isEmpty)
        precondition(feed(11, sample(80), origin: "cursor").isEmpty)
        precondition(feed(12, sample(0, reset: 13, duration: 31 * 1440), origin: "monthly").isEmpty)
        precondition(feed(14, sample(90, reset: 45000, duration: 28 * 1440), origin: "monthly") == [.recovery])
    }

    static func persistence() {
        let suite = "Orbit.QuotaHistoryChecks.\(UUID())"
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        var history = QuotaHistory(preferences: store)
        let budget = sample(5)
        let first = history.record(budget, origin: "codex", rule: on, quiet: false, now: start)
        precondition(first.map(\.kind) == [.low])
        history = QuotaHistory(preferences: store)
        precondition(history.forecast(budget, budget.limits[0], now: start).status == .stale)
        let duplicate = history.record(budget, origin: "codex", rule: on, quiet: false, now: minute(1))
        precondition(duplicate.isEmpty)
        precondition(history.forecast(budget, budget.limits[0], now: minute(1)).points.count == 2)
        history.record(sample(0), origin: "codex", rule: on, quiet: false, now: minute(2))
        history = QuotaHistory(preferences: store)
        let restored = history.record(sample(100, reset: 600), origin: "codex", rule: on, quiet: false, now: minute(3))
        precondition(restored.map(\.kind) == [.recovery])
    }

    static func main() {
        trajectory()
        weekly()
        warnings()
        recovery()
        persistence()
        print("PASS  quota forecast, live samples, independent windows, quiet hours, deduplication and recovery")
    }
}
