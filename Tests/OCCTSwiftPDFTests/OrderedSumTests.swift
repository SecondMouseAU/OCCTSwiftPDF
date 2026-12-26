import Testing

@testable import TypedScoring

/// The lengths a score keeps by outcome add up to the same number whatever order a dictionary
/// gives them in, which differs from one run of the program to the next.
@Suite("Ordered sums")
struct OrderedSumTests {
    /// Lengths whose sum depends on the order they are added in: 0.6 one way and the next
    /// number above it the other.
    static let lengths = [0.1, 0.2, 0.3]

    /// Every order of `values`.
    static func orders(of values: [Double]) -> [[Double]] {
        guard values.count > 1 else { return [values] }
        return values.indices.flatMap { at -> [[Double]] in
            var rest = values
            let first = rest.remove(at: at)
            return orders(of: rest).map { [first] + $0 }
        }
    }

    @Test("lengths add to the same number in every order they can come in")
    func everyOrder() {
        let orders = Self.orders(of: Self.lengths)
        #expect(orders.count == 6)
        // Added as they come, which is what the scores did, the six orders give two numbers.
        #expect(Set(orders.map { $0.reduce(0, +) }).count == 2)
        #expect(Set(orders.map { $0.sumInOrder() }) == [(0.1 + 0.2) + 0.3])
    }

    @Test("a score's totals are those of its lengths from the least to the greatest")
    func totals() {
        // Each total is of three lengths, given to the same three keys in each of their six
        // orders. A dictionary of the same keys, filled in the same order, gives them back in
        // one order of its own through a run, whichever that is; so the six scores give their
        // values in all six orders, and a sum added as they come is the greater number for
        // some of them (`everyOrder`). The test does not depend on which.
        let outcomes: [RecallOutcome] = [.recovered(.line), .recovered(.arc), .missed]
        let wrong: [Landing] = [.wrong(.circle), .wrong(.arc), .wrong(.spline)]
        let unfounded: [Landing] = [.wrong(.circle), .nothingInView, .nothingOutside]
        let expected = (0.1 + 0.2) + 0.3
        for order in Self.orders(of: Self.lengths) {
            var score = PairScore()
            for (outcome, length) in zip(outcomes, order) {
                score.recall[.line, default: [:]][outcome] = length
            }
            #expect(score.truthLength(.line) == expected)
            #expect(score.share(.line) { _ in true } == 1)

            // On another kind: three kinds of truth, with what is right and what is on nothing
            // left out of the sum.
            score.precision[.line] = [.right: 7, .nothingInView: 11, .furniture: 5]
            for (landing, length) in zip(wrong, order) {
                score.precision[.line, default: [:]][landing] = length
            }
            #expect(score.wrongLength(.line) == expected)

            // Scored: all but the furniture. False: all but the furniture and what is right,
            // which here is three lengths, since two add to one number either way round.
            score.precision[.line] = [.furniture: 5]
            for (landing, length) in zip(unfounded, order) {
                score.precision[.line, default: [:]][landing] = length
            }
            #expect(score.scoredLength(.line) == expected)
            #expect(score.falseLength(.line) == expected)
            score.precision[.line, default: [:]][.right] = 0
            #expect(score.falseLength(.line) == expected)
        }
    }

    @Test("what one recovered curve lies on adds to the same number in every order")
    func lie() {
        // The two sums `PairScorer` compares with half a curve's length.
        let landings: [Landing] = [.right, .wrong(.circle), .wrong(.spline)]
        let supports: [Support] = [
            .truth(.spline), .truth(.circularSpline), .truth(.ellipticSpline),
        ]
        let expected = (0.1 + 0.2) + 0.3
        for order in Self.orders(of: Self.lengths) {
            var lie = PairScorer.Lie()
            lie.landings = [.furniture: 5, .nothingInView: 3, .nothingOutside: 2]
            lie.supports = [.truth(.line): 5, .nothing: 3, .mixed: 2, .furniture("frame"): 4]
            for (landing, length) in zip(landings, order) { lie.landings[landing] = length }
            for (support, length) in zip(supports, order) { lie.supports[support] = length }
            #expect(lie.onGeometry == expected)
            #expect(lie.onSplines == expected)
        }
    }
}
