import SwiftUI
import AppKit

struct Panel: View {
    @ObservedObject var monitor: Console
    @Environment(\.colorScheme) private var systemScheme
    private var overrideScheme: ColorScheme? {
        switch monitor.options.tone {
        case .day: return .light
        case .night: return .dark
        case .device: return nil
        }
    }
    private var scheme: ColorScheme { overrideScheme ?? systemScheme }
    var previewDate: Date? = nil
    var openSettings: (SettingsPage) -> Void = { _ in }
    private var now: Date { previewDate ?? Date() }

    private var jade: Color {
        scheme == .dark ? Color(red: 0.31, green: 0.89, blue: 0.73)
                        : Color(red: 0.01, green: 0.55, blue: 0.42)
    }
    private var info: Rollup { monitor.data }
    private var language: OrbitLanguage { monitor.options.language }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                if monitor.listingAgents {
                    symbolButton("chevron.left", language.text("Back", "返回")) { monitor.listingAgents = false }
                    Text(language.text("Agent Activity", "Agent 活动")).font(.system(size: 16, weight: .semibold))
                    Spacer()
                    symbolButton("chart.bar.xaxis", language.text("Activity Timeline", "活动时间轴")) { openSettings(.timeline) }
                    symbolButton("gearshape", language.text("Agent Quotas", "Agent 额度设置")) { openSettings(.agents) }
                } else {
                    Text("Orbit").font(.system(size: 16, weight: .semibold))
                    Spacer()
                    symbolButton("arrow.clockwise", language.text("Refresh quotas", "刷新额度")) { monitor.refresh() }
                        .disabled(monitor.refreshing)
                    symbolButton("gearshape", language.text("Open Settings", "打开设置")) { openSettings(.menu) }
                }
            }.frame(height: 46)
            Divider().opacity(0.48)
            if monitor.listingAgents {
                agentList
            } else {
                mainBody
            }
            Divider().opacity(0.48)
            HStack(spacing: 6) {
                if monitor.versionCheck.stage != nil || monitor.versionCheck.available != nil {
                    UpdateControls(monitor: monitor)
                } else if monitor.listingAgents {
                    Text(language.text("\(Agents.keys.count) agents", "\(Agents.keys.count) 个 Agent"))
                } else if monitor.writeFailed {
                    Text(language.text("Widget update failed", "无法更新小组件")).foregroundStyle(.orange)
                } else if monitor.refreshing {
                    ProgressView().controlSize(.mini)
                    Text(language.text("Refreshing quotas…", "正在更新额度…"))
                } else if let timestamp = info.lastAttempt {
                    Image(systemName: info.issues.isEmpty ? "clock" : "exclamationmark.circle")
                    Text(info.issues.isEmpty ? language.text("Updated", "更新于") : language.text("Last attempt", "最近尝试"))
                    Text(timestamp, format: .dateTime.hour().minute().second()).monospacedDigit()
                } else {
                    Text(language.text("Waiting for an update", "等待更新"))
                }
                Spacer()
                Button(language.text("Quit", "退出")) { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .disabled(monitor.versionCheck.stage != nil && !monitor.versionCheck.canCancel)
                    .accessibilityHint(language.text("Quit Orbit", "退出 Orbit"))
            }
            .font(.system(size: 11.5)).foregroundStyle(.secondary)
            .frame(height: 35)
        }
        .padding(.horizontal, 18)
        .frame(width: 406)
        .background(scheme == .dark ? Color(red: 0.113, green: 0.126, blue: 0.147)
                                    : Color(red: 0.985, green: 0.987, blue: 0.99))
        .environment(\.colorScheme, scheme)
        .environment(\.orbitLanguage, language)
        .environment(\.locale, language.locale)
        .preferredColorScheme(overrideScheme)
        .font(.system(size: 13))
        .lineLimit(1)
        .tint(.primary)
    }

    private func symbolButton(_ name: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 14.5, weight: .medium))
                .frame(width: 24, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(title)
    }

    private var historyHint: String {
        guard !info.sources.isEmpty else {
            return language.text("All recorded models by local date", "按本地日期统计全部已记录的模型")
        }
        let sources = info.sources.map(Agents.name).joined(separator: language.text(", ", "、"))
        let suffix = info.grokSnapshotModels == nil ? "" : language.text(
            ". Includes estimates from Grok Build context.", "。含 Grok Build 上下文估算。")
        return language.text("Today's sources · ", "今日来源 · ") + sources + suffix
    }

    private var mainBody: some View {
        VStack(spacing: 0) {
            Button { monitor.listingAgents = true } label: {
                HStack(spacing: 7) {
                    Text(info.work.sources).fontWeight(.semibold)
                    if !info.work.clients.isEmpty && info.work.sources == "Codex" {
                        Text(info.work.clients.joined(separator: " · ")).foregroundStyle(.secondary)
                    } else if let time = info.work.recentActivity, info.work.lamp == .clear {
                        Text(time, style: .relative).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Circle().fill(info.work.lamp.readable).frame(width: 7, height: 7)
                    Text(info.work.englishText).fontWeight(.medium).fixedSize()
                    Image(systemName: "chevron.right").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                .frame(height: 42).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.text("View all agents", "查看全部 Agent"))
            .accessibilityValue(info.work.description(in: language))
            TokenHistory(values: info.samples(at: now), time: now, tint: .blue, estimated: info.grokSnapshotModels != nil)
                .accessibilityHint(historyHint)
                .padding(.horizontal, 13).padding(.vertical, 12)
                .background(jade.opacity(scheme == .dark ? 0.075 : 0.055),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            if !monitor.rows.isEmpty {
                HStack {
                    Text(language.text("Remaining quota", "剩余额度")).fontWeight(.semibold)
                    Spacer()
                    Button(language.text("Forecast", "额度续航")) { openSettings(.forecast) }.buttonStyle(.plain)
                    Button(language.text("Alerts", "提醒")) { openSettings(.reminders) }.buttonStyle(.plain)
                    Spacer()
                    Text(language.text("Resets", "可重置"))
                        .accessibilityHint(language.text("Manual resets left. A dash means the count is unavailable.",
                                                         "剩余手动重置次数，— 表示未提供"))
                }.font(.system(size: 12)).foregroundStyle(.secondary)
                    .padding(.top, 14).padding(.bottom, 3)
                ForEach(monitor.rows, id: \.source) { row in limits(row) }
            }
            if !monitor.balanceProviders.isEmpty {
                HStack {
                    Text(language.text("Balances", "厂商余额")).fontWeight(.semibold)
                    Spacer()
                    Button(language.text("Manage", "管理")) { openSettings(.balances) }.buttonStyle(.plain)
                }.font(.system(size: 12)).foregroundStyle(.secondary)
                    .padding(.top, 13).padding(.bottom, 3)
                if monitor.balanceProviders.count > 2 {
                    ScrollView { balanceRows }.frame(height: 72)
                } else {
                    balanceRows
                }
            }
        }.padding(.bottom, 7)
    }

    private var balanceRows: some View {
        VStack(spacing: 0) {
            ForEach(monitor.balanceProviders) { provider in
                let state = monitor.balance(for: provider)
                Button { openSettings(.balances) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "wallet.bifold").frame(width: 18)
                        Text(provider.name).fontWeight(.medium).truncationMode(.middle)
                        Spacer(minLength: 6)
                        Text(state.display(in: language)).monospacedDigit().fontWeight(.semibold)
                            .foregroundStyle(state.error == nil ? Color.primary : Color.orange)
                            .layoutPriority(1)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.frame(height: 36).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private var agentList: some View {
        let signals = info.work.signals
        let budgets = monitor.rows
        let keys = info.work.orderedKeys
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("Agent").frame(maxWidth: .infinity, alignment: .leading)
                Text(language.text("Status", "状态")).frame(width: 44, alignment: .leading)
                Text(language.text("Tokens today", "今日 Token")).minimumScaleFactor(0.9)
                    .frame(width: 68, alignment: .trailing)
                Text(language.text("Quota left", "剩余额度")).frame(width: 65, alignment: .trailing)
                Text(language.text("Show", "显示")).frame(width: 31)
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .frame(height: 29)
            ForEach(keys, id: \.self) { key in
                let name = Agents.name(key)
                let quota = budgets.first(where: { $0.source == name })
                let signal = signals[key]
                let wait = (signal?.pending ?? 0) > 0
                let run = (signal?.active ?? 0) > 0
                let seen = signal?.latest != nil
                let estimated = key == "grok" && info.grokSnapshotModels != nil
                HStack(spacing: 6) {
                    HStack(spacing: 8) {
                        ProviderLogo(name: name).frame(width: 16, height: 16)
                        Text(name).font(.system(size: 12.5, weight: .medium)).minimumScaleFactor(0.9)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 4) {
                        Circle().fill(wait ? Lamp.pending.readable : run ? Lamp.working.readable
                            : seen ? Lamp.clear.readable : Color.secondary.opacity(0.25))
                            .frame(width: 5.5, height: 5.5)
                        Text(wait ? "Wait" : run ? "Run" : seen ? "Idle" : "—")
                            .foregroundStyle(wait || run ? Color.primary : Color.secondary)
                    }
                    .frame(width: 44, alignment: .leading)
                    Text(info.perClient[key].map { count in
                        let short = count.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))
                            .locale(language.locale))
                        return (estimated ? "≈" : "") + short
                    } ?? "—")
                        .frame(width: 68, alignment: .trailing)
                        .foregroundStyle(info.perClient[key] == nil ? Color.secondary : Color.primary)
                        .detailOnClick(tokenDetail(info.perClient[key], estimated: estimated))
                    Group {
                        if monitor.options.showsQuota(for: key) {
                            agentAllowance(key, quota)
                        } else {
                            Color.clear.accessibilityHidden(true)
                        }
                    }.frame(width: 65, alignment: .trailing)
                    AgentQuotaToggle(monitor: monitor, key: key, compact: true).frame(width: 31)
                }
                .frame(height: 31)
                .font(.system(size: 11.5)).monospacedDigit()
                .accessibilityHint(signal?.latest.map { language.text("Last active ", "最近活动  ") + stamp($0) }
                                   ?? language.text("No sessions detected", "尚未观测到会话"))
            }
        }
        .padding(.bottom, 8)
    }

    private func tokenDetail(_ count: Int?, estimated: Bool) -> String {
        guard let count else { return language.text("No token data today", "今天没有可用的 Token 记录") }
        let amount = count.formatted(.number.locale(language.locale))
        let label = language.text(count == 1 ? " token" : " tokens", " Token")
        guard estimated else { return amount + label }
        return amount + label + language.text(
            ", estimated from recent session context. Usage per turn is unavailable.",
            "，按最近会话上下文估算，无法还原逐轮用量。")
    }

    private func stamp(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(language.locale))
    }

    @ViewBuilder private func agentAllowance(_ key: String, _ quota: Budget?) -> some View {
        if let quota, !quota.limits.isEmpty {
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(Array(quota.limits.prefix(2).enumerated()), id: \.offset) { _, limit in
                    Text("\(limit.label)  \(limit.percent)%").font(.system(size: 10.5, weight: .medium))
                }
            }
        } else if key == "grok", quota != nil {
            let label: String = if info.grokQuerying { language.text("Loading…", "读取中…") }
                else if info.grokNotice == CursorUsage.Issue.login.rawValue { language.text("Sign in to CLI", "请登录 CLI") }
                else if info.grokNotice == GrokAllowance.Issue.subscription.rawValue { language.text("SuperGrok only", "需 SuperGrok") }
                else { language.text("No data", "暂无额度") }
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary).minimumScaleFactor(0.8)
                .accessibilityHint(monitor.grokMessage(in: language)
                    ?? language.text("Checking Grok Build plan quota", "正在查询 Grok Build 套餐额度"))
        } else {
            Text("—").foregroundStyle(.secondary)
        }
    }

    private func limits(_ row: Budget) -> some View {
        return HStack(spacing: 10) {
            HStack(spacing: 7) {
                ProviderLogo(name: row.source)
                    .frame(width: 18, height: 18)
                    .foregroundStyle(.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.source).font(.system(size: 13, weight: .semibold))
                    if let captured = row.sessionStamp {
                        Text(language.text("As of ", "快照 ") + captured.formatted(.dateTime.hour().minute().locale(language.locale)))
                            .font(.system(size: 10.5)).foregroundStyle(.secondary)
                            .accessibilityHint(language.text("Live quota unavailable. Showing the latest session snapshot.",
                                                             "实时额度尚未返回，显示最近的会话额度快照"))
                    }
                }
            }
            .frame(width: 115, alignment: .leading)
            if row.limits.isEmpty {
                let note = switch row.source {
                case "Grok Build": info.grokQuerying ? language.text("Loading…", "读取中…") : monitor.grokMessage(in: language)
                default: monitor.diagnostic(for: row.source, in: language)
                }
                Text(note ?? (monitor.refreshing ? language.text("Loading…", "读取中…") : language.text("No quota data", "暂无额度")))
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .detailOnClick(note ?? "")
            } else {
                HStack(spacing: 13) {
                    ForEach(Array(row.limits.enumerated()), id: \.offset) { _, item in
                        let color = item.percent <= 10 ? Color.orange : (row.source == "Antigravity" ? Color.blue : Color.teal)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 3) {
                                Text(item.label).font(.caption).foregroundStyle(.secondary)
                                Spacer(minLength: 2)
                                Text("\(item.percent)%").fontWeight(.semibold)
                            }
                            GeometryReader { context in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.secondary.opacity(0.15))
                                    Capsule().fill(color).frame(width: context.size.width * CGFloat(item.percent) / 100)
                                }
                            }.frame(height: 4)
                            if let date = item.renews {
                                Text(untilRenewal(date))
                                    .font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                        }
                        .detailOnClick(item.renews.map { date in
                            let time = stamp(date)
                            return language.text("Resets \(time)", "\(time) 重置")
                        } ?? language.text("Reset time unknown", "重置时间未知"))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            Text(row.credits.map { language.text("\($0)", "\($0) 次") } ?? "—")
                .fontWeight(.medium)
                .frame(width: 43, alignment: .trailing)
                .accessibilityHint(row.credits == nil
                    ? language.text("Reset count unavailable from the CLI", "该 CLI 未提供可重置次数")
                    : language.text("Resets left", "剩余可重置次数"))
        }
        .monospacedDigit().minimumScaleFactor(0.83)
        .frame(height: 59)
        .contentShape(Rectangle())
    }

    private func untilRenewal(_ date: Date) -> String {
        let m = Int(ceil(date.timeIntervalSince(now) / 60))
        if m <= 0 { return language.text("Awaiting data", "等待刷新") }
        let duration: String
        if m >= 1440 { duration = "\(m / 1440)d \((m / 60) % 24)h" }
        else { duration = m < 60 ? "\(m)m" : "\(m / 60)h \(m % 60)m" }
        return language.text("Resets in \(duration)", "\(duration) 后重置")
    }

}

