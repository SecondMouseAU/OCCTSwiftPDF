import Foundation
import Testing

/// The rule that reads a cost at two sizes as linear or not, and a real measure of each kind.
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

    /// Sums over `values` once, or once for each of them.
    static func sum(_ values: [Double], squared: Bool) -> Double {
        var total = 0.0
        for value in values {
            if squared {
                for other in values { total += value * other }
            } else {
                total += value.squareRoot()
            }
        }
        return total
    }

    @Test("work that is linear measures as linear and work that is quadratic does not")
    func measures() {
        func values(_ count: Int) -> [Double] { (0..<count).map(Double.init) }
        let linear = CostGrowth.measure(
            small: 500_000, large: 8_000_000, input: values,
            work: { Self.sum($0, squared: false) })
        #expect(linear.growth.isLinear, "\(linear.growth)")
        #expect((linear.outputs.large ?? 0) > linear.outputs.small)
        // Told at the two smaller sizes, 250 and 4,000, so the largest is not run.
        let quadratic = CostGrowth.measure(
            small: 4_000, large: 64_000, input: values, work: { Self.sum($0, squared: true) })
        #expect(!quadratic.growth.isLinear, "\(quadratic.growth)")
        #expect(quadratic.growth.large.size == 4_000 && quadratic.outputs.large == nil)
    }
}
