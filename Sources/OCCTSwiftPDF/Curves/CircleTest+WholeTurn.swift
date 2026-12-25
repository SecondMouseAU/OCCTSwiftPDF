// CircleTest+WholeTurn.swift
// OCCTSwiftPDF
//
// What a whole turn shows that a piece of one does not. A shape with corners or two axes leaves
// its best circle a few times a turn, and a driver that cut a circle spread its vertices evenly
// round it; over a whole turn both are told from the noise of the rounding.

import Foundation

extension CircleTest {
    /// What the vertices of a closed run, once round, say of the circle fitted to them.
    ///
    /// Three statistics, each a chi square under the noise the test assumes (independent errors
    /// of `sigma` in each coordinate), and each held to its 1 per cent point. A circle that a
    /// driver cut and rounded, its centre anywhere between the grid's points, fails one of
    /// the three 1 to 3 times in 100, and is then left to the search, as every closed run
    /// was before.
    ///
    /// The errors of rounding are not independent where the centre is on a point of the grid
    /// or half a step from one: they repeat with the grid's symmetry, which is a harmonic.
    /// Such a circle is refused far more often, by its size and how the first vertex falls:
    /// 0 to 28 in 100 centred on a point (sizes of 5 to 20 steps in radius), and up to 42
    /// centred half a step off. The experiment page has the table.
    struct WholeTurn: Sendable {
        /// The lowest and the highest harmonic of the radial residual that are read.
        static let orders = 2...4

        /// The distinct vertices.
        var points: Int
        /// The harmonics of ``orders`` of the radial residuals together: two degrees of freedom
        /// for each.
        ///
        /// An oval leaves its best circle twice a turn, a rounded triangle three times and a
        /// rounded square four. The first harmonic is the centre's, which the fit took.
        var harmonics: Double
        /// The sum of the squares of the radial residuals over `sigma` squared: the points
        /// less three degrees of freedom, the circle having taken three.
        var residual: Double
        /// The sum of the squares of what the vertices are off an even division of the turn,
        /// along the circle, over `sigma` squared: the points less three degrees of freedom.
        ///
        /// The phase of the division and the first harmonic, which is what an error in the
        /// centre gives, are taken out first. A stroke with straight sides between rounded
        /// corners can be within the rounding of a circle radially (a square of half-side 5
        /// steps with corners of radius 3.5 is 0.3 of a step off one), and is not along it:
        /// a side is one long chord between runs of short ones.
        var evenness: Double

        /// Whether none of the three is significant at 1 per cent.
        var isRound: Bool {
            harmonics < Self.limit(degrees: 2 * Self.orders.count)
                && residual < Self.limit(degrees: points - 3)
                && evenness < Self.limit(degrees: points - 3)
        }

        /// The 1 per cent point of chi square with `degrees` degrees of freedom, by Wilson and
        /// Hilferty's cube-root approximation.
        ///
        /// Within 0.3 per cent of the tabulated point from six degrees up (16.84 for 16.81 at
        /// six, 26.25 for 26.22 at twelve).
        static func limit(degrees: Int) -> Double {
            let v = Double(max(degrees, 1))
            let term = 1 - 2 / (9 * v) + 2.3263 * (2 / (9 * v)).squareRoot()
            return v * term * term * term
        }

        /// Reads `points`, the distinct vertices of a closed run in the order drawn and the
        /// first not repeated at the end, about `circle`, which was fitted to them.
        ///
        /// Returns `nil` for fewer than nine points, which leave the highest harmonic unread,
        /// or no noise.
        static func of(_ points: [SIMD2<Double>], about circle: Circle, sigma: Double) -> Self? {
            let count = points.count
            guard count > 2 * orders.upperBound, sigma > 0, circle.radius > 0 else { return nil }
            let variance = sigma * sigma
            var angles = points.map { atan2($0.y - circle.centre.y, $0.x - circle.centre.x) }
            let residuals = points.map { circle.deviation(of: $0) }
            var harmonics = 0.0
            for order in orders {
                harmonics += harmonic(order, of: residuals, at: angles) / variance
            }
            let residual = residuals.reduce(0) { $0 + $1 * $1 } / variance

            // Unwound, so that the angles run on round the turn one way.
            for index in 1..<count {
                while angles[index] - angles[index - 1] > .pi { angles[index] -= 2 * .pi }
                while angles[index] - angles[index - 1] < -.pi { angles[index] += 2 * .pi }
            }
            let direction: Double = angles[count - 1] >= angles[0] ? 1 : -1
            let turn = direction * 2 * .pi / Double(count)
            var along = angles.indices.map { circle.radius * (angles[$0] - turn * Double($0)) }
            let mean = along.reduce(0, +) / Double(count)
            along = along.map { $0 - mean }
            var cosine = 0.0
            var sine = 0.0
            for (offset, angle) in zip(along, angles) {
                cosine += offset * cos(angle)
                sine += offset * sin(angle)
            }
            cosine *= 2 / Double(count)
            sine *= 2 / Double(count)
            var evenness = 0.0
            for (offset, angle) in zip(along, angles) {
                let left = offset - cosine * cos(angle) - sine * sin(angle)
                evenness += left * left
            }
            return Self(
                points: count, harmonics: harmonics, residual: residual,
                evenness: evenness / variance)
        }

        /// The power of harmonic `order` in `residuals`, taken at `angles`: twice the squares
        /// of the sums of the residuals times the cosine, and times the sine, of `order` times
        /// the angle, over the number of points.
        ///
        /// Over the variance of one residual it is a chi square of two degrees of freedom,
        /// the residuals taken as independent and the points as spread evenly round the
        /// circle: each sum then has a variance of half the number of points times that of a
        /// residual. A residual of amplitude `a` at that harmonic gives the number of points
        /// times `a` squared over two.
        static func harmonic(_ order: Int, of residuals: [Double], at angles: [Double]) -> Double {
            guard !residuals.isEmpty else { return 0 }
            var cosine = 0.0
            var sine = 0.0
            for (residual, angle) in zip(residuals, angles) {
                cosine += residual * cos(Double(order) * angle)
                sine += residual * sin(Double(order) * angle)
            }
            return 2 * (cosine * cosine + sine * sine) / Double(residuals.count)
        }
    }
}
