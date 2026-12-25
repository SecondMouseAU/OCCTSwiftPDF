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

    /// Measures how the cost of `work` grows from an input of size `small` to one of size
    /// `large`, on the calling thread.
    ///
    /// The inputs are made before they are run and are not part of the measure. A time can only
    /// be too long (the thread ran on a slower core, or its caches were cold), never too short,
    /// so the least of a few runs is the measure of a size, and one run of the large input that
    /// shows linear growth settles it: the large input is run until one does, ``repeats`` times
    /// at most.
    ///
    /// A third input, as much smaller than `small` as `small` is than `large`, is measured
    /// first. Where the cost from it to `small` is already not linear, that growth is the
    /// answer and the large input is not run (unless the third took less than ``leastTime``).
    /// A search that fits its run again for each stroke is told there, where the large input
    /// would take it hours; one whose square term is slight (a copy of the run for each stroke)
    /// shows only at the large size, and can afford it. A cost that is not linear is run at the
    /// size that shows it ``repeats`` times, or for ``patience``, before it fails.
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
        func time(_ input: Input) -> (time: Double, output: Output) {
            let began = threadTime()
            let output = work(input)
            return (threadTime() - began, output)
        }
        /// Runs `input` until `settled` says its least time will do, `repeats` times at most
        /// and for no longer than `patience`.
        func least(
            _ input: Input, until settled: (Double) -> Bool
        ) -> (time: Double, output: Output) {
            var best = time(input)
            var runs = 1
            var used = best.time
            while !settled(best.time), runs < repeats, used < patience {
                let next = time(input)
                best = (min(best.time, next.time), next.output)
                runs += 1
                used += next.time
            }
            return best
        }
        let smallest = max(1, small / max(2, large / max(1, small)))
        let inputs = (first: input(smallest), small: input(small))
        // The two smaller sizes are each the start of a growth, so neither is settled by one
        // run: a start that is too long would hide a cost that is not linear.
        let first = least(inputs.first) { _ in false }
        let middle = least(inputs.small) { _ in false }
        var growth = CostGrowth(
            small: Sample(size: smallest, time: first.time),
            large: Sample(size: small, time: middle.time))
        guard growth.isLinear || first.time < leastTime else {
            return (growth, (middle.output, nil))
        }
        growth = CostGrowth(
            small: Sample(size: small, time: middle.time),
            large: Sample(size: large, time: .infinity))
        let last = least(input(large)) {
            growth.large.time = min(growth.large.time, $0)
            return growth.isLinear
        }
        growth.large.time = last.time
        return (growth, (middle.output, last.output))
    }
}
