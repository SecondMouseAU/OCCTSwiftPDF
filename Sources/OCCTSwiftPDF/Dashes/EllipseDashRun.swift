// EllipseDashRun.swift
// OCCTSwiftPDF
//
// Strokes that follow one another in the file round one ellipse: what a dashed ellipse drawn
// dash by dash is, before its pattern is read.

import Foundation

/// A run of dashes on one ellipse, each ahead of the one before.
struct EllipseDashRun {
    typealias Dash = ArcDashRun.Dash

    var dashes: [Dash]
    /// The ellipse fitted to every vertex of every stroke.
    var ellipse: Ellipse
    /// The parameter of the first vertex, and how far round the run goes from it to its last,
    /// in radians: positive counterclockwise.
    var startParameter: Double
    var sweep: Double
    /// The length of each dash and the gap after each but the last, on the circle of the major
    /// axis that the ellipse is a squashed copy of: the parameter swept times the semi-major
    /// axis.
    var lengths: [Double]
    var gaps: [Double]
    /// The same along the strokes themselves: the length of each dash through its vertices, and
    /// the distance from its end to the start of the next.
    var curveLengths: [Double]
    var curveGaps: [Double]
    /// The largest distance of a vertex from the ellipse.
    var maxResidual: Double
    /// The largest distance of a vertex from the best circle through the vertices.
    var circleResidual: Double
    /// Which of the two measures showed the pattern.
    var spacing = PDF.DashedEllipse.Spacing.parameter
    /// The stroke of no length that follows the run in the file where the run began or ended.
    ///
    /// It is what a writer draws where a dashed entity ends: an entity of the run, and no
    /// dash of it.
    var closing: ArcDashStroke?

    /// The lengths and gaps in the measure ``spacing`` names.
    var measuredLengths: [Double] { spacing == .parameter ? lengths : curveLengths }
    var measuredGaps: [Double] { spacing == .parameter ? gaps : curveGaps }

    /// How much a gap may differ from the one before it, as a ratio, beyond the tolerance.
    ///
    /// A pattern that is even round the circle an ellipse is a squashed copy of has gaps along
    /// the ellipse that shrink towards the ends of the major axis, by the ratio of the axes
    /// from one extreme to the other and by a part of that from one gap to the next.
    static let gapGrowth = 1.5
    /// The least parameter a run that does not close must sweep, in radians: less does not say
    /// which ellipse it is on (``EllipseTest/minimumSweep``).
    static let minimumSweep = EllipseTest.minimumSweep
    /// The least and the most the minor axis may be of the major: flatter is not told from two
    /// lines, and rounder is a circle.
    static let ratios = 0.25...0.97

    /// The first entity of the run and how many it has: its strokes are entities that follow
    /// one another.
    var first: Int { dashes[0].strokes[0].entity }
    var count: Int { dashes.reduce(closing == nil ? 0 : 1) { $0 + $1.strokes.count } }

