// EllipseTest.swift
// OCCTSwiftPDF
//
// Whether a smooth stretch of curves or chords is an ellipse or an elliptical arc, and not a
// circle or some other curve. An ellipse is fitted directly, and the stretch is taken for one only
// if three things hold together: the ellipse leaves nothing a writer's rounding does not (against
// the file's noise for chords, within the tolerance of a circle for curves), the best circle
// leaves much more (the same noise, over the extra two parameters an ellipse has), and the arc
// sweeps enough of the ellipse to fix its shape. A circle is never an ellipse here, since the
// circle is tried first and an ellipse must be far from round; and a curve that is neither is
// not forced into one.

import Foundation

/// An ellipse or elliptical arc that a stretch of curves or chords is.
struct StretchEllipse: Sendable {
    var ellipse: Ellipse
    /// The parameter where the stretch starts and where it ends, counterclockwise as a DXF
    /// `ELLIPSE` has them, in radians; a whole ellipse runs from 0 to two pi.
    var startParameter: Double
    var endParameter: Double
    var isFull: Bool
    /// The parameter swept going the way the stretch was drawn, in radians, signed.
    var sweep: Double
    var maxResidual: Double
    var rmsResidual: Double
    /// The best circle's squared residuals less the ellipse's, over the noise squared: how much
    /// better the two extra parameters fit (the chi square of the improvement, two degrees of
    /// freedom, under a circle).
    var improvement: Double
    /// The chi square of what the ellipse leaves over the noise squared, and its degrees of
    /// freedom; `nil` for curves, whose sampled points are not independent measurements.
    var chiSquare: Double?
    var degreesOfFreedom: Int

    /// How far the stretch bows from the chord between its ends, in millimetres on the paper.
    ///
    /// An arc of under half a turn of its parameter bows by the farthest it is from that chord.
    /// From half a turn on, and as a whole ellipse, it bows by its semi-minor axis, as a circle
    /// bows by its radius (``ArcRecovery/sagitta(radius:sweep:)``).
    var sagitta: Double {
        let turn = abs(sweep)
        guard !isFull, turn < .pi else { return ellipse.minor }
        // An ellipse is a circle stretched, which keeps the farthest point from a chord at the
        // middle of the arc's parameter.
        let from = ellipse.point(atParameter: startParameter)
        let chord = ellipse.point(atParameter: startParameter + turn) - from
        let middle = ellipse.point(atParameter: startParameter + turn / 2) - from
        let length = (chord.x * chord.x + chord.y * chord.y).squareRoot()
        guard length > 0 else { return 0 }
        return abs(chord.x * middle.y - chord.y * middle.x) / length
    }
}

enum EllipseTest {
    /// The smallest sweep of the parameter, in radians, an arc must have for its shape to be fixed
    /// (a whole ellipse is exempt).
    static let minimumSweep = 100 * Double.pi / 180

    /// What a chord run's noise is taken to be over the grid's rounding, `grid / sqrt(12)`.
    ///
    /// Measured on the corpus's reference arcs, a fit's radius is off by 1.56 times the standard
    /// error that rounding to a grid of 0.01 to 0.03 mm gives (median of the error over the
    /// error, in the calibration of the circle test), and an ellipse of 140 distinct vertices on
    /// Jw_cad's 0.085 mm grid leaves a chi square 1.64 times its degrees of freedom: the points
    /// lie off the shape by more than rounding alone, from the writer's own flattening and
    /// conversion. The ellipse test reads chord runs against this noise, which makes it take
    /// less (the improvement over a circle is in units of it) and not more.
    static let chordNoiseFactor = 1.5

