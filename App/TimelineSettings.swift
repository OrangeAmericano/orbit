import SwiftUI

struct TimelineSettings: View {
    let monitor: Console
    let now: Date
    @State private var recent = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.orbitLanguage) private var language

    var body: some View {
        let calendar = Calendar.current
        let start = recent ? now.addingTimeInterval(-3 * 3600) : calendar.startOfDay(for: now)
        let snapshot = monitor.timeline.snapshot(from: start, to: now)
        let first = recent ? start : (snapshot.intervals.first?.start ?? start)
        let palette = ActivityColors(dark: scheme == .dark)

        VStack(alignment: .leading, spacing: 13) {
            SettingsGroup {
                HStack(spacing: 10) {
                    Text(now.formatted(.dateTime.month().day().locale(language.locale))).fontWeight(.semibold)
                    if snapshot.recordedSeconds > 0 {
                        let prefix = calendar.isDate(first, inSameDayAs: now) ? "" : language.text("yesterday ", "昨日 ")
                        let startTime = prefix + clock(first)
                        Text(language.text("Since \(startTime)", "\(startTime) 起"))
                            .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    SettingsSegments(title: language.text("Time range", "显示时段"), selection: $recent, values: [false, true]) {
                        $0 ? language.text("Last 3 hours", "近 3 小时") : language.text("Today", "今天")
                    }
                }
                .padding(.horizontal, 15).frame(height: 51)
                SettingsDivider()
                if snapshot.recordedSeconds > 0 && first < now {
                    VStack(spacing: 16) {
                        HStack(spacing: 16) {
                            total(language.text("Running", "运行时长"), snapshot.runningSeconds, palette.run)
                            Divider()
                            total(language.text("Parallel", "并行运行"), snapshot.parallelSeconds, palette.parallel)
                            Divider()
                            total(language.text("Waiting", "等待信号"), snapshot.waitingSeconds, palette.wait)
                        }.fixedSize(horizontal: false, vertical: true)
                        if snapshot.keys.isEmpty {
                            empty(language.text("No agents ran or waited during this period.", "这段时间没有运行或等待信号"))
                        } else {
                            ActivityTracks(data: snapshot, period: DateInterval(start: first, end: now),
                                           colors: palette).id(recent)
                        }
                    }.padding(15)
                } else {
                    empty(language.text("Keep Orbit running to record activity.", "暂无采样记录，保持 Orbit 运行即可开始记录。"))
                }
            }
            Text(language.text(
                "Running time includes periods when multiple agents run in parallel. Waiting can include tool calls and overlap with running time. Unrecorded periods are excluded.",
                "并行表示至少两个 Agent 同时运行，计入运行时长。等待可能包含工具执行，也可能与运行重叠。未记录时段不计时。"))
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if monitor.timeline.writeFailed {
                Label(language.text("Couldn’t save the timeline. Only activity held in memory is shown.",
                                    "无法保存活动时间轴，当前仅显示内存中的记录。"), systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11.5)).foregroundStyle(.orange)
            }
        }
    }

    private func empty(_ message: String) -> some View {
        Label(message, systemImage: "waveform.path.ecg")
            .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 140)
    }

    private func total(_ name: String, _ seconds: TimeInterval, _ color: Color) -> some View {
        let minutes = Int(seconds) / 60
        let unit = Font.system(size: 12, weight: .medium)
        return VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.system(size: 11.5)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if minutes >= 60 {
                    Text("\(minutes / 60)")
                    Text(language.text("h", "小时")).font(unit)
                }
                if minutes > 0 {
                    Text("\(minutes % 60)")
                    Text(language.text("m", "分")).font(unit)
                } else {
                    Text("\(Int(seconds))")
                    Text(language.text("s", "秒")).font(unit)
                }
            }
            .font(.system(size: 24, weight: .semibold)).monospacedDigit()
            .foregroundStyle(color)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Keep the axis and cursor unambiguous even in locales that default to a 12-hour clock.
