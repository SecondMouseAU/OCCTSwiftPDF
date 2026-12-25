import Foundation
import Testing

/// The rule that reads a cost at two sizes as linear or not, the rule that says which sizes are
/// run and how often, and a real measure of work whose cost the test sets.
@Suite("Cost growth")
struct CostGrowthTests {
    static func growth(_ small: Double, _ large: Double) -> CostGrowth {
        CostGrowth(
            small: CostGrowth.Sample(size: 1_000, time: small),
            large: CostGrowth.Sample(size: 16_000, time: large))
    }

    @Test("the exponent is 1 for a cost that grows as the size, 2 for one that grows as its square")
    func exponent() {
        #expect(abs(Self.growth(0.01, 0.16).exponent - 1) < 1e-12)
        #expect(abs(Self.growth(0.01, 2.56).exponent - 2) < 1e-12)
        #expect(Self.growth(0.01, 0.16).isLinear)
        #expect(!Self.growth(0.01, 2.56).isLinear)
    }

    @Test("a large run four times too slow is still linear, a small one as slow still quadratic")
    func room() {
        // Sixteen times the size: the limit is a cost 64 times as much.
        #expect(Self.growth(0.01, 0.63).isLinear)
        #expect(!Self.growth(0.01, 0.65).isLinear)
        #expect(!Self.growth(0.039, 2.56).isLinear)
    }

    @Test("a measure too small for the clock to see is not linear")
    func nothingMeasured() {
        #expect(!Self.growth(0, 0.16).isLinear)
        #expect(!Self.growth(0, 0).isLinear)
        #expect(!Self.growth(0.01, 0).isLinear)
    }

    /// The growth the rule reads from scripted times, and the sizes it ran in order.
    ///
    /// The sizes are 100, 1,600 and 25,600. Each size gives its times in turn and then its last
    /// time again.
    static func ruled(_ times: [Int: [Double]]) -> (growth: CostGrowth, ran: [Int]) {
        var ran: [Int] = []
        let growth = CostGrowth.growth(small: 1_600, large: 25_600) { size in
            let script = times[size] ?? []
            let turn = ran.filter { $0 == size }.count
            ran.append(size)
            return script.isEmpty ? 0 : script[min(turn, script.count - 1)]
        }
        return (growth, ran)
    }

    static func runs(_ ran: [Int]) -> [Int] {
        [100, 1_600, 25_600].map { size in ran.filter { $0 == size }.count }
    }

    @Test("linear work runs each smaller size every time and the large size once")
    func linearRuns() {
        let (growth, ran) = Self.ruled([100: [0.001], 1_600: [0.016], 25_600: [0.256]])
        #expect(Self.runs(ran) == [5, 5, 1])
        #expect(ran == ran.sorted())
        #expect(growth.isLinear && growth.small.size == 1_600 && growth.large.size == 25_600)
        #expect(growth.small.time == 0.016 && growth.large.time == 0.256)
    }

    @Test("the least time of a size is its measure")
    func leastCounts() {
        let (growth, _) = Self.ruled([
            100: [0.004, 0.001, 0.002], 1_600: [0.05, 0.03, 0.016, 0.04], 25_600: [0.256],
        ])
        #expect(growth.small.time == 0.016 && growth.large.time == 0.256)
        // The smallest size's least time is what the small one is held against: 0.016 from
        // 0.004 would be linear growth and from 0.001 it still is, and 0.07 from 0.001 is not.
        let early = Self.ruled([100: [0.004, 0.001], 1_600: [0.07], 25_600: [0.256]])
        #expect(!early.growth.isLinear && early.growth.large.size == 1_600)
    }

    @Test("growth that is not linear at the smaller sizes is the answer, and the large is not run")
    func earlyStop() {
        let (growth, ran) = Self.ruled([100: [0.001], 1_600: [0.256], 25_600: [0.3]])
        #expect(Self.runs(ran) == [5, 5, 0])
        #expect(!growth.isLinear && growth.small.size == 100 && growth.large.size == 1_600)
        #expect(abs(growth.exponent - 2) < 1e-12)
    }

