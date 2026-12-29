import AppKit
import SwiftUI
import UserNotifications

struct ReminderPreferences: Codable, Equatable {
    var rules: [String: QuotaRule] = [:]
    var quiet = false
    var start = 23 * 60
    var end = 8 * 60

    func isQuiet(at date: Date, calendar: Calendar = .current) -> Bool {
        guard quiet, start != end else { return false }
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        return start < end ? (start..<end).contains(minute) : minute >= start || minute < end
    }

    private static let key = "orbit.quotaReminders.1"
    static func load(_ defaults: UserDefaults?) -> Self {
        guard let bytes = defaults?.data(forKey: key),
              let saved = try? JSONDecoder().decode(Self.self, from: bytes),
              (0..<1440).contains(saved.start), (0..<1440).contains(saved.end) else { return Self() }
        return saved
    }

    func save(to defaults: UserDefaults?) {
        if let bytes = try? JSONEncoder().encode(self) { defaults?.set(bytes, forKey: Self.key) }
    }
}

@MainActor
final class QuotaNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    enum Issue {
        case denied, unavailable, delivery

        func message(in language: OrbitLanguage) -> String {
            switch self {
            case .denied:
                language.text("Allow notifications in System Settings → Notifications → Orbit.",
                              "通知已关闭，请在「系统设置 → 通知 → Orbit」中允许通知。")
            case .unavailable:
                language.text("Couldn’t get notification access. Check your notification settings.",
                              "无法获得通知权限，请检查系统通知设置。")
            case .delivery:
                language.text("Couldn’t send the alert. Check Orbit’s notification permissions.",
                              "发送提醒失败，请检查 Orbit 的系统通知权限。")
            }
        }
    }

    @Published private(set) var issue: Issue?
    private let center: UNUserNotificationCenter?

    init(enabled: Bool) {
        // Standalone checks and --inspect must never contact the notification daemon.
        center = enabled && Bundle.main.bundleURL.pathExtension == "app" ? .current() : nil
        super.init()
        center?.delegate = self
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func check(request: Bool = false) {
        guard let center else { return }
        Task {
            do {
                if request { _ = try await center.requestAuthorization(options: [.alert, .sound]) }
                let denied = await withCheckedContinuation { continuation in
                    center.getNotificationSettings { @Sendable settings in
                        continuation.resume(returning: settings.authorizationStatus == .denied)
                    }
                }
                issue = denied ? .denied : nil
            } catch {
                issue = .unavailable
            }
        }
    }

    func post(_ notice: QuotaNotice) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request) { @Sendable [weak self] error in
            if error != nil {
                Task { @MainActor in self?.issue = .delivery }
            }
        }
    }
}

extension Console {
    // Rollup.rows strips the pool name for display. Use the same selection but
    // retain the original tier for forecasts and keep offline rules editable.
    var insightBudgets: [Budget] {
        ["Codex", "Antigravity", "Grok Build"].compactMap { source in
            guard options.showsQuota(for: source) else { return nil }
            return data.primaryBudget(source) ?? (source == "Codex" ? data.estimate : nil)
                ?? Budget(source: source, tier: nil, limits: [], credits: nil, activity: nil)
        }
    }

    var insightBudget: Budget? {
        let values = insightBudgets
        return values.first { $0.source == insightSource } ?? values.first { !$0.limits.isEmpty } ?? values.first
    }

    func rule(for source: String) -> QuotaRule {
        reminderOptions.rules[source] ?? QuotaRule()
    }

    func setRule(_ value: QuotaRule, for source: String) {
        let old = rule(for: source)
        guard old != value else { return }
        reminderOptions.rules[source] = value
        if value.low && !old.low || value.risk && !old.risk || value.recovery && !old.recovery {
            notifications.check(request: true)
        }
    }

