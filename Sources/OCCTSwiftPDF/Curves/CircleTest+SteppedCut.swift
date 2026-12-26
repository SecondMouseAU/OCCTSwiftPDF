// CircleTest+SteppedCut.swift
// OCCTSwiftPDF
//
// Whether the vertices of a whole turn are a circle that a driver cut and rounded to the grid.
// A driver steps round the circle by one angle, writes each place to the nearest point of the
// grid, and closes the stroke: so a vertex is within half a step of the grid, in x and in y,
// of its place, and no further. That is a bound and not a distribution, and it holds wherever
// the centre is on the grid, where the errors of rounding repeat round the turn and no chi
// square is theirs.

import Foundation

extension CircleTest {
    /// How near the vertices of a run that goes all the way round are to a circle cut in steps
    /// of one angle.
    struct SteppedCut: Sendable {
        /// The vertices that were read.
        var points: Int
        /// How far the farthest vertex is, in x or in y, from its place on such a circle, at
        /// the best centre, radius and first angle for the step of ``parts``.
        ///
        /// Where ``isRounding`` holds it is that of the first step found to meet the bound,
        /// which need not be the least there is; otherwise it is the least the search saw,
        /// and no step leaves less than the bound.
        var worst: Double
        /// The turn over the step at ``worst``: as many as the vertices where the cut is even.
        var parts: Double
        /// Half a step of the grid, and ``slack``.
        var bound: Double
        /// The linear programmes that were solved, one for each step tried.
        var programmes = 0

        /// Whether the vertices are such a circle rounded to the grid.
        var isRounding: Bool { worst <= bound }

        /// What is allowed over half a step, as a fraction of the step, for the arithmetic.
        ///
        /// A coordinate is the writer's decimal number times the page's matrix, and the step
        /// is read from the coordinates, so neither is exact to the last place. It is no
        /// tolerance of the shape.
        static let slack = 1e-6
        /// How far a change of the step moves a vertex, as a fraction of the grid's step,
        /// under which the search over the step looks no closer.
        static let resolution = 1e-4
        /// The most steps that are tried: a guard on the time, which no stroke has come near.
        ///
        /// The strokes of the paired sheets and of the studies take 1 to some 300.
        static let mostProgrammes = 20_000

        /// Reads `points`, the distinct vertices of a run in the order drawn.
        ///
        /// The place of vertex `i` on a circle about `c`, cut from an angle `t` in steps of
        /// `d`, is `c + r (cos(t + i d), sin(t + i d))`. With `a = r cos t` and `b = r sin t`
        /// that is linear in `c`, `a` and `b`, so for one `d` the least of the largest error
        /// is a linear programme (``MinimaxFit``). The step is searched: a change of it moves
        /// no vertex by more than the radius times the number of steps times the change, so a
        /// stretch of steps whose middle is further over the bound than that holds none
        /// that meets it, and the others are halved.
        ///
        /// With `closed` the run's last point was its first again and is not in `points`. The
        /// chord that closes it is what the steps leave of the turn, more than nothing and no
        /// more than a step; or the driver made one vertex more, which the rounding put on the
        /// first, and the chord that closes it is that step and what is left. Without, the run
        /// ends within a step short of its start, or within ``ArcRecovery/overdraw`` of it on
        /// either side.
        ///
        /// Returns `nil` for fewer than six points, no grid, a programme that did not end, or
        /// more steps than ``mostProgrammes``. Six is a floor and not where the question
        /// begins to say something: the centre, the radius, the first angle and the step are
        /// five unknowns, which two points always fit and three or more need not, and the
        /// callers ask of no fewer than seven chords.
        static func of(_ points: [SIMD2<Double>], closed: Bool, grid: Double) -> Self? {
            let count = points.count
            guard count >= 6, grid > 0 else { return nil }
            var mean = SIMD2<Double>(0, 0)
            var area = 0.0
            for (index, point) in points.enumerated() {
                mean += point
                let next = points[(index + 1) % count]
                area += point.x * next.y - next.x * point.y
            }
            mean /= Double(count)
            var width = 0.0
            for point in points {
                let d = point - mean
                width = max(width, (d.x * d.x + d.y * d.y).squareRoot())
            }
            let way: Double = area >= 0 ? 1 : -1
            let turn = 2 * Double.pi
            let bound = grid * (0.5 + slack)
            // No circle within the bound of these vertices has a larger radius: its places
            // go round it, so two of them are nearly a diameter apart.
            let radius = (width + 2.0.squareRoot() * bound) / cos(.pi / Double(count - 1))
            var found = Self(points: count, worst: .infinity, parts: Double(count), bound: bound)

            // The least of the largest error at a step, with `extra` for one vertex more that
            // is rounded onto the first.
            func error(at step: Double, extra: Bool) -> Double? {
                let places = extra ? count + 1 : count
                var rows: [Double] = []
                var values: [Double] = []
                rows.reserveCapacity(8 * places)
                values.reserveCapacity(2 * places)
                for index in 0..<places {
                    let angle = way * step * Double(index)
                    let point = points[index % count]
                    rows += [1, 0, cos(angle), -sin(angle)]
                    values.append(point.x - mean.x)
                    rows += [0, 1, sin(angle), cos(angle)]
                    values.append(point.y - mean.y)
                }
                found.programmes += 1
                guard found.programmes <= mostProgrammes else { return nil }
                return MinimaxFit.leastError(rows: rows, columns: 4, values: values)
            }

            // Whether a step from `low` to `high` meets the bound; `nil` where a programme
            // did not end.
            func search(_ low: Double, _ high: Double, extra: Bool) -> Bool? {
                let moved = radius * Double(extra ? count : count - 1)
                // The even cut first, which is the one a driver most often makes.
                guard let first = error(at: extra ? high : low, extra: extra) else { return nil }
                if first < found.worst {
                    found.worst = first
                    found.parts = turn / (extra ? high : low)
                }
                if first <= bound { return true }
                var cells = [(low, high)]
                while let (from, to) = cells.popLast() {
                    let middle = (from + to) / 2
                    guard let worst = error(at: middle, extra: extra) else { return nil }
                    if worst < found.worst {
                        found.worst = worst
                        found.parts = turn / middle
                    }
                    if worst <= bound { return true }
                    let reach = moved * (to - from) / 2
                    if worst - reach > bound || reach < resolution * grid { continue }
                    cells.append((from, middle))
                    cells.append((middle, to))
                }
                return false
            }

            let even = turn / Double(count)
            if closed {
                guard let met = search(even, turn / Double(count - 1), extra: false) else {
                    return nil
                }
                if !met, search(turn / Double(count + 1), even, extra: true) == nil { return nil }
            } else {
                // A run counts as going all the way round from that much short of a turn.
                let least = min(even, (turn - ArcRecovery.overdraw) / Double(count - 1))
                let most = (turn + ArcRecovery.overdraw) / Double(count - 1)
                if search(least, most, extra: false) == nil { return nil }
            }
            return found
        }
    }
}