    @Test("a smallest size too short to measure does not stop the measure early")
    func tooShortToStop() {
        // Under the least time: the growth from it is not read, and the large size decides.
        let passing = Self.ruled([100: [0.0004], 1_600: [0.1024], 25_600: [1.6384]])
        #expect(Self.runs(passing.ran) == [5, 5, 1])
        #expect(passing.growth.isLinear && passing.growth.large.size == 25_600)
        let failing = Self.ruled([100: [0.0004], 1_600: [0.1024], 25_600: [10]])
        #expect(Self.runs(failing.ran) == [5, 5, 2])
        #expect(!failing.growth.isLinear && failing.growth.large.size == 25_600)
        // At the least time it is read.
        let read = Self.ruled([100: [0.0005], 1_600: [0.128], 25_600: [2]])
        #expect(Self.runs(read.ran) == [5, 5, 0])
    }

    @Test("a large run that is too slow is run again, until one shows linear growth")
    func runsAgain() {
        // The limit from 0.016 is 64 times as much, 1.024.
        let (growth, ran) = Self.ruled([
            100: [0.001], 1_600: [0.016], 25_600: [1.1, 1.03, 0.9, 0.5],
        ])
        #expect(Self.runs(ran) == [5, 5, 3])
        #expect(growth.isLinear && growth.large.time == 0.9)
    }

    @Test("a large size that never shows linear growth is run five times, and its least time kept")
    func repeatsEnd() {
        let (growth, ran) = Self.ruled([
            100: [0.001], 1_600: [0.016], 25_600: [1.5, 1.2, 1.1, 1.3, 1.4, 0.5],
        ])
        #expect(Self.runs(ran) == [5, 5, 5])
        #expect(!growth.isLinear && growth.large.time == 1.1)
    }

    @Test("a size is not run again once its runs have taken twenty seconds")
    func patienceEnds() {
        // The large size: 9 s and 12 s make 21 s.
        let large = Self.ruled([100: [0.001], 1_600: [0.016], 25_600: [9, 12, 0.2]])
        #expect(Self.runs(large.ran) == [5, 5, 2])
        #expect(!large.growth.isLinear && large.growth.large.time == 9)
        // The small size, which then stops the measure: one run of 25 s.
        let small = Self.ruled([100: [0.1], 1_600: [25, 1.6], 25_600: [25.6]])
        #expect(Self.runs(small.ran) == [5, 1, 0])
        #expect(!small.growth.isLinear)
        // The smallest size: 7 s three times.
        let smallest = Self.ruled([100: [7], 1_600: [112], 25_600: [1_792]])
        #expect(Self.runs(smallest.ran) == [3, 1, 1])
        #expect(smallest.growth.isLinear)
    }

    /// Keeps the calling thread at work until it has used `seconds` of processor time.
    ///
    /// The cost of work made of this is set by the test and not by the speed of the machine or
    /// the way the tests were built.
    static func use(_ seconds: Double) -> Int {
        let began = CostGrowth.threadTime()
        var turns = 0
        while CostGrowth.threadTime() - began < seconds { turns += 1 }
        return turns
    }

    @Test("work that is linear measures as linear and work that is quadratic does not")
    func measures() {
        // 100 microseconds for each of the size: 0.6 ms, 10 ms and 160 ms.
        let linear = CostGrowth.measure(
            small: 100, large: 1_600, input: { Double($0) }, work: { Self.use($0 * 100e-6) })
        #expect(linear.growth.isLinear, "\(linear.growth)")
        #expect(linear.growth.large.size == 1_600 && linear.outputs.large != nil)
        // 20 microseconds for each of the size squared: 0.72 ms and 200 ms, and the large
        // input, which would take 51 s, is not run.
        let quadratic = CostGrowth.measure(
            small: 100, large: 1_600, input: { Double($0) },
            work: { Self.use($0 * $0 * 20e-6) })
        #expect(!quadratic.growth.isLinear, "\(quadratic.growth)")
        #expect(quadratic.growth.large.size == 100 && quadratic.outputs.large == nil)
    }

    @Test("an input is made once, and the outputs are those of the small and the large input")
    func inputsAndOutputs() {
        var made: [Int] = []
        let measured = CostGrowth.measure(
            small: 100, large: 1_600,
            input: { size -> Int in
                made.append(size)
                return size
            },
            work: { size -> Int in
                _ = Self.use(Double(size) * 10e-6)
                return size
            })
        #expect(made == [6, 100, 1_600])
        #expect(measured.outputs.small == 100 && measured.outputs.large == 1_600)
    }
}
