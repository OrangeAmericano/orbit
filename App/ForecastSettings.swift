import SwiftUI

struct ForecastSettings: View {
    @ObservedObject var monitor: Console
    let now: Date
    @ObservedObject private var notifications: QuotaNotifications
    @State private var minutes = 300
    @Environment(\.colorScheme) private var scheme
    private var language: OrbitLanguage { monitor.options.language }

    init(monitor: Console, now: Date) {
        self.monitor = monitor
        self.now = now
        self.notifications = monitor.notifications
    }

    private var jade: Color {
        scheme == .dark ? Color(red: 0.31, green: 0.89, blue: 0.73)
                        : Color(red: 0.01, green: 0.53, blue: 0.41)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let budget = monitor.insightBudget {
                if let limit = budget.limits.first(where: { $0.minutes == minutes })
                    ?? budget.menuLimits(.percent).first {
                    details(budget, limit, monitor.quotaHistory.forecast(budget, limit, now: now))
                } else {
                    SettingsGroup {
                        header(budget, selected: minutes)
                        SettingsDivider()
                        SettingsRow(title: language.text("Quota unavailable", "暂无可用额度"), detail: language.text(
                            "Check that you’re signed in to \(budget.source) and it reports remaining quota.",
                            "请确认 \(budget.source) 已登录并提供剩余额度。")) {
                            Button(monitor.refreshing ? language.text("Refreshing…", "刷新中…") :
                                    language.text("Refresh Quota", "刷新额度")) { monitor.refresh() }
                                .buttonStyle(SettingsButtonStyle()).disabled(monitor.refreshing)
                        }
                    }
                    footer(nil)
                }
            } else {
                SettingsGroup {
                    SettingsRow(title: language.text("No visible quotas", "没有可显示的额度"),
                                detail: language.text("Show an agent’s quota to see its forecast.", "开启 Agent 额度后可查看续航。")) {
                        Button(language.text("Agent Quotas", "Agent 额度")) { monitor.settingsPage = .agents }
                            .buttonStyle(SettingsButtonStyle())
                    }
                }
            }
        }
        .onChange(of: monitor.insightBudget?.source) { minutes = 300 }
        .onAppear { notifications.check() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            notifications.check()
        }
    }

    private func header(_ budget: Budget, selected: Int) -> some View {
        let windows = Array(Set(budget.limits.map(\.minutes))).sorted()
        return HStack {
            InsightPicker(monitor: monitor)
            Spacer()
            if windows.count > 1 {
                SettingsSegments(title: language.text("Quota window", "额度周期"),
                                 selection: Binding(get: { selected }, set: { minutes = $0 }),
                                 values: windows, label: windowTitle)
            } else if let window = windows.first {
                Text(windowTitle(window)).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 15).frame(height: 51)
    }

    private func windowTitle(_ minutes: Int) -> String {
        if minutes.isMultiple(of: 1440) {
            let days = minutes / 1440
            return language.text(days == 1 ? "1 day" : "\(days) days", "\(days) 天")
        }
        if minutes.isMultiple(of: 60) {
            let hours = minutes / 60
            return language.text(hours == 1 ? "1 hour" : "\(hours) hours", "\(hours) 小时")
        }
        return language.text("\(minutes) min", "\(minutes) 分钟")
    }

    @ViewBuilder private func details(_ budget: Budget, _ limit: Allowance, _ forecast: QuotaForecast) -> some View {
        let reset = limit.renews.map { stamp($0, relativeTo: now) } ?? language.text("Unknown", "未知")
        let stale = forecast.status == .stale || forecast.status == .awaitingReset
        let summary = message(budget, limit, forecast)
        let recovery = monitor.rule(for: budget.source).recovery
        SettingsGroup {
            header(budget, selected: limit.minutes)
            SettingsDivider()
            VStack(spacing: 16) {
                HStack(spacing: 20) {
                    metric(language.text("Estimated time left", "本周期预计可用"), summary.duration)
                    Divider()
                    metric(stale ? language.text("Last known quota", "上次剩余额度") : language.text("Quota left", "剩余额度"),
                           "\(limit.percent)%", tint: stale ? .secondary : jade)
                    Divider()
                    metric(language.text("Resets at", "重置时间"), reset)
                }.frame(height: 50)
                if forecast.points.count > 1 {
                    ForecastPlot(forecast: forecast, reset: limit.renews, now: now, tint: jade)
                } else {
                    VStack(spacing: 9) {
                        Image(systemName: "chart.xyaxis.line").font(.system(size: 26, weight: .light))
                        Text(stale ? language.text("Waiting for live quota data", "等待实时额度") :
                                language.text("Collecting quota history", "正在积累额度记录"))
                    }
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).frame(height: 166)
                    .background(.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 9))
                }
            }.padding(15)
        }
        SettingsGroup {
            HStack(spacing: 11) {
                Image(systemName: forecast.risk ? "exclamationmark.triangle" : "info.circle")
                    .font(.system(size: 16)).foregroundStyle(forecast.risk ? Color.orange : .secondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary.title)
                    Text(summary.detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
                }.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button {
                    var rule = monitor.rule(for: budget.source)
                    rule.recovery.toggle()
                    monitor.setRule(rule, for: budget.source)
                } label: {
                    Label(recovery ? language.text("Recovery alert on", "已开恢复提醒") :
                            language.text("Alert when restored", "恢复时提醒我"), systemImage: recovery ? "checkmark" : "bell")
                        .fixedSize()
                }.buttonStyle(SettingsButtonStyle())
                    .accessibilityValue(recovery ? language.text("On", "开启") : language.text("Off", "关闭"))
            }.padding(.horizontal, 15).padding(.vertical, 13)
        }
        footer(budget.sessionStamp ?? forecast.updatedAt)
        if recovery, let issue = notifications.issue {
            Text(issue.message(in: language)).font(.system(size: 11.5)).foregroundStyle(.orange)
        }
    }

    private func metric(_ title: String, _ value: String, tint: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11.5)).foregroundStyle(.secondary)
            Text(value).font(.system(size: value.count > 7 ? 19 : 23, weight: .semibold))
                .foregroundStyle(tint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func footer(_ updatedAt: Date?) -> some View {
        HStack(spacing: 14) {
            if let updatedAt {
                let time = stamp(updatedAt, relativeTo: now)
                Text(language.text("Updated \(time) · Forecast varies with usage", "\(time) 更新 · 预测随用量变化"))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(language.text("Quota Alerts", "额度提醒")) { monitor.settingsPage = .reminders }
            Button { monitor.settingsPage = .timeline } label: {
                HStack(spacing: 4) {
                    Text(language.text("Activity Timeline", "查看活动时间轴"))
                    Image(systemName: "chevron.right").font(.system(size: 10))
                }
            }
        }.font(.system(size: 11.5)).buttonStyle(.plain)
    }

    private func message(_ budget: Budget, _ limit: Allowance, _ forecast: QuotaForecast)
        -> (duration: String, title: String, detail: String) {
        switch forecast.status {
        case .stale:
            let title = budget.sessionStamp == nil ? language.text("Live quota unavailable", "实时额度暂不可用") :
                language.text("Showing a session snapshot", "当前为会话快照")
            return (language.text("Paused", "暂停预测"), title,
                    language.text("The forecast will resume when live data returns.", "恢复实时查询后再估算续航。"))
        case .awaitingReset:
            return (language.text("Pending", "等待刷新"), language.text("Reset time reached", "已到重置时间"),
                    language.text("The next live check will confirm whether your quota has reset.", "下一次实时查询将确认额度是否恢复。"))
        case .depleted:
            return (language.text("Used up", "已耗尽"), language.text("No quota left in this window", "本周期额度已用完"),
                    language.text("Turn on alerts to know when all quota windows are available again.",
                                  "开启恢复提醒后，所有周期均可用时会收到通知。"))
        case .sampling:
            return (language.text("Sampling", "采样中"), language.text("More usage data needed", "还没有足够的消耗记录"),
                    language.text("A forecast will appear once Orbit measures changes in your quota.", "连续采集到额度变化后再估算续航。"))
        case .ready:
            guard let seconds = forecast.secondsRemaining, seconds > 0 else {
                return (language.text("Pending", "等待刷新"), language.text("Quota may have run out", "已到预计耗尽时间"),
                        language.text("The next live check will confirm how much remains.", "实际剩余额度以下一次查询为准。"))
            }
            let end = stamp(now.addingTimeInterval(seconds), relativeTo: now)
            let remaining = language.duration(seconds)
            guard let reset = limit.renews else {
                return (remaining, language.text("Likely to run out at \(end)", "预计 \(end) 耗尽"),
                        language.text("Reset time unknown. Estimate based on recent usage.", "尚未获得重置时间，仅按近期用量估算。"))
            }
            let span = reset.timeIntervalSince(now)
            if forecast.risk, span > 0 {
                let decrease = max(1, Int((100 * (span - seconds) / span).rounded()))
                let early = language.duration(span - seconds)
                return (remaining, language.text("Likely to run out at \(end), \(early) before reset",
                                                 "预计 \(end) 耗尽，比重置早 \(early)"),
                        language.text("Use about \(decrease)% less to make your quota last until reset.",
                                      "将消耗速度降低约 \(decrease)%，预计可用至重置。"))
            }
            let other = budget.limits.first { other in
                guard other.minutes != limit.minutes else { return false }
                let value = monitor.quotaHistory.forecast(budget, other, now: now)
                return value.risk || value.status == .depleted
            }
            let hint = other.map {
                language.text("Your \($0.label) quota may limit usage sooner.", "请同时留意 \(windowTitle($0.minutes)) 额度，可能限制使用。")
            } ?? language.text("Based on recent usage in the selected window.", "仅按所选周期的近期用量估算。")
            return (language.text("Until reset", "可用至重置"),
                    language.text("At this rate, your quota should last until reset", "按当前速度，本周期重置前仍有余量"), hint)
        }
    }
}

private extension OrbitLanguage {
    func duration(_ seconds: TimeInterval) -> String {
        let m = max(1, Int(ceil(seconds / 60)))
        if m >= 1440 {
            let h = m / 60 % 24
            return text("\(m / 1440)d", "\(m / 1440) 天") + (h == 0 ? "" : text(" \(h)h", " \(h) 小时"))
        }
        if m < 60 { return text("\(m)m", "\(m) 分钟") }
        return text("\(m / 60)h", "\(m / 60) 小时") + (m % 60 == 0 ? "" : text(" \(m % 60)m", " \(m % 60) 分"))
    }
}

private func stamp(_ date: Date, relativeTo now: Date) -> String {
    let calendar = Calendar.current
    let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
    let day = calendar.isDate(date, inSameDayAs: now) ? "" : "\(parts.month ?? 0)/\(parts.day ?? 0) "
    return day + String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
}

private struct ForecastPlot: View {
    let forecast: QuotaForecast
    let reset: Date?
    let now: Date
    let tint: Color
    @State private var hover: CGFloat?
    @Environment(\.orbitLanguage) private var language
    private var actualLabel: String { language.text("Actual", "实测") }
    private var forecastLabel: String { language.text("Forecast", "预测") }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 13) {
                legend(actualLabel, tint, dashed: false)
                if forecast.status == .ready { legend(forecastLabel, forecast.risk ? .orange : tint, dashed: true) }
                Spacer()
                if let span = forecast.interval, let rate = forecast.ratePerHour {
                    let drop = Int((rate * span / 3600).rounded())
                    let elapsed = language.duration(span)
                    Text(language.text("Down \(drop) percentage points in \(elapsed)", "近 \(elapsed) 消耗 \(drop) 个百分点"))
                        .foregroundStyle(.secondary)
                }
            }.font(.system(size: 11.5))
            Canvas { canvas, size in
                draw(&canvas, size)
            }
            .frame(height: 177).contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hover = point.x
                case .ended: hover = nil
                }
            }
            .accessibilityLabel(language.text("Remaining quota over time", "剩余额度曲线"))
        }
    }

    private func legend(_ title: String, _ color: Color, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            Path { p in
                p.move(to: CGPoint(x: 0, y: 2))
                p.addLine(to: CGPoint(x: 16, y: 2))
            }.stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 2] : [])).frame(width: 16, height: 4)
            Text(title).foregroundStyle(.secondary)
        }
    }

    private func draw(_ canvas: inout GraphicsContext, _ size: CGSize) {
        let points = forecast.points
        guard let first = points.first, let last = points.last, first.date < last.date else { return }
        let plot = CGRect(x: 36, y: 16, width: max(1, size.width - 70), height: size.height - 44)
        let observed = last.date.timeIntervalSince(first.date)
        // Keep at least a quarter of the chart for observations, even on a monthly plan.
        let projected = forecast.secondsRemaining.map { now.addingTimeInterval($0) }
        let end = min(reset ?? projected ?? last.date, last.date.addingTimeInterval(3 * observed))
        let span = forecast.status == .ready ? max(observed, end.timeIntervalSince(first.date)) : observed
        let projection = forecast.risk ? Color.orange : tint
        func x(_ date: Date) -> CGFloat { plot.minX + plot.width * date.timeIntervalSince(first.date) / span }
        func y(_ value: Int) -> CGFloat { plot.maxY - plot.height * CGFloat(value) / 100 }
        func line(_ from: CGPoint, _ to: CGPoint, _ color: Color, _ width: CGFloat = 1, dash: [CGFloat] = []) {
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)
            canvas.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, dash: dash))
        }
        func label(_ title: String, _ x: CGFloat, _ y: CGFloat, _ color: Color = .secondary,
                   anchor: UnitPoint = .center) {
            let text = Text(title).font(.system(size: 10.5)).monospacedDigit().foregroundColor(color)
            canvas.draw(text, at: CGPoint(x: x, y: y), anchor: anchor)
        }
        func marker(_ point: CGPoint, _ color: Color) {
            let dot = CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7)
            canvas.fill(Path(ellipseIn: dot.insetBy(dx: -4, dy: -4)), with: .color(color.opacity(0.17)))
            canvas.fill(Path(ellipseIn: dot), with: .color(color))
        }
        for percent in stride(from: 0, through: 100, by: 25) {
            let height = y(percent)
            label("\(percent)%", plot.minX - 6, height, anchor: .trailing)
            line(CGPoint(x: plot.minX, y: height), CGPoint(x: plot.maxX, y: height), .primary.opacity(0.09))
        }
        let steps = min(5, max(1, Int(span / 60)))
        for tick in 0...steps {
            let date = first.date.addingTimeInterval(span * Double(tick) / Double(steps))
            if tick == 0 && span < 60 { continue }
            label(stamp(date, relativeTo: now), x(date), plot.maxY + 17)
        }
        let actual = points.map { CGPoint(x: x($0.date), y: y($0.percent)) }
        let latest = CGPoint(x: x(last.date), y: y(last.percent))
        var data = Path()
        data.addLines(actual)
        var fill = data
        fill.addLine(to: CGPoint(x: latest.x, y: plot.maxY))
        fill.addLine(to: CGPoint(x: plot.minX, y: plot.maxY))
        fill.closeSubpath()
        canvas.fill(fill, with: .linearGradient(Gradient(colors: [tint.opacity(0.26), tint.opacity(0.015)]),
                                               startPoint: CGPoint(x: 0, y: plot.minY), endPoint: CGPoint(x: 0, y: plot.maxY)))
        canvas.stroke(data, with: .color(tint), style: StrokeStyle(lineWidth: 2.3, lineJoin: .round))

        func predicted(_ date: Date) -> Int {
            let drop = date.timeIntervalSince(last.date) / 3600 * (forecast.ratePerHour ?? 0)
            return max(0, last.percent - Int(drop.rounded()))
        }
        if let projected, span > observed {
            let date = min(end, projected)
            let final = CGPoint(x: x(date), y: y(predicted(date)))
            if projected < end {
                let gap = CGRect(x: final.x, y: plot.minY, width: max(0, plot.maxX - final.x), height: plot.height)
                canvas.fill(Path(gap), with: .color(projection.opacity(0.08)))
                line(CGPoint(x: final.x, y: plot.minY), final, projection.opacity(0.45), dash: [3, 4])
                label(stamp(projected, relativeTo: now), final.x, plot.minY - 8, projection)
            }
            line(latest, final, projection, 2, dash: [5, 4])
            line(CGPoint(x: latest.x, y: plot.minY), CGPoint(x: latest.x, y: plot.maxY), tint.opacity(0.5), dash: [3, 4])
            marker(final, projection)
        }
        marker(latest, tint)
        guard let hover, (plot.minX...plot.maxX).contains(hover) else {
            label("\(last.percent)%", latest.x + 7, latest.y - 9, tint, anchor: .leading)
            return
        }
        let at = first.date.addingTimeInterval((hover - plot.minX) / plot.width * span)
        let future = at > last.date
        let sample = points.min { abs($0.date.timeIntervalSince(at)) < abs($1.date.timeIntervalSince(at)) } ?? last
        let value = future ? predicted(at) : sample.percent
        let date = future ? at : sample.date
        let point = CGPoint(x: x(date), y: y(value))
        let color = future ? projection : tint
        line(CGPoint(x: point.x, y: plot.minY), CGPoint(x: point.x, y: plot.maxY), .secondary)
        marker(point, color)
        let caption = "\(stamp(date, relativeTo: now)) · \(future ? forecastLabel : actualLabel) \(value)%"
        let width: CGFloat = language == .english ? 178 : 150
        let bubble = CGRect(x: min(max(point.x - width / 2, plot.minX), plot.maxX - width),
                            y: point.y < plot.midY ? plot.maxY - 28 : plot.minY + 3, width: width, height: 25)
        canvas.fill(Path(roundedRect: bubble, cornerRadius: 7), with: .color(.black.opacity(0.86)))
        label(caption, bubble.midX, bubble.midY, .white)
    }
}
