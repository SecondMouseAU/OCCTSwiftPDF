// MinimaxFit.swift
// OCCTSwiftPDF
//
// The fit of a linear model that makes the largest error least (Chebyshev's), which is what
// answers whether some value of the unknowns puts every equation within a bound: rounding to
// a grid moves a coordinate by up to half a step, and by no more. It is a linear programme,
// solved through its dual, which has one row for each unknown and one more, by the simplex
// method on a tableau of those few rows.

import Foundation

enum MinimaxFit {
    /// The least `t` for which some `x` leaves every equation `rows[k] . x = values[k]` within
    /// `t`, where `rows` holds `columns` coefficients for each of `values`, row after row.
    ///
    /// It is exact to rounding error, not an iteration that stops near the answer: at the
    /// end one more unknown than there are (or fewer, where the equations do not tell the
    /// unknowns apart) of the equations are off by `t`, with signs no `x` can better.
    ///
    /// Returns `nil` for no equations, a number of coefficients that is not `columns` for
    /// each, a coefficient or a value that is not a finite number, or a programme that did
    /// not end within its limit of steps.
    static func leastError(rows: [Double], columns: Int, values: [Double]) -> Double? {
        let count = values.count
        guard count > 0, columns > 0, rows.count == count * columns,
            rows.allSatisfy(\.isFinite), values.allSatisfy(\.isFinite)
        else { return nil }
        // The dual: weights u and w, none negative, one of each for an equation, that sum to
        // one and whose differences are orthogonal to each column; the most of the
        // differences times the values. One row for each column, then the row of the sum.
        let height = columns + 1
        let structural = 2 * count
        let width = structural + height + 1
        let last = width - 1
        var table = [Double](repeating: 0, count: height * width)
        for k in 0..<count {
            for i in 0..<columns {
                table[i * width + 2 * k] = rows[k * columns + i]
                table[i * width + 2 * k + 1] = -rows[k * columns + i]
            }
            table[columns * width + 2 * k] = 1
            table[columns * width + 2 * k + 1] = 1
        }
        for i in 0..<height { table[i * width + structural + i] = 1 }
        table[columns * width + last] = 1
        var basis = (0..<height).map { structural + $0 }
        var scale = 1.0
        for value in values { scale = max(scale, abs(value)) }
        for value in rows { scale = max(scale, abs(value)) }
        let epsilon = 1e-11 * scale

        // The reduced costs of `cost`, which has a value for each column of the table.
        func reduced(_ cost: [Double]) -> [Double] {
            var row = cost + [0]
            for i in 0..<height where cost[basis[i]] != 0 {
                let weight = cost[basis[i]]
                for j in 0..<width { row[j] -= weight * table[i * width + j] }
            }
            return row
        }

        func pivot(_ row: Int, _ column: Int, _ costs: inout [Double]) {
            let divisor = table[row * width + column]
            for j in 0..<width { table[row * width + j] /= divisor }
            for i in 0..<height where i != row {
                let factor = table[i * width + column]
                guard factor != 0 else { continue }
                for j in 0..<width { table[i * width + j] -= factor * table[row * width + j] }
            }
            let factor = costs[column]
            if factor != 0 {
                for j in 0..<width { costs[j] -= factor * table[row * width + j] }
            }
            basis[row] = column
        }

        // Raises the objective whose reduced costs are `costs` over the first `entering`
        // columns until none raises it; `false` if the limit of steps ran out.
        func solve(_ costs: inout [Double], entering: Int) -> Bool {
            let limit = 50 * height + 20 * count
            var stalled = 0
            for _ in 0..<limit {
                // The steepest column, or the first that rises once the steps stop gaining
                // (Bland's rule, under which the method cannot go round).
                var column = -1
                var best = epsilon
                for j in 0..<entering where costs[j] > best {
                    column = j
                    if stalled > 2 * height { break }
                    best = costs[j]
                }
                guard column >= 0 else { return true }
                var row = -1
                var least = Double.infinity
                for i in 0..<height where table[i * width + column] > epsilon {
                    let ratio = table[i * width + last] / table[i * width + column]
                    let tied = ratio <= least && row >= 0 && basis[i] < basis[row]
                    if ratio < least - 1e-15 || tied {
                        least = ratio
                        row = i
                    }
                }
                guard row >= 0 else { return false }
                stalled = least > 1e-13 ? 0 : stalled + 1
                pivot(row, column, &costs)
            }
            return false
        }

        // First a set of weights that meets the rows at all: the columns added for it, one a
        // row, are driven out.
        var cost = [Double](repeating: 0, count: width - 1)
        for j in structural..<(width - 1) { cost[j] = -1 }
        var costs = reduced(cost)
        guard solve(&costs, entering: structural) else { return nil }
        for i in 0..<height where basis[i] >= structural {
            guard abs(table[i * width + last]) <= 1e-7 else { return nil }
            // Still there at nothing: the column of the equations with the most in the row
            // takes its place, the division being by that, and where the row has nothing
            // (to the rounding of the steps so far) it says nothing the others do not.
            var column = -1
            var most = 1e-9 * scale
            for j in 0..<structural where abs(table[i * width + j]) > most {
                most = abs(table[i * width + j])
                column = j
            }
            if column >= 0 { pivot(i, column, &costs) }
        }
        cost = [Double](repeating: 0, count: width - 1)
        for k in 0..<count {
            cost[2 * k] = values[k]
            cost[2 * k + 1] = -values[k]
        }
        costs = reduced(cost)
        guard solve(&costs, entering: structural) else { return nil }
        // What is left in the last place is less the objective.
        return max(0, -costs[last])
    }
}
