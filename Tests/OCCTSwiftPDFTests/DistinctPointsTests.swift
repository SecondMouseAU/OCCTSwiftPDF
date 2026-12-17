import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The repeated vertices a writer leaves in a chain, taken out before a fit or a test reads it.
@Suite("Distinct points")
struct DistinctPointsTests {
    typealias P = SIMD2<Double>

    @Test("a point that repeats the one before is left out, and the first is kept")
    func repeats() {
        let points: [P] = [P(0, 0), P(0, 0), P(1, 0), P(1, 0), P(1, 0), P(2, 1), P(2, 1)]
        let kept = DistinctPoints.of(points)
        #expect(kept.points == [P(0, 0), P(1, 0), P(2, 1)])
        #expect(kept.dropped == 4)
        #expect(DistinctPoints.indices(points) == [0, 2, 5])
    }

    @Test("rounding of arithmetic is a repeat, a step of a writer's grid is not")
    func tolerance() {
        let grid = 0.0212
        let points: [P] = [P(5, 5), P(5 + 1e-12, 5 - 1e-12), P(5 + grid, 5), P(5 + 2 * grid, 5)]
        #expect(DistinctPoints.indices(points) == [0, 2, 3])
    }

    @Test("a drift of small steps is not taken for repeats of the first point")
    func drift() {
        // Each step is half the tolerance, so each is near the one before; against the last one
        // kept they add up, and the point that has moved a whole tolerance is kept.
        let step = DistinctPoints.coincidence / 2
        let points = (0..<8).map { P(Double($0) * step, 0) }
        let kept = DistinctPoints.indices(points)
        #expect(kept.count > 1)
        #expect(kept.first == 0)
    }

    @Test("no points, one point, and all the same point")
    func edges() {
        #expect(DistinctPoints.indices([]).isEmpty)
        #expect(DistinctPoints.of([P(3, 4)]).points == [P(3, 4)])
        let same = [P](repeating: P(3, 4), count: 6)
        #expect(DistinctPoints.of(same).points == [P(3, 4)])
        #expect(DistinctPoints.of(same).dropped == 5)
    }
}
