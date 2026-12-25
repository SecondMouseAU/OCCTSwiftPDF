import Foundation

/// The rule by which a wait for blocks on a queue is given up, as a value with no clock of its own.
///
/// The wait is cut into windows. A window ends when a block reports, or after half of `idleLimit`.
/// ``observe(reported:used:length:elapsed:)`` is told what each window held, and answers whether
/// to go on. It holds no lock and reads no clock, so its decisions are tested with numbers alone
/// (`StallWatchTests`), which a wait that needs an idle process could not be in a parallel run.
struct StallWatch: Equatable {
    /// What to do after a window.
    enum Decision: Equatable {
        /// Wait for another window.
        case wait
        /// Give up: no block has reported for `idleLimit`, in a process that was idle throughout.
        case stalled
        /// Give up: the whole wait has passed `ceiling`.
        case overran
    }

    /// How long no block may report, in an idle process, before the blocks count as stalled.
    var idleLimit: TimeInterval

    /// How long the whole wait may last, whatever the process is doing.
    ///
    /// It is what ends a wait for a block that works and never ends: that process is busy, so it
    /// is never idle. It is set far above what a full run of the tests takes on a loaded machine,
    /// so that it does not measure the machine.
    var ceiling: TimeInterval

    /// The share of one core the process must use over a window to count as busy.
    ///
    /// A stalled process uses none: its threads are all waiting. Blocks that are only waiting for
    /// a thread wait because the process has at least as many threads running as the machine has
    /// cores, and on a 10-core Mac with a load average of 100 those still get most of a core
    /// between them.
    var busyShare = 0.05

    /// The idle windows, one after another, that make a stall.
    ///
    /// Two, so that one window in which the process was kept off the processor (or did its work
    /// where it is not counted, see `BlockProgress.processorTime()`) is not read as a stall.
    static let idleWindows = 2

    /// How many windows in a row, up to the last, were idle and had no report.
    private(set) var idleRun = 0

    /// The longest a window lasts.
    var window: TimeInterval { idleLimit / Double(Self.idleWindows) }

    /// Takes in one window and says whether to wait for another.
    ///
    /// - Parameters:
    ///   - reported: Whether a block started or ended in the window.
    ///   - used: The processor time the process used in the window, in seconds.
    ///   - length: How long the window lasted, in seconds.
    ///   - elapsed: How long the whole wait has lasted, in seconds.
    /// - Returns: Whether to wait for another window, or why the wait is given up.
    mutating func observe(
        reported: Bool, used: TimeInterval, length: TimeInterval, elapsed: TimeInterval
    ) -> Decision {
        if reported || used >= busyShare * length {
            idleRun = 0
        } else if length >= window {
            // A window cut short with no report says nothing either way.
            idleRun += 1
        }
        if idleRun >= Self.idleWindows { return .stalled }
        return elapsed >= ceiling ? .overran : .wait
    }
}