struct UpdateControls: View {
    @ObservedObject var monitor: Console
    @Environment(\.orbitLanguage) private var language
    private var jade: Color { .primary }

    var body: some View {
        HStack(spacing: 6) {
            if let stage = monitor.versionCheck.stage {
                updateProgress(stage)
            } else {
                updateLink
            }
        }.minimumScaleFactor(0.85)
    }

    @ViewBuilder private var updateLink: some View {
        let check = monitor.versionCheck
        if let release = check.available {
            let error = check.updateError(in: language)
            if let error {
                Label(language.text("Update failed", "更新失败"), systemImage: "info.circle")
                    .foregroundStyle(.orange).detailOnClick(error)
            }
            Button {
                if release.url.isFileURL { NSWorkspace.shared.activateFileViewerSelecting([release.url]) }
                else if check.hasInstaller { monitor.installUpdate(release) }
                else { NSWorkspace.shared.open(release.url) }
            } label: {
                HStack(spacing: 4) {
                    if release.url.isFileURL { Image(systemName: "folder") }
                    else { Image(systemName: check.hasInstaller ? "arrow.down.circle.fill" : "arrow.up.right.square") }
                    Text(check.actionTitle(in: language))
                }
            }
            .buttonStyle(.plain).fontWeight(.medium).foregroundStyle(jade)
            .disabled(check.checking)
            .accessibilityHint(check.details(in: language))
            if check.hasInstaller {
                if error == nil {
                    Button { NSWorkspace.shared.open(release.url) } label: {
                        Image(systemName: "doc.text").frame(width: 24, height: 24)
                    }.buttonStyle(.plain).accessibilityLabel(language.text("View release notes on GitHub", "查看 GitHub 发布说明"))
                } else {
                    Button(language.text("Download ↗", "手动下载 ↗")) { NSWorkspace.shared.open(release.url) }
                        .buttonStyle(.plain).accessibilityHint(language.text("Open release on GitHub", "打开 GitHub 发布页"))
                }
            }
        }
    }

