import Foundation

@main @MainActor
struct ActivityTimelineChecks {
    static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "Orbit/activity-v1.json")
        let zero = Date(timeIntervalSince1970: 1_799_000_000)
        func t(_ seconds: TimeInterval) -> Date { zero.addingTimeInterval(seconds) }
        let run = ["codex": AgentSignal(active: 2, latest: zero)]
        let both = ["codex": AgentSignal(active: 1, pending: 1),
                    "claude": AgentSignal(active: 1, pending: 2)]
        let wait = ["claude": AgentSignal(pending: 1)]
        let timeline = ActivityTimeline(file: file, now: zero)
        let empty = timeline.snapshot(from: t(-2), to: zero)
        precondition(empty.intervals.isEmpty && empty.gaps == [DateInterval(start: t(-2), end: zero)])

        timeline.record(run, at: zero)
        timeline.record(["codex": AgentSignal(active: 1, latest: t(2))], at: t(2))
        timeline.record(both, at: t(5))
        timeline.record(wait, at: t(8))
        timeline.record([:], at: t(10))
        timeline.record([:], at: t(13))
        let first = timeline.snapshot(from: zero, to: t(13))
        precondition(first.intervals.count == 4 && first.gaps.isEmpty)
        precondition(first.runningSeconds == 8 && first.waitingSeconds == 5)
        precondition(first.parallelSeconds == 3 && first.recordedSeconds == 13)
        precondition(first.keys == ["claude", "codex"])
        precondition(first.state(at: zero)?.isParallel == false)
        precondition(first.state(at: t(5))?.isParallel == true)
        precondition(first.state(at: t(8))?.running == [] && first.state(at: t(8))?.waiting == ["claude"])
        precondition(first.state(at: t(10))?.waiting == [] && first.state(at: t(13)) == nil)
        let clip = timeline.snapshot(from: t(1), to: t(7))
        precondition(clip.recordedSeconds == 6 && clip.parallelSeconds == 2 && clip.waitingSeconds == 2)
        precondition(clip.state(at: zero) == nil && clip.state(at: t(7)) == nil)
        precondition(timeline.snapshot(from: t(3), to: t(2)).intervals.isEmpty)

        // A missed heartbeat and a short explicit sleep are both unknown.
        timeline.record(run, at: t(40))
        timeline.record(run, at: t(42))
        timeline.disconnect()
        precondition(!timeline.writeFailed)
        timeline.record(run, at: t(44))
        timeline.record(wait, at: t(49))
        precondition(timeline.snapshot(from: t(48), to: t(50)).waitingSeconds == 1)
        timeline.flush()
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        precondition(mode == 0o600)
        let saved = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        precondition(saved.allSatisfy { Set($0.keys) == ["start", "end", "running", "waiting"] })
        let restarted = ActivityTimeline(file: file, now: t(50))
        restarted.record(run, at: t(51))
        restarted.record(run, at: t(52))
        let snapshot = restarted.snapshot(from: zero, to: t(52))
        precondition(snapshot.gaps == [DateInterval(start: t(13), end: t(40)),
                                       DateInterval(start: t(42), end: t(44)),
                                       DateInterval(start: t(49), end: t(51))])
        precondition(snapshot.recordedSeconds == 21 && snapshot.state(at: t(50)) == nil)

        // Rollback cannot double-count the overwritten wall-clock range.
        restarted.record(wait, at: t(45))
        restarted.record(wait, at: t(48))
        let corrected = restarted.snapshot(from: t(44), to: t(48))
        precondition(corrected.recordedSeconds == 4 && corrected.runningSeconds == 1 && corrected.waitingSeconds == 3)
        restarted.record(run, at: t(86_403))
        let day = restarted.snapshot(from: zero, to: t(86_403))
        precondition(day.intervals.first?.start == t(3) && day.runningSeconds == 8)
        // The minute-rate checkpoint is asynchronous, but disconnect must drain it.
        restarted.disconnect()
        let recovered = ActivityTimeline(file: file, now: t(86_403))
        precondition(recovered.snapshot(from: zero, to: t(86_403)) == day)
        let expired = ActivityTimeline(file: file, now: t(90_000))
        precondition(expired.snapshot(from: zero, to: t(90_000)).recordedSeconds == 0)

        try Data("broken".utf8).write(to: file)
        let damaged = ActivityTimeline(file: file, now: t(200))
        precondition(damaged.snapshot(from: zero, to: t(200)).intervals.isEmpty)
        damaged.record(run, at: t(200))
        damaged.record(wait, at: t(203))
        damaged.record(run, at: t(260))
        for _ in 0..<100 {
            if let bytes = try? Data(contentsOf: file),
               let spans = try? JSONDecoder().decode([ActivityInterval].self, from: bytes),
               spans.count == 1 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let checkpoint = ActivityTimeline(file: file, now: t(260))
        precondition(checkpoint.snapshot(from: t(200), to: t(260)).runningSeconds == 3)
        let failing = ActivityTimeline(file: file.appending(path: "invalid"), now: zero)
        failing.record(run, at: zero)
        failing.record(wait, at: t(3))
        failing.flush()
        precondition(failing.writeFailed && failing.snapshot(from: zero, to: t(3)).runningSeconds == 3)
        print("PASS  activity timeline, simultaneous signals, gaps, retention, private checkpoints and clock rollback")
    }
}