    func recordQuota(_ budget: Budget?, source: String, origin: String, now: Date = Date()) {
        guard let budget, budget.sessionStamp == nil, !budget.limits.isEmpty else {
            quotaHistory.failed(source)
            return
        }
        let visible = options.showsQuota(for: source)
        let messages = quotaHistory.record(budget, origin: origin, rule: visible ? rule(for: source) : QuotaRule(),
                                           quiet: reminderOptions.isQuiet(at: now), now: now, language: options.language)
        if visible {
            for message in messages { notifications.post(message) }
        }
    }

    func menuEstimate(for row: Budget?, now: Date) -> String? {
        guard options.quotaStyle == .forecast, let row, row.sessionStamp == nil,
              let budget = data.primaryBudget(row.source),
              let window = row.menuLimits(.forecast).first, budget.limits.contains(window) else { return nil }
        let estimate = quotaHistory.forecast(budget, window, now: now)
        guard estimate.status == .ready, let seconds = estimate.secondsRemaining,
              seconds.isFinite, seconds > 0 else { return nil }
        if let untilReset = window.renews?.timeIntervalSince(now), untilReset > 0, seconds >= untilReset {
            return options.language.text("Until reset", "至重置")
        }
        guard let minutes = Int(exactly: (seconds / 60).rounded(.up)) else { return nil }
        let prefix = options.language.text("~", "约")
        if minutes >= 1440 { return prefix + "\(minutes / 1440)d" }
        if minutes < 60 { return prefix + "\(max(1, minutes))m" }
        return prefix + "\(minutes / 60)h" + (minutes % 60 == 0 ? "" : "\(minutes % 60)m")
    }
}

struct InsightPicker: View {
    @ObservedObject var monitor: Console

    var body: some View {
        if let current = monitor.insightBudget {
            HStack(spacing: 6) {
                ProviderLogo(name: current.source).frame(width: 17, height: 17)
                Menu {
                    ForEach(monitor.insightBudgets, id: \.source) { item in
                        Button {
                            monitor.insightSource = item.source
                        } label: {
                            if current.source == item.source { Label(item.source, systemImage: "checkmark") }
                            else { Text(item.source) }
                        }
                    }
                } label: {
                    Text(current.source).fontWeight(.medium)
                }.menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
                .accessibilityLabel(monitor.options.language.text("Choose an agent, currently \(current.source)",
                                                                  "选择 Agent，当前为 \(current.source)"))
            }
        }
    }
}

struct ReminderSettings: View {
    @ObservedObject var monitor: Console
    @ObservedObject var notifications: QuotaNotifications
    @State private var preview = false
    private var language: OrbitLanguage { monitor.options.language }

    private func previewMessage(_ rule: QuotaRule) -> String {
        if rule.recovery { return language.text("Quota restored. You can resume work.", "额度已恢复，可以继续使用。") }
        if rule.low { return language.text("\(rule.threshold)% of your quota remains.", "剩余额度已降至 \(rule.threshold)%。") }
        if rule.risk { return language.text("Your quota may run out before it resets.", "预计额度会在重置前耗尽。") }
        return language.text("Turn on a quota alert to preview it.", "请先开启一种额度提醒。")
    }

    private func setting<T>(_ source: String, _ key: WritableKeyPath<QuotaRule, T>) -> Binding<T> {
        Binding(get: { monitor.rule(for: source)[keyPath: key] }, set: { value in
            var rule = monitor.rule(for: source)
            rule[keyPath: key] = value
            monitor.setRule(rule, for: source)
        })
    }