    @ViewBuilder private func updateProgress(_ stage: OrbitUpdate.Stage) -> some View {
        switch stage {
        case .downloading(let percent):
            Text(language.text("Downloading ", "正在下载 ") + (monitor.versionCheck.available?.version ?? ""))
            ProgressView(value: Double(percent), total: 100)
                .progressViewStyle(.linear).tint(jade).frame(width: 80)
            Text("\(percent)%").monospacedDigit().frame(width: 34, alignment: .trailing)
            Button(language.text("Cancel", "取消")) { monitor.cancelUpdate() }
                .buttonStyle(.plain).foregroundStyle(jade).accessibilityHint(language.text("Cancel download", "取消下载"))
        case .preparing, .restarting:
            ProgressView().controlSize(.mini)
            Text(stage == .preparing ? language.text("Preparing to install…", "正在准备安装…")
                                     : language.text("Restarting Orbit…", "正在重启 Orbit…"))
        }
    }
}

// Keep precise values available on demand without raising tooltips as the pointer moves.
private struct ClickDetail: ViewModifier {
    let detail: String
    @State private var open = false

    func body(content: Content) -> some View {
        if detail.isEmpty {
            content
        } else {
            Button { open = true } label: { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityHint(detail)
                .popover(isPresented: $open) {
                    Text(detail).font(.callout).lineLimit(nil)
                        .frame(maxWidth: 250, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                }
        }
    }
}

private extension View {
    func detailOnClick(_ text: String) -> some View { modifier(ClickDetail(detail: text)) }
}

private struct TokenHistory: View {
    let values: [Int?]
    let time: Date
    let tint: Color
    let estimated: Bool
    @Environment(\.orbitLanguage) private var language
    @State private var cursor: Int?

    var body: some View {
        let index = cursor ?? 6
        let count = values[index]
        return VStack(spacing: 7) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(index == 6 ? language.text("Tokens today", "今日 Token")
                                    : language.text("Tokens on \(label(index))", "\(label(index))  Token"))
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                    Text(count.map { (index == 6 && estimated ? "≈" : "") + $0.formatted(.number.locale(language.locale)) } ?? "—")
                        .font(.system(size: 26, weight: .bold, design: .default))
                        .monospacedDigit().minimumScaleFactor(0.7)
                }
                Spacer()
                Text(language.text("All models · Last 7 days", "全部模型 · 近 7 天")).font(.caption).foregroundStyle(.secondary)
            }
            GeometryReader { proxy in
                let width = proxy.size.width
                let maxValue = max(1, values.compactMap { $0 }.max() ?? 0)
                let gap = (width - 28) / 6
                Canvas { canvas, size in
                    var line = Path()
                    var markers = Path()
                    var previous: CGPoint?
                    for i in values.indices {
                        guard let v = values[i] else { continue }
                        let x = CGFloat(i) * gap + 14
                        let y = 5 + (1 - CGFloat(v) / CGFloat(maxValue)) * (size.height - 10)
                        let point = CGPoint(x: x, y: y)
                        if let prev = previous {
                            let dx = (point.x - prev.x) * 0.44
                            line.addCurve(to: point, control1: CGPoint(x: prev.x + dx, y: prev.y),
                                          control2: CGPoint(x: x - dx, y: y))
                        } else { line.move(to: point) }
                        if index == i || (previous == nil && (i == 6 || values[i+1] == nil)) {
                            let r: CGFloat = index == i ? 3.5 : 2
                            markers.addEllipse(in: CGRect(x: x-r, y: y-r, width: r*2, height: r*2))
                        }
                        previous = point
                    }
                    canvas.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    canvas.fill(markers, with: .color(tint))
                }
                .overlay {
                    if values.allSatisfy({ $0 == nil }) {
                        Text(language.text("No usage recorded", "暂无用量记录")).foregroundStyle(.secondary).font(.caption)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let p): cursor = min(6, max(0, Int(((p.x - 14) / max(1, gap)).rounded())))
                    case .ended: cursor = nil
                    }
                }
            }.frame(height: 47)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    Text(i == 6 ? language.text("Today", "今天") : label(i))
                        .frame(width: 32)
                        .foregroundStyle(i == index ? Color.primary : .secondary)
                }
            }.font(.system(size: 10.5)).monospacedDigit()
        }
    }

    private func label(_ i: Int) -> String {
        let day = Calendar.current.date(byAdding: .day, value: i - 6, to: time) ?? time
        let parts = Calendar.current.dateComponents([.month, .day], from: day)
        return "\(parts.month ?? 0)/\(parts.day ?? 0)"
    }
}
