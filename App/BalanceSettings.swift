import SwiftUI

struct BalanceSettings: View {
    @ObservedObject var monitor: Console
    @Environment(\.colorScheme) private var scheme
    @State private var draft = Options.BalanceProvider(name: "", endpoint: "")
    @State private var showingForm = false
    @State private var key = ""
    @State private var removing: Options.BalanceProvider?
    @FocusState private var focused: Field?

    private enum Field { case name, endpoint, key }
    private var language: OrbitLanguage { monitor.options.language }
    private var editing: Bool { monitor.balanceProviders.contains { $0.id == draft.id } }
    private var state: BalanceState { monitor.balance(for: draft) }
    private var busy: Bool { state.operation != nil }
    private var visible: Bool { showingForm || monitor.balanceProviders.isEmpty }
    private var canSave: Bool {
        !busy && !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !draft.endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            (editing || !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if visible {
                editor
            } else {
                HStack {
                    Text(language.text("Refreshes every 5 minutes", "每 5 分钟自动刷新"))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        showingForm = true
                        focused = .name
                    } label: {
                        Label(language.text("Add Provider", "添加厂商"), systemImage: "plus")
                    }.buttonStyle(SettingsButtonStyle(prominent: true))
                }
            }
            if !monitor.balanceProviders.isEmpty {
                SettingsGroup {
                    ForEach(monitor.balanceProviders) { provider in
                        if provider.id != monitor.balanceProviders.first?.id { SettingsDivider() }
                        row(provider)
                    }
                }
            }
        }
        .tint(.primary)
        .onDisappear { reset() }
        .alert(language.text("Remove provider?", "移除厂商？"),
               isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
               presenting: removing) { provider in
            Button(language.text("Cancel", "取消"), role: .cancel) {}
            Button(language.text("Remove", "移除"), role: .destructive) { monitor.updateBalance(.disconnect, for: provider) }
        } message: { provider in
            Text(language.text("Remove the key for “\(provider.name)” from this Mac’s keychain and stop checking its balance.",
                               "从本机钥匙串移除「\(provider.name)」的 Key，停止查询其余额。"))
        }
    }

    private func row(_ provider: Options.BalanceProvider) -> some View {
        let value = monitor.balance(for: provider)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Image(systemName: "wallet.bifold").font(.system(size: 16, weight: .medium))
                    .frame(width: 22, height: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(provider.name).fontWeight(.medium).truncationMode(.middle)
                    Text(URL(string: provider.endpoint)?.host ?? provider.endpoint)
                        .font(.caption).foregroundStyle(.secondary).truncationMode(.middle)
                }.lineLimit(1)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(value.display(in: language)).monospacedDigit().font(.system(size: 13, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.75)
                    if let updated = value.updated {
                        let time = updated.formatted(.dateTime.hour().minute().locale(language.locale))
                        Text(language.text("Updated \(time)", "更新于 \(time)"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.layoutPriority(1)
                if value.operation != nil {
                    ProgressView().controlSize(.small).frame(width: 22)
                } else {
                    Button { monitor.refreshBalance(provider) } label: {
                        Image(systemName: "arrow.clockwise").frame(width: 22, height: 26)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(language.text("Refresh balance for \(provider.name)", "刷新 \(provider.name) 余额"))
                }
                Menu {
                    Button(language.text("Edit Provider", "编辑厂商")) {
                        draft = provider
                        key = ""
                        showingForm = true
                        focused = .name
                    }
                    Button(language.text("Remove Provider", "移除厂商"), role: .destructive) { removing = provider }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 24, height: 26)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel(language.text("Manage \(provider.name)", "管理 \(provider.name)"))
                    .disabled(visible || value.operation != nil)
            }
            if let problem = value.error ?? value.editingError, !visible || provider.id != draft.id {
                Text(problem.message(in: language)).font(.caption).foregroundStyle(.orange)
            }
        }.padding(.vertical, 12).padding(.horizontal, 15)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(editing ? language.text("Edit Provider", "编辑厂商") : language.text("Add Provider", "添加厂商"))
                    .fontWeight(.medium)
                Spacer()
                if !editing {
                    Button(language.text("Use CodeAPI", "填入 CodeAPI")) {
                        key = ""
                        draft.name = "CodeAPI"
                        draft.endpoint = CodeAPIBalance.preset
                        focused = .key
                    }
                    .buttonStyle(SettingsButtonStyle()).disabled(busy)
                }
            }.frame(height: 27)

            SettingsGroup {
                let name = language.text("Provider name", "厂商名称")
                field(name, .name) {
                    TextField(name, text: $draft.name, prompt: prompt(language.text("e.g. Development account", "例如「开发账户」")))
                        .focused($focused, equals: .name)
                        .onSubmit { focused = editing ? .key : .endpoint }
                }
                SettingsDivider()
                let endpoint = language.text("Balance URL", "余额接口")
                field(endpoint, .endpoint) {
                    TextField(endpoint, text: $draft.endpoint, prompt: prompt("https://example.com/v1/usage"))
                        .focused($focused, equals: .endpoint)
                        .onSubmit { focused = .key }
                        .disabled(editing)
                }
                SettingsDivider()
                field("API Key", .key) {
                    let hint = editing ? language.text("Leave blank to keep the current key", "留空保留现有 Key")
                        : language.text("Enter the provider’s API key", "输入厂商提供的 Key")
                    SecureField("API Key", text: $key, prompt: prompt(hint))
                        .focused($focused, equals: .key)
                        .onSubmit { save() }
                    Rectangle().fill(.primary.opacity(0.16)).frame(width: 1, height: 14)
                    Button(language.text("Paste", "粘贴")) {
                        if let input = NSPasteboard.general.string(forType: .string) { key = input }
                    }
                    .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.primary.opacity(0.85))
                }
            }.disabled(busy)

            let detail = editing
                ? language.text("To change the URL, add a new provider. Your saved key works only with the original URL.",
                                "更换接口地址请添加新厂商，现有 Key 只用于原地址。")
                : language.text("Enter a full HTTPS URL that accepts GET requests with Bearer authentication. " +
                                "If no currency is returned, Orbit uses USD.",
                                "填写完整的 HTTPS 余额查询地址。接口需支持 GET 请求和 Bearer 鉴权，未返回币种时按美元显示。")
            Text(detail)
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            if let problem = state.editingError {
                Text(problem.message(in: language)).font(.system(size: 12)).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Image(systemName: "lock").accessibilityHidden(true)
                Text(language.text("Keys are stored only in this Mac’s keychain.", "Key 只保存在本机钥匙串"))
                Spacer()
                if !monitor.balanceProviders.isEmpty {
                    Button(language.text("Cancel", "取消")) { reset() }.buttonStyle(SettingsButtonStyle()).disabled(busy)
                }
                let action = editing && key.isEmpty ? language.text("Save", "保存")
                    : language.text("Verify and Save", "验证并保存")
                Button(busy ? language.text("Verifying…", "验证中…") : action) { save() }
                    .buttonStyle(SettingsButtonStyle(prominent: true)).disabled(!canSave)
            }
            .font(.system(size: 11.5)).foregroundStyle(.secondary)
            .padding(.top, 4)
        }
    }

    private func prompt(_ text: String) -> Text {
        Text(text).foregroundStyle(.secondary)
    }

    private func field<Content: View>(_ label: String, _ field: Field,
                                      @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return SettingsRow(title: label) {
            HStack(spacing: 9) { content() }
                .textFieldStyle(.plain).font(.system(size: 12))
                .foregroundStyle(.primary)
                .padding(.horizontal, 10).frame(width: 350, height: 30)
                .background(scheme.settingsCanvas, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(focused == field ? 0.72 : 0.14),
                                            lineWidth: focused == field ? 1.5 : 1).allowsHitTesting(false))
        }
    }

    private func reset() {
        if !editing && !busy && monitor.balances[draft.id] != nil { monitor.balances[draft.id] = nil }
        draft = .init(name: "", endpoint: "")
        key = ""
        focused = nil
        showingForm = false
    }

    private func save() {
        guard canSave else { return }
        let id = draft.id
        monitor.updateBalance(.connect, for: draft, key: key)
        key = ""
        let task = monitor.balanceTasks[id]
        Task { @MainActor in
            await task?.value
            guard draft.id == id, editing, state.editingError == nil else { return }
            reset()
        }
    }
}