    /// Tests the ellipse that the points of a stretch lie on.
    ///
    /// `points` are the stretch's vertices (and, for curves, samples along them), in the order
    /// drawn; `curves` says they were sampled from Bezier curves. `sigma` is the noise of a
    /// coordinate.
    static func run(
        points given: [SIMD2<Double>], curves: Bool, sigma measured: Double,
        _ options: PDF.ArcFitting
    ) -> StretchEllipse? {
        let sigma = curves ? measured : measured * chordNoiseFactor
        let points = DistinctPoints.of(given).points
        // A stretch that neither closes nor turns by what an arc of 100 degrees of an ellipse of
        // ratio 0.25 does (33 degrees) is no ellipse: that spares the fit for most of what is
        // drawn.
        // An ellipse has five parameters and the test reads the second point, whatever the option
        // says.
        guard points.count >= max(options.minimumEllipsePoints, 5),
            CurveClassifier.endToEndTurn(points) >= 25 * .pi / 180
                || ArcRecovery.distance(points[0], points[points.count - 1])
                    <= 4 * ArcRecovery.distance(points[0], points[1]) + 2 * measured,
            isNearAnEllipse(points, curves: curves, sigma: sigma, options),
            let circle = Circle.fitting(points), let ellipse = Ellipse.fitting(points),
            ellipse.major <= options.maximumRadius, ellipse.minor >= options.minimumRadius,
            ellipse.minor >= options.minimumEllipseSize * 1.5
                * (curves ? max(measured, options.tolerance / 3.5) : measured),
            ellipse.ratio >= options.minimumEllipseRatio,
            ellipse.ratio <= options.maximumEllipseRatio
        else { return nil }
        var worst = 0.0
        var squares = 0.0
        var circleSquares = 0.0
        for p in points {
            let d = ellipse.deviation(of: p)
            worst = max(worst, abs(d))
            squares += d * d
            let c = circle.deviation(of: p)
            circleSquares += c * c
        }
        let n = points.count
        let improvement = (circleSquares - squares) / (sigma * sigma)
        // The tolerance the ellipse is held to: a chord's vertices are off by rounding alone, and
        // a curve's samples by what a Bezier curve's own error and rounding leave.
        let tolerance =
            curves
            ? max(options.tolerance, options.relativeTolerance * ellipse.major, 3.5 * sigma)
            : max(options.lineTolerance, 3.5 * sigma)
        guard worst <= tolerance else { return nil }
        var chi: Double?
        if !curves {
            let dof = n - 5
            let value = squares / (sigma * sigma)
            // Three standard deviations over what a good fit leaves.
            guard dof > 0, value <= Double(dof) + 3 * (2 * Double(dof)).squareRoot() else {
                return nil
            }
            chi = value
        }
        // The circle must be clearly worse, which for curves is that it is beyond what the
        // writer's coordinates leave, and for chords the improvement is significant.
        if curves {
            let circleWorst = points.map { abs(circle.deviation(of: $0)) }.max() ?? 0
            guard circleWorst > 2 * tolerance else { return nil }
        } else {
            guard improvement >= options.ellipseImprovement else { return nil }
        }
        // The parameter, unwrapped along the stretch, which must go one way.
        let parameters = points.map { ellipse.parameter(of: $0) }
        var total = 0.0
        var steps: [Double] = []
        for index in 1..<parameters.count {
            var delta = parameters[index] - parameters[index - 1]
            while delta > .pi { delta -= 2 * .pi }
            while delta <= -.pi { delta += 2 * .pi }
            steps.append(delta)
            total += delta
        }
        let direction: Double = total >= 0 ? 1 : -1
        let slack = 2 * tolerance / ellipse.minor
        guard !steps.contains(where: { $0 * direction < -slack }),
            abs(total) <= 2 * .pi + ArcRecovery.overdraw
        else { return nil }
        let closes =
            ArcRecovery.distance(points[0], points[points.count - 1]) <= 2 * tolerance
            && abs(total) >= 2 * .pi - ArcRecovery.overdraw
        guard closes || abs(total) >= minimumSweep else { return nil }
        let first = parameters[0]
        let last = first + total
        let (start, end) = total >= 0 ? (first, last) : (last, first)
        return StretchEllipse(
            ellipse: ellipse, startParameter: closes ? 0 : normalised(start),
            endParameter: closes ? 2 * .pi : normalised(end), isFull: closes, sweep: total,
            maxResidual: worst, rmsResidual: (squares / Double(n)).squareRoot(),
            improvement: improvement, chiSquare: chi, degreesOfFreedom: n - 5)
    }

    /// A screen before the refined fit.
    ///
    /// It says whether the direct fit, which costs a fraction of the refined one, leaves every
    /// point within four tolerances (to the first order). What is an ellipse within the tolerance
    /// is within four of its direct fit, so this rejects only what is far from one.
    private static func isNearAnEllipse(
        _ points: [SIMD2<Double>], curves: Bool, sigma: Double, _ options: PDF.ArcFitting
    ) -> Bool {
        guard let rough = Ellipse.direct(points) else { return false }
        let tolerance =
            curves
            ? max(options.tolerance, options.relativeTolerance * rough.major, 3.5 * sigma)
            : max(options.lineTolerance, 3.5 * sigma)
        for p in points where abs(rough.approximateDeviation(of: p)) > 4 * tolerance {
            return false
        }
        return true
    }

    /// `angle` in radians from 0 up to two pi.
    static func normalised(_ angle: Double) -> Double {
        var a = angle.truncatingRemainder(dividingBy: 2 * .pi)
        if a < 0 { a += 2 * .pi }
        return a
    }
}
