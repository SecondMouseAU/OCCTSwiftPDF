import Foundation

/// The progress of a set of blocks on a queue, for a test that must tell a stalled queue from a
/// slow one.
///
/// Each block reports when it starts and when it ends. ``wait(for:idleLimit:)`` gives up only
/// when no block has reported for a time in which the process also did next to no work, so a
/// queue that a busy machine serves slowly, or late, is waited for, and one in a process that has
/// stopped is not.
final class BlockProgress: @unchecked Sendable {
    /// How far the blocks had got when the wait for them ended.
    struct Counts: Equatable, CustomStringConvertible {
        /// The blocks that started.
        var started = 0
        /// The blocks that ended, whatever they returned.
        var ended = 0
        /// The blocks that ended and reported a pass.
        var passed = 0

        var description: String { "\(started) started, \(ended) ended, \(passed) passed" }
    }

    /// The share of one core the process must use, over a time with no report, to count as busy.
    ///
    /// A stalled process uses none: its threads are all waiting. Blocks that are only waiting for
    /// a thread wait because the process has at least as many threads running as the machine has
    /// cores, and on a 10-core Mac with a load average of 100 those still get most of a core
    /// between them.
    static let busyShare = 0.05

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

    /// Waits until `total` blocks have ended, or until the blocks have stalled.
    ///
    /// The blocks have stalled when, for `idleLimit`, none has started or ended and the process
    /// has used less processor time than ``busyShare`` of that. Time in which the process is at
    /// work does not count, whatever its length: that is a machine or a thread pool that is busy,
    /// and it ends. The wait blocks the calling thread, so it is called from a thread of its own,
    /// not from one of a pool the blocks need.
    func wait(for total: Int, idleLimit: TimeInterval) -> Counts {
        condition.lock()
        defer { condition.unlock() }
        while counts.ended < total {
            let reports = counts.started + counts.ended
            let used = Self.processorTime()
            let limit = Date().addingTimeInterval(idleLimit)
            var timedOut = false
            while counts.started + counts.ended == reports, !timedOut {
                timedOut = !condition.wait(until: limit)
            }
            let idle = Self.processorTime() - used < Self.busyShare * idleLimit
            if counts.started + counts.ended == reports, idle { break }
        }
        return counts
    }

    /// The processor time this process has used so far, in user and system mode, in seconds.
    static func processorTime() -> TimeInterval {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        func seconds(_ time: timeval) -> TimeInterval {
            TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1_000_000
        }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    private func report(_ change: (inout Counts) -> Void) {
        condition.lock()
        change(&counts)
        condition.broadcast()
        condition.unlock()
    }
}
