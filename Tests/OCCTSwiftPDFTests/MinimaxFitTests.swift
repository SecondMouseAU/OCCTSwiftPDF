import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The fit that makes the largest error least, against cases worked by hand.
@Suite("Minimax fit")
struct MinimaxFitTests {
    @Test("the best constant for some values is midway between the least and the greatest")
    func constant() throws {
        let values = [0.0, 1, 3, 2.5, -1]
        let rows = [Double](repeating: 1, count: values.count)
        let error = try #require(MinimaxFit.leastError(rows: rows, columns: 1, values: values))
        #expect(abs(error - 2) < 1e-12)
    }

    @Test("the best line through three points is half the middle one's height off each")
    func line() throws {
        // (0, 0), (1, 1) and (2, 0): the line of height a half leaves a half at each, with
        // the signs turn about, and no line leaves less.
        let rows: [Double] = [1, 0, 1, 1, 1, 2]
        let error = try #require(
            MinimaxFit.leastError(rows: rows, columns: 2, values: [0, 1, 0]))
        #expect(abs(error - 0.5) < 1e-12)
        // A fourth point on that line changes nothing, and one a whole step above it does.
        let on = try #require(
            MinimaxFit.leastError(rows: rows + [1, 3], columns: 2, values: [0, 1, 0, 0.5]))
        #expect(abs(on - 0.5) < 1e-12)
        let off = try #require(
            MinimaxFit.leastError(rows: rows + [1, 1], columns: 2, values: [0, 1, 0, 2.5]))
        #expect(abs(off - 1.25) < 1e-12)
    }

    @Test("equations that some unknowns meet exactly leave nothing")
    func exact() throws {
        // y = 3 - 2 x + 0.5 x^2 at seven places.
        var rows: [Double] = []
        var values: [Double] = []
        for index in 0..<7 {
            let x = Double(index) - 3
            rows += [1, x, x * x]
            values.append(3 - 2 * x + 0.5 * x * x)
        }
        let error = try #require(MinimaxFit.leastError(rows: rows, columns: 3, values: values))
        #expect(error < 1e-9)
        // One value moved: the fit of least squares is no longer the best, and the largest
        // error it leaves is more than the least there is.
        values[3] += 0.8
        let moved = try #require(MinimaxFit.leastError(rows: rows, columns: 3, values: values))
        let normal = try #require(Self.leastSquaresWorst(rows: rows, columns: 3, values: values))
        #expect(moved > 0.05 && moved < normal - 1e-6)
    }

    /// The largest error of the fit of least squares.
    static func leastSquaresWorst(rows: [Double], columns: Int, values: [Double]) -> Double? {
        var normal = [Double](repeating: 0, count: columns * columns)
        var right = [Double](repeating: 0, count: columns)
        for k in values.indices {
            for i in 0..<columns {
                right[i] += rows[k * columns + i] * values[k]
                for j in 0..<columns {
                    normal[i * columns + j] += rows[k * columns + i] * rows[k * columns + j]
                }
            }
        }
        guard let solved = DenseSolve.cholesky(normal, count: columns, rhs: [right])?.first
        else { return nil }
        var worst = 0.0
        for k in values.indices {
            var value = -values[k]
            for i in 0..<columns { value += rows[k * columns + i] * solved[i] }
            worst = max(worst, abs(value))
        }
        return worst
    }

    /// The least largest error of a fit of two unknowns, the slow way: it is the greatest,
    /// over every three of the equations, of the least error those three alone allow, which
    /// is the weights that cancel their rows times their values, over the sum of the weights.
    static func bruteForce(rows: [Double], values: [Double]) -> Double {
        var greatest = 0.0
        let count = values.count
        for a in 0..<count {
            for b in (a + 1)..<count {
                for c in (b + 1)..<count {
                    let p = SIMD3(rows[2 * a], rows[2 * b], rows[2 * c])
                    let q = SIMD3(rows[2 * a + 1], rows[2 * b + 1], rows[2 * c + 1])
                    let weights = SIMD3(
                        p.y * q.z - p.z * q.y, p.z * q.x - p.x * q.z, p.x * q.y - p.y * q.x)
                    let sum = abs(weights.x) + abs(weights.y) + abs(weights.z)
                    guard sum > 1e-9 else { continue }
                    let level =
                        abs(weights.x * values[a] + weights.y * values[b] + weights.z * values[c])
                        / sum
                    greatest = max(greatest, level)
                }
            }
        }
        return greatest
    }

    @Test("two unknowns the equations do not tell apart are fitted as one")
    func dependent() throws {
        // The second column is the first again: the line of the test above, with a column
        // of ones twice.
        let rows: [Double] = [1, 1, 0, 1, 1, 1, 1, 1, 2]
        let error = try #require(
            MinimaxFit.leastError(rows: rows, columns: 3, values: [0, 1, 0]))
        #expect(abs(error - 0.5) < 1e-12)
        // Fewer equations than unknowns are met exactly.
        let few = try #require(
            MinimaxFit.leastError(rows: [1, 0, 1, 1], columns: 2, values: [4, 9]))
        #expect(few < 1e-12)
    }

    @Test("the error is the greatest that any three equations force, on random equations")
    func againstEveryThree() throws {
        var state: UInt64 = 94
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53) - 0.5
        }
        var compared = 0
        for count in [3, 4, 6, 9, 30, 60] {
            for _ in 0..<5 {
                var rows: [Double] = []
                var values: [Double] = []
                for _ in 0..<count {
                    rows += [1, next()]
                    values.append(next())
                }
                let error = try #require(
                    MinimaxFit.leastError(rows: rows, columns: 2, values: values))
                let slow = Self.bruteForce(rows: rows, values: values)
                #expect(slow > 1e-4 && abs(error - slow) < 1e-10, "\(count): \(error) \(slow)")
                let normal = try #require(
                    Self.leastSquaresWorst(rows: rows, columns: 2, values: values))
                #expect(error <= normal + 1e-12)
                compared += 1
            }
        }
        #expect(compared == 30)
    }

    @Test("a value or a coefficient that is no number gives nothing, not an error of nothing")
    func notFinite() {
        // A NaN compares false with everything: no column would enter, the programme would
        // end where it began, and an error of nothing would read as a fit.
        let rows: [Double] = [1, 0, 1, 1, 1, 2]
        #expect(MinimaxFit.leastError(rows: rows, columns: 2, values: [0, 1, 2]) != nil)
        #expect(MinimaxFit.leastError(rows: rows, columns: 2, values: [0, .nan, 2]) == nil)
        #expect(MinimaxFit.leastError(rows: rows, columns: 2, values: [0, .infinity, 2]) == nil)
        var bad = rows
        bad[3] = .nan
        #expect(MinimaxFit.leastError(rows: bad, columns: 2, values: [0, 1, 2]) == nil)
    }

    @Test("no equations, or coefficients that do not match them, give nothing")
    func malformed() {
        #expect(MinimaxFit.leastError(rows: [], columns: 2, values: []) == nil)
        #expect(MinimaxFit.leastError(rows: [1, 2, 3], columns: 2, values: [1, 2]) == nil)
        #expect(MinimaxFit.leastError(rows: [1, 2], columns: 0, values: [1, 2]) == nil)
    }
}
