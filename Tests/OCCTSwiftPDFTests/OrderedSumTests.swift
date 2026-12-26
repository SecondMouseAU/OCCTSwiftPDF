import Testing
import TypedScoring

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
        // Three outcomes of a truth line and three landings of a recovered line, with the
        // lengths in each of their six orders: the dictionary's own order is not the test's
        // to choose, so the totals are asked against the one sum they may be.
        let outcomes: [RecallOutcome] = [.recovered(.line), .recovered(.arc), .missed]
        let landings: [Landing] = [.right, .wrong(.circle), .nothingInView]
        let expected = (0.1 + 0.2) + 0.3
        for order in Self.orders(of: Self.lengths) {
            var score = PairScore()
            for (outcome, length) in zip(outcomes, order) {
                score.recall[.line, default: [:]][outcome] = length
            }
            for (landing, length) in zip(landings, order) {
                score.precision[.line, default: [:]][landing] = length
            }
            // Furniture is not scored, so it is in neither sum.
            score.precision[.line, default: [:]][.furniture] = 5
            #expect(score.truthLength(.line) == expected)
            #expect(score.scoredLength(.line) == expected)
            #expect(score.share(.line) { _ in true } == 1)
            // What is not right: the two other lengths, the lesser first.
            let others = order.enumerated().filter { $0.offset != 0 }.map(\.element).sorted()
            #expect(score.falseLength(.line) == others[0] + others[1])
        }
    }
}
