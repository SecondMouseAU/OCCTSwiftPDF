import Foundation
import Testing

/// The rule that gives up a wait for blocks on a queue, and the ceiling of a real wait.
///
/// The give-up for a stall needs a process that is idle for the whole limit, which a parallel run
/// of the tests is not, so that decision is tested on ``StallWatch`` with numbers. The ceiling
/// needs only time to pass, so it is tested on a real ``BlockProgress``.
@Suite("Stall watch")
struct StallWatchTests {
    static let rule = StallWatch(idleLimit: 30, ceiling: 600)

    /// The decisions for a run of full windows, each given as whether a block reported and the
    /// processor time used.
    static func decisions(_ windows: [(reported: Bool, used: TimeInterval)]) -> [StallWatch
        .Decision]
    {
        var watch = rule
        return windows.indices.map { index in
            watch.observe(
                reported: windows[index].reported, used: windows[index].used,
                length: watch.window, elapsed: watch.window * Double(index + 1))
        }
    }

    @Test("two idle windows with no report are a stall, and one is not")
    func stalls() {
        #expect(Self.decisions([(false, 0), (false, 0)]) == [.wait, .stalled])
        // 5% of a core over a 15 s window is 0.75 s: under it is idle.
        #expect(Self.decisions([(false, 0.7), (false, 0.74)]) == [.wait, .stalled])
    }

    @Test("a busy window or a report starts the count of idle windows again")
    func startsAgain() {
        #expect(Self.decisions([(false, 0), (false, 0.75), (false, 0)]) == [.wait, .wait, .wait])
        #expect(Self.decisions([(false, 0), (true, 0), (false, 0)]) == [.wait, .wait, .wait])
        #expect(
            Self.decisions([(false, 0), (true, 0), (false, 0), (false, 0)])
                == [.wait, .wait, .wait, .stalled])
    }

    @Test("a busy process with no report is waited for up to the ceiling, and no further")
    func overruns() {
        var watch = Self.rule
        var decisions: [StallWatch.Decision] = []
        for index in 1...40 {
            decisions.append(
                watch.observe(
                    reported: false, used: 10, length: watch.window,
                    elapsed: watch.window * Double(index)))
        }
        // Forty windows of 15 s: the fortieth ends at the ceiling of 600 s.
        #expect(decisions == Array(repeating: .wait, count: 39) + [.overran])
    }

    @Test("reports do not hold off the ceiling")
    func overrunsWithReports() {
        var watch = Self.rule
        #expect(watch.observe(reported: true, used: 1, length: 1, elapsed: 599) == .wait)
        #expect(watch.observe(reported: true, used: 1, length: 1, elapsed: 600) == .overran)
    }

    @Test("a window cut short is not an idle one")
    func shortWindow() {
        var watch = Self.rule
        #expect(watch.observe(reported: false, used: 0, length: 15, elapsed: 15) == .wait)
        #expect(watch.observe(reported: false, used: 0, length: 3, elapsed: 18) == .wait)
        #expect(watch.observe(reported: false, used: 0, length: 15, elapsed: 33) == .stalled)
    }

    @Test("a wait for a block that never ends stops at its ceiling, with the counts")
    func ceilingOfAWait() {
        // The idle limit is far off, so only the ceiling can end this, on any machine.
        let progress = BlockProgress()
        progress.started()
        let began = BlockProgress.uptime()
        let counts = progress.wait(for: 1, rule: StallWatch(idleLimit: 3600, ceiling: 0.2))
        #expect(counts == BlockProgress.Counts(started: 1, ended: 0, passed: 0, end: .overran))
        #expect(BlockProgress.uptime() - began >= 0.2)
    }

    @Test("a wait ends at once when every block has ended")
    func finishedWait() {
        let progress = BlockProgress()
        progress.started()
        progress.ended(passed: true)
        let counts = progress.wait(for: 1, rule: Self.rule)
        #expect(counts == BlockProgress.Counts(started: 1, ended: 1, passed: 1, end: .finished))
    }
}
