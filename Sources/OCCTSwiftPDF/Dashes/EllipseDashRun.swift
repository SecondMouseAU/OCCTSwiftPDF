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

    /// The runs among `strokes`, which are the drawing's entities in order, `nil` for one that
    /// is no solid line or open polyline.
    ///
    /// A stroke carries a run on where it is the next entity, has the run's style, nothing in
    /// `interruptions` was painted between it and the stroke before (``DashRun/interrupted``),
    /// and either starts where the run ends (it is more of the run's last dash) or starts
    /// within the options' longest gap of the run's end, by a gap that is within
    /// ``gapGrowth`` and `tolerance` of the gap before it. A stroke of no length carries no
    /// run on and starts none. A run that ends is kept where it is one ellipse's
    /// (``init(_:tolerance:)``) and has `least` dashes, whole or, failing that, without a dash
    /// or two at its ends (``ArcDashRun/shed``).
    ///
    /// A stroke is taken by the gap before it alone, so a run can start on a stroke that is
    /// not the ellipse's and go on past the ellipse's last dash. Three rules keep a dash from
    /// being lost to that:
    ///
    /// - a stroke that does not carry the run on starts the next together with what the run
    ///   left: the dashes a kept run was cut back by at its end, or the last stroke of a run
    ///   that was not kept (a stray stroke before the first dash makes a run of two with it,
    ///   which the second dash ends);
    /// - a run whose end has come back to within a gap of its start has gone all the way
    ///   round, so where the next dash leads away again the run up to there is ended, kept
    ///   where it is one ellipse's, and the rest starts the next run: two ellipses drawn one
    ///   after the other, the second starting a gap from the first's end, are two runs;
    /// - a run that is cut back keeps what is left where that has `least` dashes.
    ///
    /// Whether the strokes lie on one ellipse is asked when a run ends and not of each stroke,
    /// so the search is linear in the vertices: a stroke is in two runs at most, a run that
    /// ends is fitted three times at most, and a run that has come round and is no ellipse's
    /// is not asked again before it is twice as long.
    static func find(
        _ strokes: [ArcDashStroke?], tolerance: Double, options: PDF.DashRecovery, least: Int,
        interruptions: [Int] = []
    ) -> [EllipseDashRun] {
        var search = Search(tolerance: tolerance, options: options, least: max(least, 3))
        for candidate in strokes {
            guard let stroke = candidate, !stroke.isPoint, stroke.length <= options.maximumDash
            else {
                search.close()
                search.last = nil
                continue
            }
            if let last = search.last, last.entity + 1 == stroke.entity,
                last.style == stroke.style,
                !DashRun.interrupted(interruptions, after: last.order, before: stroke.order)
            {
                if search.take(stroke) { continue }
                // The run ends here, and what it leaves may be the start of the run this
                // stroke carries on.
                if search.close(leaving: true), search.take(stroke) { continue }
            }
            search.close()
            search.restart(from: stroke)
        }
        search.close()
        return search.found
    }

    /// The run being gathered, with what its next stroke must meet.
    private struct Search {
        let tolerance: Double
        let options: PDF.DashRecovery
        let least: Int
        var found: [EllipseDashRun] = []
        var run: [Dash] = []
        var last: ArcDashStroke?
        /// The gap before the last dash of the run.
        var gap: Double?
        /// How many dashes the run had when its end was last within a gap of its start, where
        /// that was at its last dash but one: the run had come round.
        var cameRound: Int?
        /// How many dashes the run had when it had come round and was found to be no
        /// ellipse's.
        var refused = 0

        /// Ends the run, keeps it where it is one ellipse's, and says whether it left anything
        /// for the next run to start with.
        ///
        /// With `leaving`, what a kept run was cut back by at its end stays as the run, and
        /// so does the last stroke of a run that was not kept.
        @discardableResult
        mutating func close(leaving: Bool = false) -> Bool {
            let kept = ellipse(in: run[...])
            var left: [Dash] = []
            if let kept {
                found.append(kept.run)
                left = Array(run[(run.count - kept.back)...])
            }
            run = []
            gap = nil
            cameRound = nil
            refused = 0
            guard leaving else { return false }
            if kept == nil, let last {
                restart(from: last)
                return true
            }
            start(with: left)
            return !left.isEmpty
        }

        /// Starts a run with `dashes`, which a run that ended had in this order.
        private mutating func start(with dashes: [Dash]) {
            run = dashes
            gap = nil
            if dashes.count >= 2 {
                gap = DashStroke.distance(
                    dashes[dashes.count - 2].end, dashes[dashes.count - 1].start)
            }
        }

        /// The ellipse `dashes` are the dashes of, whole or without a dash or two at their
        /// ends, and how many it leaves out at the end.
        private func ellipse(in dashes: ArraySlice<Dash>) -> (run: EllipseDashRun, back: Int)? {
            guard dashes.count >= least else { return nil }
            if let whole = EllipseDashRun(Array(dashes), tolerance: tolerance) {
                return (whole, 0)
            }
            guard let (front, back) = shed(from: dashes),
                dashes.count - front - back >= least,
                let rest = EllipseDashRun(
                    Array(dashes.dropFirst(front).dropLast(back)), tolerance: tolerance)
            else { return nil }
            return (rest, back)
        }

        /// How many dashes at each end of `dashes` are off the ellipse of their middle, or
        /// `nil` where there are none or more than ``ArcDashRun/shed``.
        ///
        /// The ellipse is fitted to the dashes less as many at each end as may be left out, so
        /// that what is in doubt has no say in it. At least three dashes are left to fit it
        /// to, as a circle's are (``ArcDashRun``): where those say too little of the ellipse,
        /// what is cut back fails as a run and nothing is kept, so the bound costs a run and
        /// invents none.
        private func shed(from dashes: ArraySlice<Dash>) -> (front: Int, back: Int)? {
            let dashes = Array(dashes)
            var margin = min(ArcDashRun.shed, dashes.count - least)
            while margin > 0, dashes.count - 2 * margin < 3 { margin -= 1 }
            guard margin > 0 else { return nil }
            let core = DistinctPoints.of(
                dashes[margin..<(dashes.count - margin)].flatMap(\.points)
            ).points
            guard let ellipse = Ellipse.fitting(core) else { return nil }
            func off(_ dash: Dash) -> Bool {
                let points = dash.points
                if points.contains(where: { abs(ellipse.deviation(of: $0)) > tolerance }) {
                    return true
                }
                return zip(points, points.dropFirst()).contains {
                    abs(ellipse.deviation(of: ($0 + $1) / 2)) > tolerance
                }
            }
            var front = 0
            var back = 0
            for index in 0..<margin {
                if off(dashes[index]) { front = index + 1 }
                if off(dashes[dashes.count - 1 - index]) { back = index + 1 }
            }
            let total = front + back
            guard total > 0, total <= ArcDashRun.shed else { return nil }
            return (front, back)
        }

        mutating func restart(from stroke: ArcDashStroke) {
            run = [Dash(strokes: [stroke], parts: [stroke.points])]
            last = stroke
            gap = nil
            cameRound = nil
            refused = 0
        }

        /// Takes `next` into the run if it carries it on, changing the run in place.
        mutating func take(_ next: ArcDashStroke) -> Bool {
            guard !run.isEmpty, let a = next.points.first, let b = next.points.last else {
                return false
            }
            let at = run.count - 1
            var end = run[at].end
            var turned = false
            if run.count == 1 && run[at].strokes.count == 1 {
                // The first stroke is turned towards the second.
                func reach(_ p: SIMD2<Double>) -> Double {
                    min(DashStroke.distance(p, a), DashStroke.distance(p, b))
                }
                let start = run[at].start
                if reach(start) < reach(end) {
                    turned = true
                    end = start
                }
            }
            let forward = DashStroke.distance(a, end) <= DashStroke.distance(b, end)
            let points = forward ? next.points : next.points.reversed()
            let step = DashStroke.distance(points[0], end)
            let meets = step <= ArcDashRun.meeting
            if !meets {
                guard step <= options.maximumGap else { return false }
                if let gap {
                    guard step <= gap * EllipseDashRun.gapGrowth + tolerance,
                        step >= gap / EllipseDashRun.gapGrowth - tolerance
                    else { return false }
                }
            }
            if turned { run[at].parts[0].reverse() }
            if meets {
                run[at].strokes.append(next)
                run[at].parts.append(points)
            } else {
                run.append(Dash(strokes: [next], parts: [points]))
                gap = step
                endWhereRound(within: step * EllipseDashRun.gapGrowth + tolerance)
            }
            last = next
            return true
        }

        /// Ends the run before its last dash where that dash leads away from a run that had
        /// come round: one whose end was within `reach` of its start.
        ///
        /// The run up to there is kept where it is one ellipse's, and what it does not take,
        /// with the last dash, is the run from then on. Where it is none, the run goes on
        /// as it was and is not asked again before it has twice the dashes, so the fits made
        /// here are of no more dashes in all than twice the strokes.
        private mutating func endWhereRound(within reach: Double) {
            let count = run.count
            if count >= least, DashStroke.distance(run[count - 1].end, run[0].start) <= reach {
                cameRound = count
                return
            }
            guard let round = cameRound else { return }
            cameRound = nil
            guard round >= 2 * refused else { return }
            guard let kept = ellipse(in: run[..<round]) else {
                refused = round
                return
            }
            found.append(kept.run)
            start(with: Array(run[(round - kept.back)...]))
            refused = 0
        }
    }
}
