import AppKit
import SwiftUI

enum SettingsPage: CaseIterable {
    case menu, general, agents, forecast, timeline, reminders, balances

    func title(in language: OrbitLanguage) -> String {
        switch self {
        case .menu: language.text("Menu Bar", "菜单栏")
        case .general: language.text("General", "通用")
        case .agents: language.text("Agent Quotas", "Agent 额度")
        case .forecast: language.text("Quota Forecast", "额度续航")
        case .timeline: language.text("Activity Timeline", "活动时间轴")
        case .reminders: language.text("Quota Alerts", "额度提醒")
        case .balances: language.text("Balances", "厂商余额")
        }
    }

    var symbol: String {
        switch self {
        case .menu: "menubar.rectangle"
        case .agents: "gauge.with.dots.needle.50percent"
        case .balances: "wallet.bifold"
        case .general: "slider.horizontal.3"
        case .forecast: "waveform.path.ecg"
        case .timeline: "chart.bar.xaxis"
        case .reminders: "bell"
        }
    }
}

struct OrbitSettings: View {
    static let size = NSSize(width: 816, height: 598)
    @ObservedObject var monitor: Console
    var previewDate: Date?
    @Environment(\.colorScheme) private var systemScheme

    private var language: OrbitLanguage { monitor.options.language }

    private var scheme: ColorScheme {
        switch monitor.options.tone {
        case .day: .light
        case .night: .dark
        case .device: systemScheme
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(.primary.opacity(0.095)).frame(width: 1)
            VStack(spacing: 0) {
                header
                ScrollView {
                    Group {
                        switch monitor.settingsPage {
                        case .menu: menu
                        case .agents: agents
                        case .balances: BalanceSettings(monitor: monitor)
                        case .general: general
                        case .forecast:
                            TimelineView(.periodic(from: .now, by: 30)) { _ in
                                ForecastSettings(monitor: monitor, now: previewDate ?? Date())
                            }
                        case .timeline:
                            TimelineView(.periodic(from: .now, by: 5)) { _ in
                                TimelineSettings(monitor: monitor, now: previewDate ?? Date())
                            }
                        case .reminders: ReminderSettings(monitor: monitor, notifications: monitor.notifications)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24).padding(.top, 5).padding(.bottom, 22)
                }.id(monitor.settingsPage)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(scheme.settingsCanvas)
        .font(.system(size: 13))
        .tint(.primary)
        .environment(\.colorScheme, scheme)
        .environment(\.orbitLanguage, language)
        .environment(\.locale, language.locale)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                // The leading edge belongs to the native window controls.
                Spacer()
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 24, height: 24)
                Text("Orbit").font(.system(size: 15, weight: .semibold))
            }
            .padding(.trailing, 8).frame(height: 52)
            navigation(language.text("App", "应用"), pages: [.menu, .general])
            navigation(language.text("Usage", "用量"), pages: [.agents, .forecast, .timeline, .reminders, .balances]).padding(.top, 20)
            Spacer()
            SettingsDivider()
            HStack {
                Text("Orbit \(VersionCheck.installed)")
                Spacer()
                if monitor.versionCheck.available != nil {
                    Button(language.text("Update", "有新版本")) { monitor.settingsPage = .general }.buttonStyle(.plain)
                }
            }
            .foregroundStyle(.secondary).font(.system(size: 11.5))
            .padding(.horizontal, 9).frame(height: 42)
        }
        .padding(.horizontal, 10).frame(width: 180)
    }