private func clock(_ date: Date, seconds: Bool = false) -> String {
    let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
    let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    return seconds ? time + String(format: ":%02d", parts.second ?? 0) : time
}

private struct ActivityColors {
    let dark: Bool
    var run: Color { dark ? Color(red: 0.31, green: 0.89, blue: 0.73) : Color(red: 0.01, green: 0.52, blue: 0.40) }
    var wait: Color { dark ? Color(red: 1, green: 0.74, blue: 0.42) : Color(red: 0.72, green: 0.36, blue: 0.02) }
    var parallel: Color { dark ? Color(red: 0.59, green: 0.73, blue: 0.92) : Color(red: 0.21, green: 0.43, blue: 0.70) }
    var idle: Color { .primary.opacity(0.09) }
}

// Keep pointer updates local so scrubbing never resamples the timeline.
private struct ActivityTracks: View {
    let data: ActivitySnapshot
    let period: DateInterval
    let colors: ActivityColors
    @State private var cursor: Date?
    @Environment(\.orbitLanguage) private var language
    private let rowHeight: CGFloat = 37
    private let labelWidth: CGFloat = 111

    var body: some View {
        let keys = Agents.keys.filter { data.keys.contains($0) } + data.keys.subtracting(Agents.keys).sorted()
        let end = (data.intervals.last?.end ?? period.end).addingTimeInterval(-0.001)
        let time = max(period.start, min(cursor ?? end, period.end.addingTimeInterval(-0.001)))
        let fraction = time.timeIntervalSince(period.start) / period.duration
        return VStack(spacing: 9) {
            HStack(spacing: 13) {
                legend(language.text("Running", "运行"), colors.run)
                legend(language.text("Waiting", "等待"), colors.wait)
                legend(language.text("Parallel", "并行"), colors.parallel)
                legend(language.text("Idle", "空闲"), colors.idle)
                HStack(spacing: 5) {
                    Canvas { context, size in hatch(&context, CGRect(origin: .zero, size: size)) }
                        .frame(width: 12, height: 10)
                    Text(language.text("Unrecorded", "未记录"))
                }
                Spacer()
            }
            .font(.system(size: 11.5)).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(keys, id: \.self) { key in
                        HStack(spacing: 7) {
                            ProviderLogo(name: Agents.name(key)).frame(width: 15, height: 15)
                            Text(Agents.name(key)).lineLimit(1).minimumScaleFactor(0.9)
                        }.frame(height: rowHeight)
                    }
                    Label(language.text("Parallel", "并行"), systemImage: "square.3.layers.3d")
                        .foregroundStyle(colors.parallel).frame(height: rowHeight)
                }.font(.system(size: 12)).frame(width: labelWidth, alignment: .leading)
                GeometryReader { proxy in
                    let width = proxy.size.width
                    VStack(spacing: 0) {
                        Canvas { context, size in draw(&context, size, keys) }
                            .overlay(alignment: .leading) {
                                Rectangle().fill(.primary.opacity(0.8)).frame(width: 1)
                                    .offset(x: fraction * width)
                            }
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                if case .active(let point) = phase, width > 0 {
                                    cursor = period.start.addingTimeInterval(point.x / width * period.duration)
                                }
                            }
                        axis(width)
                    }
                }
            }.frame(height: rowHeight * CGFloat(keys.count + 1) + 23)
            HStack(spacing: 10) {
                Text(clock(time, seconds: true)).fontWeight(.semibold).monospacedDigit()
                readout(at: time, keys: keys)
                Spacer(minLength: 0)
                Slider(value: Binding(get: { fraction }, set: {
                    cursor = period.start.addingTimeInterval($0 * period.duration)
                })).frame(width: 92).controlSize(.small)
                    .accessibilityLabel(language.text("Inspect activity at a time", "查看活动时刻"))
                    .accessibilityValue(clock(time, seconds: true))
            }
            .font(.system(size: 11.5))
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        }
    }

    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(name)
        }
    }

    private func axis(_ width: CGFloat) -> some View {
        let seconds = period.duration < 600
        let divisions = seconds ? max(1, min(4, Int(period.duration))) : 6
        return ZStack(alignment: .topLeading) {
            ForEach(0...divisions, id: \.self) { index in
                let ratio = Double(index) / Double(divisions)
                let date = period.start.addingTimeInterval(ratio * period.duration)
                let inset = index == 0 ? 25.0 : index == divisions ? -25.0 : 0
                Text(clock(date, seconds: seconds))
                    .fixedSize()
                    .position(x: ratio * width + inset, y: 11)
            }
        }
        .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.secondary)
        .frame(height: 23)
    }

    @ViewBuilder private func readout(at time: Date, keys: [String]) -> some View {
        if let state = data.state(at: time) {
            if state.running.isEmpty && state.waiting.isEmpty {
                Text(language.text("Idle", "空闲")).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if !state.running.isEmpty {
                        let agents = keys.filter(state.running.contains).map(Agents.name).joined(separator: language.text(", ", "、"))
                        Text(language.text("Running · \(agents)", "\(agents) 运行"))
                            .foregroundStyle(colors.run)
                    }
                    if !state.waiting.isEmpty {
                        let agents = keys.filter(state.waiting.contains).map(Agents.name).joined(separator: language.text(", ", "、"))
                        Text(language.text("Waiting · \(agents)", "\(agents) 等待"))
                            .foregroundStyle(colors.wait)
                    }
                }.fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(language.text("Unrecorded", "未记录")).foregroundStyle(.secondary)
        }
    }

    private func hatch(_ context: inout GraphicsContext, _ rect: CGRect) {
        context.drawLayer { layer in
            layer.clip(to: Path(rect))
            var lines = Path()
            for x in stride(from: rect.minX, through: rect.maxX + rect.height, by: 5) {
                lines.move(to: CGPoint(x: x, y: rect.minY))
                lines.addLine(to: CGPoint(x: x - rect.height * 0.6, y: rect.maxY))
            }
            layer.stroke(lines, with: .color(.primary.opacity(0.18)), lineWidth: 1.5)
        }
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, _ keys: [String]) {
        let scale = size.width / period.duration
        func x(_ date: Date) -> CGFloat { date.timeIntervalSince(period.start) * scale }
        for row in 0...keys.count {
            let y = CGFloat(row) * rowHeight + 7
            let bar = CGRect(x: 0, y: y, width: size.width, height: 23)
            context.fill(Path(roundedRect: bar, cornerRadius: 5), with: .color(colors.idle))
            for gap in data.gaps where gap.end > period.start {
                let left = max(0, x(gap.start))
                hatch(&context, CGRect(x: left, y: y, width: x(gap.end) - left, height: 23))
            }
            // Changes on other rows must not split a continuous activity bar.
            func spans(y: CGFloat, height: CGFloat, matches: (ActivityInterval) -> Bool) -> Path {
                var path = Path()
                var span: DateInterval?
                func append(_ current: DateInterval) {
                    let width = max(1, current.duration * scale)
                    let rect = CGRect(x: x(current.start), y: y, width: width, height: height)
                    path.addRoundedRect(in: rect, cornerSize: CGSize(width: min(3, width / 2), height: 3))
                }
                for block in data.intervals where matches(block) {
                    if span?.end == block.start {
                        span?.end = block.end
                    } else {
                        if let span { append(span) }
                        span = DateInterval(start: block.start, end: block.end)
                    }
                }
                if let span { append(span) }
                return path
            }
            if row == keys.count {
                context.fill(spans(y: y + 3, height: 17) { $0.isParallel }, with: .color(colors.parallel))
            } else {
                let key = keys[row]
                context.fill(spans(y: y + 3, height: 17) { $0.running.contains(key) }, with: .color(colors.run))
                context.fill(spans(y: y + 15, height: 6) { $0.waiting.contains(key) }, with: .color(colors.wait))
            }
        }
    }
}
