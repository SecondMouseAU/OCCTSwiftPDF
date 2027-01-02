import Foundation

/// The progress of a set of blocks on a queue, for a test that must tell a stalled queue from a
/// slow one.
///
/// Each block reports when it starts and when it ends. ``wait(for:rule:)`` gives up only when no
/// block has reported for a time in which the process also did next to no work, or at a ceiling
/// far above the length of any run of the tests, so a queue that a busy machine serves slowly, or late, is
/// waited for, and one in a process that has stopped is not. The rule itself is ``StallWatch``.
final class BlockProgress: @unchecked Sendable {
    /// How the wait for the blocks ended.
    enum End: String, Equatable {
        /// Every block ended.
        case finished
        /// No block reported for the idle limit, in a process that was idle.
        case stalled
        /// The wait reached its ceiling.
        case overran
    }

    /// How far the blocks had got when the wait for them ended.
    struct Counts: Equatable, CustomStringConvertible {
        /// The blocks that started.
        var started = 0
        /// The blocks that ended, whatever they returned.
        var ended = 0
        /// The blocks that ended and reported a pass.
        var passed = 0
        /// How the wait ended.
        var end = End.finished

        var description: String {
            "\(end.rawValue): \(started) started, \(ended) ended, \(passed) passed"
        }
    }

    private let condition = NSCondition()
    private var counts = Counts()

    /// Records that a block has started.
    func started() {
        report { $0.started += 1 }
    }

    /// Records that a block has ended, and whether it did what the test asked of it.
    func ended(passed: Bool) {
        report {
            $0.ended += 1
            if passed { $0.passed += 1 }
        }
    }

    /// Waits until `total` blocks have ended, or until `rule` gives the wait up.
    ///
    /// Time in which the process is at work does not count towards a stall, whatever its length:
    /// that is a machine or a thread pool that is busy, and it ends. Only the rule's ceiling
    /// limits it. Windows and the ceiling are measured on the system's uptime, which a change to
    /// the wall clock does not move. The wait blocks the calling thread, so it is called from a
    /// thread of its own, not from one of a pool the blocks need.
    func wait(for total: Int, rule: StallWatch) -> Counts {
        var watch = rule
        let began = Self.uptime()
        condition.lock()
        defer { condition.unlock() }
        while counts.ended < total {
            let reports = counts.started + counts.ended
            let used = Self.processorTime()
            let opened = Self.uptime()
            let length = min(watch.window, max(0, rule.ceiling - (opened - began)))
            while counts.started + counts.ended == reports, Self.uptime() - opened < length {
                // The condition waits on the wall clock, so the uptime is asked again after it.
                let left = length - (Self.uptime() - opened)
                _ = condition.wait(until: Date().addingTimeInterval(left))
            }
            let now = Self.uptime()
            let decision = watch.observe(
                reported: counts.started + counts.ended != reports,
                used: Self.processorTime() - used, length: now - opened, elapsed: now - began)
            guard decision == .wait else {
                counts.end = decision == .stalled ? .stalled : .overran
                break
            }
        }
        return counts
    }

    /// The time since the machine started, in seconds, not counting time asleep.
    static func uptime() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    /// The processor time used so far by this process and by its children that have ended.
    ///
    /// User and system time, in seconds. Two kinds of work are not in it, and a window in which
    /// the process did only those reads as idle: a child that is still running (`pdftotext` under
    /// `PDF.readReference`, which is counted when it ends), and work a system service does for the
    /// process (Vision's recognition, the font service). ``StallWatch`` asks for two idle windows
    /// in a row for that reason, and it is not a full answer: a process that did nothing else for
    /// the whole idle limit would be read as stalled. In that state its own threads are waiting,
    /// so Dispatch has threads to give the blocks, and they report.
    static func processorTime() -> TimeInterval {
        func seconds(_ time: timeval) -> TimeInterval {
            TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1_000_000
        }
        return [RUSAGE_SELF, RUSAGE_CHILDREN].reduce(0) { total, who in
            var usage = rusage()
            guard getrusage(who, &usage) == 0 else { return total }
            return total + seconds(usage.ru_utime) + seconds(usage.ru_stime)
        }
    }

    private func report(_ change: (inout Counts) -> Void) {
        condition.lock()
        change(&counts)
        condition.broadcast()
        condition.unlock()
    }
}