    private func navigation(_ title: String, pages: [SettingsPage]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                .padding(.leading, 10).frame(height: 25)
            ForEach(pages, id: \.self) { page in
                let selected = monitor.settingsPage == page
                Button { monitor.settingsPage = page } label: {
                    HStack(spacing: 9) {
                        Image(systemName: page.symbol).font(.system(size: 13)).frame(width: 16)
                        Text(page.title(in: language)).lineLimit(1).minimumScaleFactor(0.95)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fontWeight(selected ? .medium : .regular)
                    .foregroundStyle(.primary.opacity(selected ? 1 : 0.79))
                    .padding(.horizontal, 10).frame(height: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(NavigationStyle(selected: selected))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private struct NavigationStyle: ButtonStyle {
        let selected: Bool
        @State private var hovered = false

        func makeBody(configuration: Configuration) -> some View {
            let opacity = configuration.isPressed ? 0.10 : selected ? 0.07 : hovered ? 0.04 : 0
            configuration.label
                .background(.primary.opacity(opacity), in: RoundedRectangle(cornerRadius: 7))
                .onHover { hovered = $0 }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(language.text("Settings", "设置")).foregroundStyle(.secondary)
            Text("/").foregroundStyle(.tertiary)
            Text(monitor.settingsPage.title(in: language)).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
            Spacer()
            if monitor.settingsPage == .menu { preview }
        }
        .font(.system(size: 13.5))
        .padding(.horizontal, 24).frame(height: 52)
    }

    private var preview: some View {
        let options = monitor.options
        let work = monitor.data.work
        let budget = monitor.rows.first(where: { !$0.limits.isEmpty })
        let now = previewDate ?? Date()
        let estimate = monitor.menuEstimate(for: budget, now: now)
        return HStack(spacing: 10) {
            Text(language.text("Preview", "预览")).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
            Image(nsImage: CompactItem.image(options: options, work: work, budget: budget, now: now, estimate: estimate))
                .renderingMode(.template).foregroundStyle(.primary)
                .overlay(alignment: .leading) {
                    if options.showBadge {
                        AnimatedIcon(face: options.face, lamp: work.lamp, playing: false, sampled: work.sampled)
                    }
                }
                .padding(.vertical, 5).padding(.horizontal, 10)
                .background(scheme.settingsSurface, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.09)))
                .accessibilityLabel(options.menuCaption(work: work, budget: budget, now: now, estimate: estimate))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func option(_ title: String, _ binding: Binding<Bool>, detail: String? = nil, enabled: Bool = true) -> some View {
        SettingsRow(title: title, detail: detail) {
            SettingsSwitch(title, isOn: binding)
        }.disabled(!enabled)
    }

    private var menu: some View {
        let options = monitor.options
        let required = language.text("Keep at least one item visible.", "至少保留一项菜单栏内容")
        let format = language.text("Quota Format", "额度格式")
        let interval = language.text("Rotation Interval", "轮播间隔")
        return VStack(spacing: 16) {
            SettingsGroup {
                option(language.text("Status Icon", "状态图标"), $monitor.options.showBadge,
                       detail: options.canHideBadge ? nil : required, enabled: options.canHideBadge)
                SettingsDivider()
                option(language.text("Status Text", "状态文字"), $monitor.options.showStatus,
                       detail: options.canHideStatus ? language.text("Show Run, Wait, or Idle.", "显示 Run、Wait 或 Idle") : required, enabled: options.canHideStatus)
                SettingsDivider()
                option(language.text("Remaining Quota", "剩余额度"), $monitor.options.showQuota,
                       detail: options.canHideQuota ? language.text("Choose which agents to show in Agent Quotas.", "在「Agent 额度」中选择要轮播的 Agent") : required,
                       enabled: options.canHideQuota)
                SettingsDivider()
                option(language.text("Provider Logo", "厂商 Logo"), $monitor.options.showLogo, enabled: options.showQuota)
                SettingsDivider()
                SettingsRow(title: format, detail: formatDetail) {
                    SettingsSegments(title: format, selection: $monitor.options.quotaStyle,
                                     values: QuotaStyle.allCases) { style in
                        switch style {
                        case .percent: language.text("Percent", "仅百分比")
                        case .period: language.text("Period", "周期和百分比")
                        case .countdown: language.text("Countdown", "倒计时和百分比")
                        case .forecast: language.text("Forecast", "续航和百分比")
                        }
                    }
                }.disabled(!options.showQuota)
                SettingsDivider()
                SettingsRow(title: interval) {
                    SettingsSegments(title: interval, selection: $monitor.options.seconds,
                                     values: Options.periods) { language.text("\($0)s", "\($0) 秒") }
                }.disabled(!options.showQuota)
            }
            IconPicker(selection: $monitor.options.face, live: monitor.data.work.lamp,
                       sampled: monitor.data.work.sampled, lowPower: options.lowPower)
        }
    }

    private var formatDetail: String {
        switch monitor.options.quotaStyle {
        case .percent: language.text("Prefer the 5-hour quota.", "优先显示 5 小时额度")
        case .period: language.text("Quota period, e.g. 5h 68%", "显示额度周期，例如 5h 68%")
        case .countdown: language.text("Time to reset, e.g. 2h 68%", "显示距离重置的时间，例如 2h 68%")
        case .forecast: language.text("Time left, e.g. 42% · ~1h24m", "例如 42% · 约1h24m")
        }
    }

    private var agents: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(language.text("Hide quotas in the menu bar, panel, and widget. Status and usage stay visible.", "关闭后，菜单栏、面板和小组件会隐藏对应额度，仍显示状态和用量。"))
                .font(.system(size: 12)).foregroundStyle(.secondary)
            SettingsGroup {
                ForEach(Agents.keys, id: \.self) { key in
                    if key != Agents.keys.first { SettingsDivider() }
                    HStack(spacing: 10) {
                        ProviderLogo(name: Agents.name(key)).frame(width: 17, height: 17)
                        Text(Agents.name(key))
                        Spacer()
                        AgentQuotaToggle(monitor: monitor, key: key)
                    }.padding(.horizontal, 15).frame(height: 43)
                }
            }
        }
    }

    private var general: some View {
        let check = monitor.versionCheck
        let appearance = language.text("Appearance", "外观")
        return VStack(spacing: 16) {
            SettingsGroup {
                let languageTitle = language.text("Language", "语言")
                SettingsRow(title: languageTitle) {
                    SettingsSegments(title: languageTitle, selection: $monitor.options.language,
                                     values: OrbitLanguage.allCases) { $0.name }
                }
                SettingsDivider()
                SettingsRow(title: appearance, detail: language.text("Applies to the panel and settings.", "应用于面板和设置窗口")) {
                    SettingsSegments(title: appearance, selection: $monitor.options.tone, values: Tone.allCases) { $0.title(in: language) }
                }
                SettingsDivider()
                option(language.text("Low Power Mode", "低能耗模式"), $monitor.options.lowPower,
                       detail: language.text("Slow icon animations, skip quota transitions, and refresh widget totals less often.", "放慢图标动画，额度直接切换，减少小组件统计刷新"))
            }
            SettingsGroup {
                option(language.text("Check for Updates Automatically", "自动检查更新"), $monitor.options.automaticUpdates,
                       detail: language.text("Check every 6 hours and show available updates.", "每 6 小时检查一次，有新版本时提示"))
                SettingsDivider()
                SettingsRow(title: "Orbit \(VersionCheck.installed) (\(VersionCheck.build))",
                            detail: check.available == nil ? check.summary(in: language) : nil) {
                    Button(check.checking ? language.text("Checking…", "检查中…") : language.text("Check for Updates", "检查更新")) { monitor.checkVersion() }
                        .buttonStyle(SettingsButtonStyle())
                        .disabled(check.checking || check.stage != nil).accessibilityHint(check.details(in: language))
                }
                if check.available != nil || check.stage != nil {
                    SettingsDivider()
                    UpdateControls(monitor: monitor)
                        .frame(maxWidth: .infinity, alignment: .trailing).frame(height: 51)
                        .padding(.horizontal, 15)
                }
            }
        }
    }
}

// Preview motion never writes a selection or changes the live menu bar status.
struct IconPreview {
    private(set) var face: Face?
    private(set) var lamp: Lamp = .working

    func active(visible: Bool, reduceMotion: Bool) -> Face? {
        visible && !reduceMotion ? face : nil
    }

    mutating func hover(_ target: Face, inside: Bool) {
        if inside {
            face = target
            lamp = .working
        } else if face == target {
            face = nil
        }
    }

    mutating func advance() {
        lamp = switch lamp {
        case .working: .pending
        case .pending: .clear
        case .clear: .working
        }
    }
}

private struct IconPicker: View {
    @Binding var selection: Face
    let live: Lamp
    let sampled: Bool
    let lowPower: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.orbitLanguage) private var language
    @State private var preview = IconPreview()

    private var active: Face? { preview.active(visible: true, reduceMotion: reduceMotion) }

    var body: some View {
        SettingsGroup {
            HStack {
                Text(language.text("Icon Style", "图标样式"))
                Spacer()
                if reduceMotion {
                    Text(language.text("Reduce Motion is on", "已减弱动态效果")).font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 15).frame(height: 39)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 4) {
                ForEach(Face.allCases, id: \.self) { face in
                    let chosen = selection == face
                    let playing = active == face
                    Button { selection = face } label: {
                        VStack(spacing: 5) {
                            AnimatedIcon(face: face, lamp: playing ? preview.lamp : live,
                                         playing: playing, height: 21, sampled: playing || sampled, lowPower: lowPower)
                            Text(face.title(in: language)).font(.system(size: 11.5))
                                .foregroundStyle(.primary.opacity(chosen ? 1 : 0.75))
                        }
                        .frame(maxWidth: .infinity).frame(height: 58)
                        .background(.primary.opacity(chosen ? 0.075 : preview.face == face ? 0.045 : 0),
                                    in: RoundedRectangle(cornerRadius: 8))
                        .overlay(alignment: .topTrailing) {
                            if chosen {
                                Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).padding(7)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { preview.hover(face, inside: $0) }
                    .accessibilityLabel(face.title(in: language))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10).padding(.bottom, 10)
        }
        .onDisappear { preview = IconPreview() }
        .task(id: active) {
            guard let active else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard !Task.isCancelled, preview.face == active else { return }
                preview.advance()
            }
        }
    }
}

/// Accessory apps have no Edit menu to route the standard keyboard shortcuts.
final class SettingsWindow: NSWindow {
    convenience init(rootView: OrbitSettings) {
        self.init(contentRect: NSRect(origin: .zero, size: OrbitSettings.size),
                  styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                  backing: .buffered, defer: false)
        title = rootView.monitor.options.language.text("Orbit Settings", "Orbit 设置")
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        toolbarStyle = .unified
        toolbar = NSToolbar()
        isReleasedWhenClosed = false
        let host = NSHostingController(rootView: rootView)
        // Only the static heading extends under the native draggable toolbar.
        host.safeAreaRegions = []
        contentViewController = host
        setContentSize(OrbitSettings.size)
        collectionBehavior = [.moveToActiveSpace]
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        guard modifiers == .command || modifiers == [.command, .shift],
              let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
        if key == "w", modifiers == .command {
            performClose(nil)
            return true
        }
        guard let field = firstResponder as? NSTextView else { return false }
        if key == "z", let undo = field.undoManager {
            if modifiers.contains(.shift) { undo.redo() } else { undo.undo() }
            return true
        }
        guard modifiers == .command else { return false }
        switch key {
        case "a": field.selectAll(nil)
        case "c": field.copy(nil)
        case "x": field.cut(nil)
        case "v": field.paste(nil)
        default: return false
        }
        return true
    }
}
