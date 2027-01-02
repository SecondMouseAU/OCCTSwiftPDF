import Foundation
import Testing

/// How the cost of a piece of work grows from a small input to a large one, for a test that must
/// tell a linear search from a quadratic one on a machine that may be busy.
///
/// The cost is the processor time the calling thread used (``threadTime()``), not the time that
/// passed: a thread that waits for a core uses none, so a run of the tests beside other work
/// measures the same cost as a run alone. Two sizes are measured and the cost is read as a power
/// of the size (``exponent``): 1 for a linear search, 2 for a quadratic one. A limit on the time
/// one size takes would measure the machine as well as the search.
struct CostGrowth: Equatable, CustomStringConvertible {
    /// One size of input and the processor time the work on it took, in seconds.
    struct Sample: Equatable {
        /// The size of the input, in whatever the work is linear in.
        var size: Int
        /// The least processor time the work took over the times it was run, in seconds.
        var time: Double
    }

    /// The smaller input.
    var small: Sample
    /// The larger input.
    var large: Sample

    /// The exponent below which the work counts as linear.
    ///
    /// Half way between linear and quadratic. With the large input sixteen times the small one
    /// that leaves a factor of four each way: a linear search passes with its large run four
    /// times too slow for its small one, which covers a large run on an efficiency core and a
    /// small one on a performance core (about three times), and a quadratic search fails with
    /// its small run four times too slow.
    static let linearLimit = 1.5

    /// How many times each size is run, at most, the least time counting.
    static let repeats = 5

    /// The processor time after which a size is not run again, in seconds.
    ///
    /// Work that is linear takes a few seconds at its largest size, so this ends no run of it.
    /// It is for work that is not: a size that takes a minute is not run five times to say so.
    static let patience = 20.0

    /// The least time the smallest input must take for the growth from it to be read, in seconds.
    ///
    /// Under it the measure is too near what the clock can tell apart to fail a test on.
    static let leastTime = 0.0005

    /// A limit on the time that passes in a test that measures growth, against a hang only.
    ///
    /// It is the time on the clock, so it also measures how busy the machine is, and it is set
    /// a hundred times what the longest such test takes alone so that it does not: what fails a
    /// search that is not linear is ``isLinear``.
    static let backstop = TimeLimitTrait.Duration.minutes(15)

    /// The power of the size that the cost grows as: 1 where it doubles as the size does, 2 where
    /// it is four times as much.
    ///
    /// Infinite where the small input took no time that the clock could see, so that a measure
    /// too small to mean anything fails and does not pass.
    var exponent: Double {
        guard small.time > 0, large.time > 0, small.size > 0, large.size > small.size else {
            return .infinity
        }
        return log(large.time / small.time) / log(Double(large.size) / Double(small.size))
    }

    /// Whether the cost grows as a linear search's does.
    var isLinear: Bool { exponent < Self.linearLimit }

    var description: String {
        let power = String(format: "%.2f", exponent)
        let times = String(format: "%.4f s and %.4f s", small.time, large.time)
        return "cost grows as size to the \(power): \(small.size) and \(large.size) took \(times)"
    }

    /// The processor time the calling thread has used, in seconds.
    ///
    /// It counts the thread's own work, in user and in system mode, and nothing of the other
    /// threads of the process or the machine.
    static func threadTime() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9
    }

    /// Decides which sizes to run and how often, and reads the growth from the times they took.
    ///
    /// This is the whole rule of ``measure(small:large:input:work:)`` with the clock left out:
    /// `time` runs the work once on the input of a size and says how long it took, so the rule
    /// is tested with numbers alone (`CostGrowthTests`).
    ///
    /// A time can only be too long (the thread ran on a slower core, or its caches were cold),
    /// never too short, so the least of a few runs is the measure of a size, and one run of the
    /// large input that shows linear growth settles it: the large input is run until one does,
    /// ``repeats`` times at most.
    ///
    /// A third input, as much smaller than `small` as `small` is than `large`, is measured
    /// first. Where the cost from it to `small` is already not linear, that growth is the
    /// answer and the large input is not run (unless the third took less than ``leastTime``).
    /// A search that fits its run again for each stroke is told there, where the large input
    /// would take it hours. No size is run again once its runs have taken ``patience``.
    ///
    /// What is told: with the large input sixteen times the small one, a cost with a linear
    /// part and a square part fails where the square part is four times the linear part or
    /// more at the larger of the two sizes compared. A square part slighter than that at
    /// `large` (a cheap copy of the run for each stroke, beside a costly step for each) passes,
    /// and the sizes of a test are chosen large enough that the faults it names do not.
    ///
    /// - Parameters:
    ///   - small: The size of the smaller input.
    ///   - large: The size of the larger input.
    ///   - time: Runs the work once on the input of a size, and gives the time it took in
    ///     seconds.
    /// - Returns: The growth from `small` to `large`, or from the third size to `small` where
    ///   that was not linear and the large input was not run.
    static func growth(small: Int, large: Int, time: (Int) -> Double) -> CostGrowth {
        /// The least time of `size` over its runs, which stop when `settled` says so.
        func least(_ size: Int, until settled: (Double) -> Bool) -> Double {
            var best = time(size)
            var runs = 1
            var used = best
            while !settled(best), runs < repeats, used < patience {
                let next = time(size)
                best = min(best, next)
                runs += 1
                used += next
            }
            return best
        }
        let smallest = max(1, small / max(2, large / max(1, small)))
        // The two smaller sizes are each the start of a growth, so neither is settled by one
        // run: a start that is too long would hide a cost that is not linear.
        let first = least(smallest) { _ in false }
        let middle = least(small) { _ in false }
        var growth = CostGrowth(
            small: Sample(size: smallest, time: first), large: Sample(size: small, time: middle))
        guard growth.isLinear || first < leastTime else { return growth }
        growth = CostGrowth(
            small: Sample(size: small, time: middle), large: Sample(size: large, time: .infinity))
        growth.large.time = least(large) {
            growth.large.time = $0
            return growth.isLinear
        }
        return growth
    }

    /// Measures how the processor time of `work` grows from an input of size `small` to one of
    /// size `large`, on the calling thread.
    ///
    /// The sizes run, and how often, are ``growth(small:large:time:)``'s. Each input is made
    /// once, before it is first run, and making it is not part of the measure.
    /// `work` must do all its work on the thread that calls it.
    ///
    /// - Parameters:
    ///   - small: The size of the smaller input.
    ///   - large: The size of the larger input, sixteen times `small` for ``linearLimit`` to
    ///     have the room its comment gives.
    ///   - input: Makes the input of a size.
    ///   - work: The work to measure.
    /// - Returns: The growth, and what `work` gave for each input the last time it ran: nothing
    ///   for the large one where it was not run.
    static func measure<Input, Output>(
        small: Int, large: Int, input: (Int) -> Input, work: (Input) -> Output
    ) -> (growth: CostGrowth, outputs: (small: Output, large: Output?)) {
        var inputs: [Int: Input] = [:]
        var outputs: [Int: Output] = [:]
        let growth = growth(small: small, large: large) { size in
            let made = inputs[size] ?? input(size)
            inputs[size] = made
            let began = threadTime()
            let output = work(made)
            let took = threadTime() - began
            outputs[size] = output
            return took
        }
        // The rule always runs the small input, so the work is not run again here.
        return (growth, (outputs[small] ?? work(input(small)), outputs[large]))
    }
}