    /// The run `dashes` make, or `nil` where they are not the dashes of one ellipse.
    ///
    /// One ellipse must fit every vertex within `tolerance`, and the middle of every chord; no
    /// circle may (that is a dashed circle or arc, ``ArcDashRun``); the axes must be in
    /// ``ratios`` and the minor one at least ``ArcDashRun/leastRadius`` tolerances; the
    /// vertices must go one way round, no further than once; and the run must sweep
    /// ``minimumSweep`` of the parameter.
    init?(_ dashes: [Dash], tolerance: Double) {
        let pieces = dashes.map(\.points)
        let all = pieces.flatMap { $0 }
        let points = DistinctPoints.of(all).points
        guard dashes.count >= 2, points.count >= 6, !Self.isStraight(points, tolerance)
        else { return nil }
        guard let ellipse = Ellipse.fitting(points) else { return nil }
        guard
            Self.ratios.contains(ellipse.ratio),
            ellipse.minor >= ArcDashRun.leastRadius * tolerance,
            ellipse.major <= ArcDashRun.greatestRadius
        else { return nil }
        var worst = 0.0
        for point in points { worst = max(worst, abs(ellipse.deviation(of: point))) }
        guard worst <= tolerance else { return nil }
        for piece in pieces {
            for (a, b) in zip(piece, piece.dropFirst())
            where abs(ellipse.deviation(of: (a + b) / 2)) > tolerance {
                return nil
            }
        }
        var roundest = Double.infinity
        if let circle = Circle.fitting(points) {
            roundest = 0
            for point in points { roundest = max(roundest, abs(circle.deviation(of: point))) }
        }
        guard roundest > tolerance else { return nil }
        // The parameter of each vertex from the first, the way the run goes.
        var total = 0.0
        var steps: [Double] = []
        steps.reserveCapacity(all.count - 1)
        var previous = ellipse.parameter(of: all[0])
        let startParameter = previous
        for point in all.dropFirst() {
            let next = ellipse.parameter(of: point)
            var delta = next - previous
            while delta > .pi { delta -= 2 * .pi }
            while delta <= -.pi { delta += 2 * .pi }
            steps.append(delta)
            total += delta
            previous = next
        }
        let way = total >= 0 ? 1.0 : -1.0
        let backwards = 2 * tolerance / ellipse.minor
        guard abs(total) >= Self.minimumSweep, abs(total) <= 2 * .pi + ArcRecovery.overdraw,
            !steps.contains(where: { way * $0 < -backwards })
        else { return nil }
        var along: [Double] = [0]
        along.reserveCapacity(all.count)
        for step in steps { along.append(along[along.count - 1] + way * step) }
        var lengths: [Double] = []
        var gaps: [Double] = []
        var curveLengths: [Double] = []
        var curveGaps: [Double] = []
        var at = 0
        for (index, piece) in pieces.enumerated() {
            let last = at + piece.count - 1
            lengths.append((along[last] - along[at]) * ellipse.major)
            curveLengths.append(
                zip(piece, piece.dropFirst()).reduce(0) { $0 + DashStroke.distance($1.0, $1.1) })
            if index < pieces.count - 1 {
                gaps.append((along[last + 1] - along[last]) * ellipse.major)
                curveGaps.append(DashStroke.distance(all[last], all[last + 1]))
            }
            at = last + 1
        }
        guard lengths.allSatisfy({ $0 > 0 }), gaps.allSatisfy({ $0 > 0 }) else { return nil }
        self.dashes = dashes
        self.ellipse = ellipse
        self.startParameter = startParameter
        sweep = total
        self.lengths = lengths
        self.gaps = gaps
        self.curveLengths = curveLengths
        self.curveGaps = curveGaps
        maxResidual = worst
        circleResidual = roundest
    }

    /// Whether `points` rise off the line through the first and the last of them by no more
    /// than ``ArcDashRun/rise`` tolerances, where they do not come back to their start.
    private static func isStraight(_ points: [SIMD2<Double>], _ tolerance: Double) -> Bool {
        let first = points[0]
        let span = points[points.count - 1] - first
        let length = (span.x * span.x + span.y * span.y).squareRoot()
        var rise = 0.0
        for point in points {
            let d = point - first
            rise = max(
                rise,
                length > tolerance
                    ? abs(d.x * span.y - d.y * span.x) / length
                    : (d.x * d.x + d.y * d.y).squareRoot())
        }
        return rise <= ArcDashRun.rise * tolerance
    }

    /// How far `p` lies from the run's ellipse.
    func offset(_ p: SIMD2<Double>) -> Double { abs(ellipse.deviation(of: p)) }

    /// The dash ends inside the run: every end but the start of the first dash and the end of
    /// the last.
    var innerEnds: [SIMD2<Double>] {
        var ends: [SIMD2<Double>] = []
        for (index, dash) in dashes.enumerated() {
            if index > 0 { ends.append(dash.start) }
            if index < dashes.count - 1 { ends.append(dash.end) }
        }
        return ends
    }

    /// What is left of the circle of the major axis from the end of the last dash round to the
    /// start of the first, along it.
    var remainder: Double { (2 * .pi - abs(sweep)) * ellipse.major }
}
