import Foundation

/// Half-open intervals. A running tool and a wait signal can coexist even for
/// the same agent. An observed idle interval has two empty sets.
struct ActivityInterval: Codable, Equatable, Sendable {
    var start: Date
    var end: Date
    let running: Set<String>
    let waiting: Set<String>

    var isParallel: Bool { running.count > 1 }

    fileprivate func continues(_ span: ActivityInterval?) -> Bool {
        guard let span else { return false }
        return span.end == start && span.running == running && span.waiting == waiting
    }
}

struct ActivitySnapshot: Equatable, Sendable {
    private(set) var intervals: [ActivityInterval] = []
    private(set) var gaps: [DateInterval] = []
    private(set) var keys: Set<String> = []
    private(set) var runningSeconds: TimeInterval = 0
    private(set) var waitingSeconds: TimeInterval = 0
    private(set) var parallelSeconds: TimeInterval = 0
    private(set) var recordedSeconds: TimeInterval = 0

    /// The recorder maintains disjoint, chronological intervals, so each
    /// category counts wall time once irrespective of the number of sessions.
    init(from: Date, to: Date, intervals: [ActivityInterval]) {
        var cursor = from
        for var span in intervals {
            if span.start >= to { break }
            span.start = max(span.start, cursor)
            span.end = min(span.end, to)
            guard span.start < span.end else { continue }
            if cursor < span.start { gaps.append(DateInterval(start: cursor, end: span.start)) }
            self.intervals.append(span)
            let duration = span.end.timeIntervalSince(span.start)
            recordedSeconds += duration
            if !span.running.isEmpty { runningSeconds += duration }
            if !span.waiting.isEmpty { waitingSeconds += duration }
            if span.isParallel { parallelSeconds += duration }
            keys.formUnion(span.running)
            keys.formUnion(span.waiting)
            cursor = span.end
        }
        if cursor < to { gaps.append(DateInterval(start: cursor, end: to)) }
    }

    func state(at time: Date) -> ActivityInterval? {
        var low = 0, high = intervals.count
        while low < high {
            let mid = (low + high) / 2
            if intervals[mid].end <= time { low = mid + 1 } else { high = mid }
        }
        guard low < intervals.count, intervals[low].start <= time else { return nil }
        return intervals[low]
    }
}

/// Only agent keys and timestamps are retained. This file is intentionally
/// outside the directory shared with the widget extension.
@MainActor
final class ActivityTimeline {
    static let defaultFile = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/Orbit/activity-v1.json")

    private static let retention: TimeInterval = 86_400
    private static let maxGap: TimeInterval = 12
    private static let limit = 32_768
    private let file: URL?
    private let writer = DispatchQueue(label: "Orbit.ActivityTimeline", qos: .utility)
    private var history: [ActivityInterval] = []
    private var latest: ActivityInterval?
    private var lastSave: Date?
    private var revision = 0
    private(set) var writeFailed = false

    /// A nil URL gives previews and tests a strictly memory-only timeline.
    init(file: URL? = nil, now: Date = Date()) {
        self.file = file
        guard let file,
              let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
              attrs[.type] as? FileAttributeType == .typeRegular,
              let size = attrs[.size] as? Int, size <= 16 * 1024 * 1024,
              let data = try? Data(contentsOf: file),
              let spans = try? JSONDecoder().decode([ActivityInterval].self, from: data),
              spans.count <= Self.limit else { return }
        var previous = Date.distantPast
        for span in spans {
            guard span.start >= previous, span.end > span.start else { return }
            previous = span.end
        }
        history = spans
        trim(at: now)
        // Do not restore a live sample. The next launch begins a new interval.
    }

    func record(_ signals: [String: AgentSignal], at now: Date) {
        if let last = latest, now > last.start, now.timeIntervalSince(last.start) <= Self.maxGap {
            if last.continues(history.last) {
                history[history.count - 1].end = now
            } else {
                var closed = last
                closed.end = now
                history.append(closed)
            }
        }
        trim(at: now)
        latest = ActivityInterval(start: now, end: now,
            running: Set(signals.compactMap { $0.value.active > 0 ? $0.key : nil }),
            waiting: Set(signals.compactMap { $0.value.pending > 0 ? $0.key : nil }))

        if let saved = lastSave, (0..<60).contains(now.timeIntervalSince(saved)) { return }
        let first = lastSave == nil
        lastSave = now
        guard !first, let file else { return }
        revision += 1
        writer.async { [history, revision, weak self] in
            let success = Self.persist(history, to: file)
            Task { @MainActor in
                guard let self, self.revision == revision else { return }
                self.writeFailed = !success
            }
        }
    }

    func snapshot(from: Date, to: Date) -> ActivitySnapshot {
        var spans = history
        // Extend an ongoing sample only for the live edge of the chart. A long
        // pause or sleep never creates an extra run or an artificial idle span.
        if var open = latest, to > open.start, to.timeIntervalSince(open.start) <= Self.maxGap {
            if open.continues(spans.last) {
                spans[spans.count - 1].end = to
            } else {
                open.end = to
                spans.append(open)
            }
        }
        return ActivitySnapshot(from: from, to: to, intervals: spans)
    }

    func disconnect() {
        latest = nil
        lastSave = nil
        flush()
    }

    func flush() {
        guard let file else { return }
        revision += 1
        writeFailed = !writer.sync { Self.persist(history, to: file) }
    }

    private func trim(at now: Date) {
        // Wall-clock corrections must not produce overlapping history.
        while let tail = history.last, tail.start >= now { history.removeLast() }
        if let tail = history.last, tail.end > now { history[history.count - 1].end = now }
        let cutoff = now.addingTimeInterval(-Self.retention)
        if let first = history.first, first.end <= cutoff {
            history.removeFirst(history.prefix { $0.end <= cutoff }.count)
        }
        if let first = history.first, first.start < cutoff { history[0].start = cutoff }
        if history.count > Self.limit { history.removeFirst(512) }
    }

    private nonisolated static func persist(_ spans: [ActivityInterval], to file: URL) -> Bool {
        let manager = FileManager.default
        let directory = file.deletingLastPathComponent()
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
            let bytes = try JSONEncoder().encode(spans)
            let temp = directory.appending(path: ".activity-\(UUID())")
            guard manager.createFile(atPath: temp.path, contents: bytes,
                                     attributes: [.posixPermissions: 0o600]) else { return false }
            defer { try? manager.removeItem(at: temp) }
            return rename(temp.path, file.path) == 0
        } catch {
            return false
        }
    }
}