    private func time(_ key: WritableKeyPath<ReminderPreferences, Int>) -> Binding<Date> {
        Binding(get: {
            let minute = monitor.reminderOptions[keyPath: key]
            return Calendar.current.date(from: DateComponents(hour: minute / 60, minute: minute % 60)) ?? Date()
        }, set: { date in
            let calendar = Calendar.current
            monitor.reminderOptions[keyPath: key] = calendar.component(.hour, from: date) * 60
                + calendar.component(.minute, from: date)
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let budget = monitor.insightBudget {
                let source = budget.source
                let rule = monitor.rule(for: source)
                HStack {
                    InsightPicker(monitor: monitor)
                    Spacer()
                    Button(language.text("Preview Alert", "模拟通知")) { preview = true }
                        .buttonStyle(SettingsButtonStyle())
                        .popover(isPresented: $preview, arrowEdge: .bottom) {
                            HStack(spacing: 12) {
                                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(language.text("Orbit · Sample Alert", "Orbit · 示例通知"))
                                        .foregroundStyle(.secondary).font(.caption)
                                    Text(source).fontWeight(.semibold)
                                    Text(previewMessage(rule))
                                }
                            }.padding(16)
                        }
                }
                SettingsGroup {
                    let low = language.text("Low quota", "额度不足")
                    let risk = language.text("Early depletion", "预计提前耗尽")
                    let recovery = language.text("Quota restored", "额度恢复")
                    SettingsRow(title: low, detail: language.text("When any quota reaches this threshold",
                                                                 "任一周期降至阈值时提醒")) {
                        Picker(language.text("Low quota threshold", "剩余额度阈值"), selection: setting(source, \.threshold)) {
                            ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0)%").tag($0) }
                        }.labelsHidden().frame(width: 74).disabled(!rule.low)
                        SettingsSwitch(low, isOn: setting(source, \.low))
                    }
                    SettingsDivider()
                    SettingsRow(title: risk, detail: language.text(
                        "When two forecasts in a row show you’ll run out before reset",
                        "连续两次预测会在重置前耗尽时提醒")) {
                        SettingsSwitch(risk, isOn: setting(source, \.risk))
                    }
                    SettingsDivider()
                    SettingsRow(title: recovery, detail: language.text(
                        "When a live check confirms all quota windows are available again",
                        "耗尽后，实时查询确认各周期均可用时提醒")) {
                        SettingsSwitch(recovery, isOn: setting(source, \.recovery))
                    }
                }
            } else {
                Button(language.text("Show quotas in Agent Quotas", "在「Agent 额度」开启额度显示")) { monitor.settingsPage = .agents }
                    .buttonStyle(SettingsButtonStyle())
            }
            HStack {
                Text(language.text("All agents", "所有 Agent")).fontWeight(.medium)
                Spacer()
                Text(language.text("Local time", "本地时间")).foregroundStyle(.secondary).font(.system(size: 11.5))
            }
            SettingsGroup {
                let quiet = language.text("Quiet hours", "免打扰")
                SettingsRow(title: quiet, detail: language.text("Pause alerts and check again afterward",
                                                               "期间暂停通知，结束后复查")) {
                    if monitor.reminderOptions.quiet {
                        DatePicker(language.text("Start time", "开始时间"), selection: time(\.start), displayedComponents: .hourAndMinute)
                            .labelsHidden().fixedSize()
                        Text(language.text("to", "至")).foregroundStyle(.secondary)
                        DatePicker(language.text("End time", "结束时间"), selection: time(\.end), displayedComponents: .hourAndMinute)
                            .labelsHidden().fixedSize()
                    }
                    SettingsSwitch(quiet, isOn: $monitor.reminderOptions.quiet)
                }
            }
            if monitor.reminderOptions.quiet && monitor.reminderOptions.start == monitor.reminderOptions.end {
                Text(language.text("Quiet hours need different start and end times.", "起止时间相同，免打扰不生效。"))
                    .foregroundStyle(.orange)
            }
            if let issue = notifications.issue {
                Text(issue.message(in: language)).foregroundStyle(.orange)
            }
            Text(language.text(
                "Each alert is sent once per quota window. Alerts pause while waiting for live data or when you hide an agent’s quota.",
                "同一周期的同类提醒只发一次。仅有快照或等待刷新时不会通知。隐藏额度会暂停该 Agent 的提醒。"))
                .font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { notifications.check() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            notifications.check()
        }
    }
}
