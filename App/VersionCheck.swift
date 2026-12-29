import Foundation

struct VersionCheck {
    static let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.8.9"
    static let build = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 21

    // Registration is local to this Mac, outside the distributable app.
    static var localBuild: URL? {
        let file = DeskReport.file.deletingLastPathComponent().appending(path: "local-build.txt")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return ReleaseProbe.registeredApp(path: text)
    }

    var checking = false
    private(set) var available: ReleaseProbe.Release?
    private(set) var hasInstaller = false
    private(set) var lastAttempt: Date?
    private(set) var remote = ReleaseProbe.Remote.disabled
    private(set) var localChecked = false
    private(set) var stage: OrbitUpdate.Stage?
    private var failure: Error?

    var canCancel: Bool {
        if case .downloading = stage { return true }
        return false
    }

    mutating func apply(_ result: ReleaseProbe.Outcome, at time: Date) {
        guard stage == nil else { return }
        lastAttempt = time
        checking = false
        remote = result.remote
        localChecked = result.localChecked
        available = result.available
        hasInstaller = available.flatMap { OrbitUpdate.installer(for: $0, current: Self.installed) } != nil
        failure = nil
    }

    mutating func beginInstall(_ release: ReleaseProbe.Release) -> Bool {
        guard !checking, stage == nil, available == release, hasInstaller else { return false }
        stage = .downloading(0)
        failure = nil
        return true
    }

    mutating func advance(to next: OrbitUpdate.Stage) {
        // Late download callbacks must not bring back the cancel button.
        switch (stage, next) {
        case let (.downloading(previous), .downloading(current)) where current < previous: return
        case (.downloading, _), (.preparing, .restarting): stage = next
        default: return
        }
    }

    mutating func endInstall(error: Error?) {
        stage = nil
        failure = error
    }

    func updateError(in language: OrbitLanguage) -> String? {
        guard let failure else { return nil }
        if let update = failure as? OrbitUpdate.Failure { return update.message(in: language) }
        if let download = failure as? ReleaseDownload.Failure { return download.message(in: language) }
        let error = failure as NSError
        return language.text("Couldn’t update Orbit. Try again.", "无法更新 Orbit，请重试。")
            + " (\(error.domain) \(error.code))"
    }

    func summary(in language: OrbitLanguage) -> String {
        if checking { return language.text("Checking for updates…", "正在检查更新…") }
        guard lastAttempt != nil else { return language.text("Not checked yet", "尚未检查更新") }
        let local = localChecked ? language.text("Local build up to date · ", "本机已是最新 · ") : ""
        switch remote {
        case .checked: return language.text("Orbit is up to date", "已是最新版本")
        case .unpublished: return local + language.text("No public release yet", "暂无公开版本")
        case .unavailable: return local + language.text("Online check failed", "联网检查失败")
        case .disabled:
            return localChecked ? language.text("Local build up to date", "本机已是最新")
                : language.text("No update source found", "未找到更新源")
        }
    }

    func actionTitle(in language: OrbitLanguage) -> String {
        guard let available else { return "" }
        if available.url.isFileURL {
            let suffix = available.build.map { " (\($0))" } ?? ""
            return language.text("Show local build ", "查看本机新版 ") + available.version + suffix
        }
        if !hasInstaller { return language.text("Update manually ", "手动更新 ") + available.version }
        let action = failure == nil ? language.text("Update and Restart", "更新并重启")
            : language.text("Retry and Restart", "重试并重启")
        return "\(action) \(available.version)"
    }

    func details(in language: OrbitLanguage) -> String {
        var lines = [language.text("Installed version", "Orbit 当前版本") + " \(Self.installed) (\(Self.build))"]
        if let lastAttempt {
            let date = lastAttempt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: language.locale))
            lines.append(language.text("Last checked ", "上次检查 ") + date)
        }
        if let message = updateError(in: language) { lines.append(message) }
        if let available {
            if available.url.isFileURL {
                lines.append(language.text("Show the new version in Finder", "在访达中显示新版本"))
            } else if hasInstaller {
                lines.append(language.text("Download and install Orbit \(available.version), then restart automatically.",
                                           "下载并安装 Orbit \(available.version)，完成后自动重启 Orbit"))
            } else {
                lines.append(language.text("No automatic installer available. Download the release from GitHub.",
                                           "暂无可自动安装的更新包，前往 GitHub 发布页手动下载"))
            }
        } else { lines.append(summary(in: language)) }
        return lines.joined(separator: "\n")
    }
}
