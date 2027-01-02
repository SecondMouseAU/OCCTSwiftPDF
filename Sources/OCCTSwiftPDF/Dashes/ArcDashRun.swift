// ArcDashRun.swift
// OCCTSwiftPDF
//
// Strokes that follow one another in the file round one circle with one gap between them: what a
// dashed circle or arc drawn dash by dash is, before its pattern is read.

import Foundation

/// A run of dashes on one circle, each ahead of the one before by the same gap.
struct ArcDashRun {
    /// One dash of the run: a stroke, or strokes that meet end to start (a writer that draws a
    /// circle in two halves cuts the dash that lies across the seam in two).
    struct Dash {
        var strokes: [ArcDashStroke]
        /// The vertices of each stroke, in the order the run goes round.
        var parts: [[SIMD2<Double>]]

        /// The vertices of the dash, the one where two strokes meet given once.
        var points: [SIMD2<Double>] {
            var all = parts[0]
            for part in parts.dropFirst() { all += part.dropFirst() }
            return all
        }

        /// Whether the dash has no length: its strokes are all one point.
        var isPoint: Bool { strokes.allSatisfy(\.isPoint) }

        var start: SIMD2<Double> { parts[0][0] }
        var end: SIMD2<Double> {
            let last = parts[parts.count - 1]
            return last[last.count - 1]
        }
    }

    var dashes: [Dash]
    /// The circle fitted to every vertex of every stroke.
    var circle: Circle
    /// The angle of the first vertex, and how far round the run goes from it to its last, in
    /// radians: positive counterclockwise.
    var startAngle: Double
    var sweep: Double
    /// How far round the run goes to the end of its last dash that has length, in radians and
    /// not signed: ``sweep`` but for dashes of no length at the end.
    var solidSweep: Double
    /// The length of each dash along the circle.
    var lengths: [Double]
    /// The gap after each dash but the last, along the circle.
    var gaps: [Double]
    /// The largest distance of a vertex from the circle.
    var maxResidual: Double
    /// The standard error of the radius, once the pass that found the run has worked it out;
    /// nothing until then.
    var radiusSigma = 0.0
    /// The stroke of no length that ends the run, where it has one.
    ///
    /// It is a point on the circle nearer than a gap past the last dash, which is where an arc
    /// ends whose pattern stopped in a gap, or a point on the start of the first dash, where a
    /// circle ends. It is an entity of the run and no dash of it.
    var closing: ArcDashStroke?
    /// How much further round than ``sweep`` the run goes to reach ``closing``, in radians,
    /// signed as ``sweep`` is.
    var closingSweep = 0.0

    /// How far a run must rise off the line through its two ends to be on a circle and not on
    /// that line, in tolerances: below it the radius is not told from the noise, and the run is
    /// left to the search for straight dashed lines.
    static let rise = 3.0
    /// The smallest radius, in tolerances: on a smaller circle any few short strokes lie.
    static let leastRadius = 3.0
    /// How far a stroke may lie off the circle of the run so far and still be taken into the
    /// run, in tolerances: that circle is a rough one (``CircleMoments``), and the run as a
    /// whole is held to the tolerance when it ends.
    static let slack = 2.0
    /// The largest radius: beyond it nothing on a sheet is an arc.
    static let greatestRadius = 1e5
    /// How many dashes a run may lose from its two ends together to be one circle's: strokes
    /// taken on the looser test that the run as a whole does not bear out.
    static let shed = 2
    /// How near the end of one stroke and the start of the next must be to be one point, in
    /// millimetres on the paper: the two were written as the same numbers.
    static let meeting = 1e-6

    /// The first entity of the run and how many it has: its strokes are entities that follow
    /// one another.
    var first: Int { dashes[0].strokes[0].entity }
    var count: Int { dashes.reduce(closing == nil ? 0 : 1) { $0 + $1.strokes.count } }

    /// The run `dashes` make, or `nil` where they are not the dashes of one circle.
    ///
    /// One circle must fit every vertex within `tolerance`, and the middle of every chord too
    /// (a long straight stroke is not a dash of a small circle); the vertices must go one way
    /// round it, no further than once; and the run must rise off the line through its ends by
    /// more than ``rise`` tolerances, or it is straight.
    init?(_ dashes: [Dash], tolerance: Double) {
        let pieces = dashes.map(\.points)
        let points = pieces.flatMap { $0 }
        guard dashes.count >= 2, let circle = Circle.fitting(points),
            circle.radius >= Self.leastRadius * tolerance, circle.radius <= Self.greatestRadius
        else { return nil }
        var worst = 0.0
        for point in points { worst = max(worst, abs(circle.deviation(of: point))) }
        guard worst <= tolerance else { return nil }
        for piece in pieces {
            for (a, b) in zip(piece, piece.dropFirst())
            where abs(circle.deviation(of: (a + b) / 2)) > tolerance {
                return nil
            }
        }
        let (total, steps) = ArcRecovery.walk(points, about: circle)
        let way = total >= 0 ? 1.0 : -1.0
        let backwards = ArcRecovery.backwardsBound(tolerance: tolerance, radius: circle.radius)
        guard abs(total) > 0, abs(total) <= 2 * .pi + ArcRecovery.overdraw,
            !steps.contains(where: { way * $0 < -backwards })
        else { return nil }
        if abs(total) < .pi / 2 {
            // Not yet a quarter of the way round: it has to be seen to bend.
            let first = points[0]
            let span = points[points.count - 1] - first
            let length = (span.x * span.x + span.y * span.y).squareRoot()
            guard length > 0 else { return nil }
            var rise = 0.0
            for point in points {
                let d = point - first
                rise = max(rise, abs(d.x * span.y - d.y * span.x) / length)
            }
            guard rise > Self.rise * tolerance else { return nil }
        }
        // The angle of each vertex from the first, the way the run goes.
        var along: [Double] = [0]
        along.reserveCapacity(points.count)
        for step in steps { along.append(along[along.count - 1] + way * step) }
        var lengths: [Double] = []
        var gaps: [Double] = []
        var at = 0
        for (index, piece) in pieces.enumerated() {
            let last = at + piece.count - 1
            lengths.append((along[last] - along[at]) * circle.radius)
            if index < pieces.count - 1 {
                gaps.append((along[last + 1] - along[last]) * circle.radius)
            }
            at = last + 1
        }
        // A dash of one point has no length; any other has some.
        guard zip(lengths, pieces).allSatisfy({ $0 > 0 || ($0 == 0 && $1.count == 1) }),
            gaps.allSatisfy({ $0 > 0 })
        else { return nil }
        var solid = 0.0
        at = 0
        for piece in pieces {
            at += piece.count
            if piece.count > 1 { solid = along[at - 1] }
        }
        solidSweep = solid
        self.dashes = dashes
        self.circle = circle
        startAngle = atan2(points[0].y - circle.centre.y, points[0].x - circle.centre.x)
        sweep = total
        self.lengths = lengths
        self.gaps = gaps
        maxResidual = worst
    }

    /// Ends the run on `point`, a stroke of no length that followed its last dash, where the
    /// point is the next entity, lies on the run's circle within `tolerance`, and is on the
    /// start of the first dash or further round than the end of the last, no further than
    /// once round in all.
    mutating func end(on point: ArcDashStroke?, tolerance: Double) {
        guard let point, let p = point.points.first, point.entity == first + count,
            abs(circle.deviation(of: p)) <= tolerance
        else { return }
        if DashStroke.distance(p, dashes[0].start) <= Self.meeting {
            closing = point
            return
        }
        let last = dashes[dashes.count - 1].end
        let from = atan2(last.y - circle.centre.y, last.x - circle.centre.x)
        let to = atan2(p.y - circle.centre.y, p.x - circle.centre.x)
        var step = (to - from).remainder(dividingBy: 2 * .pi)
        if step.isNaN { step = 0 }
        let way = sweep >= 0 ? 1.0 : -1.0
        guard way * step > 0, abs(sweep) + way * step <= 2 * .pi + ArcRecovery.overdraw else {
            return
        }
        closing = point
        closingSweep = step
    }

    /// How far `p` lies from the run's circle.
    func offset(_ p: SIMD2<Double>) -> Double { abs(circle.deviation(of: p)) }

    /// The dash ends inside the run: every end but the start of the first dash and the end of
    /// the last.
    var innerEnds: [SIMD2<Double>] {
        var ends: [SIMD2<Double>] = []
        for (index, dash) in dashes.enumerated() {
            if index > 0 { ends.append(dash.start) }
            // A dash of no length has one end, not two.
            if index < dashes.count - 1, !dash.isPoint { ends.append(dash.end) }
        }
        return ends
    }

    /// What is left of the circle from the end of the last dash that has length round to the
    /// start of the first, along it.
    ///
    /// A dash of no length at the end of the run is where an arc ends and is left out, so that
    /// a run is a circle or an arc by the same measure with it as without.
    var remainder: Double { (2 * .pi - solidSweep) * circle.radius }

    /// Where the run starts and ends, counterclockwise, in degrees from 0 to 360.
    var counterclockwiseDeg: (start: Double, end: Double) {
        let first = PDF.Page.normalised(startAngle * 180 / .pi)
        let last = PDF.Page.normalised((startAngle + sweep + closingSweep) * 180 / .pi)
        return sweep >= 0 ? (first, last) : (last, first)
    }

    /// Whether a dash of the run is two strokes or more that meet.
    var hasSeam: Bool { dashes.contains { $0.strokes.count > 1 } }

    /// The strokes of no length among the run's strokes.
    var pointCount: Int {
        dashes.reduce(closing == nil ? 0 : 1) {
            $0 + $1.strokes.reduce(0) { $0 + ($1.isPoint ? 1 : 0) }
        }
    }

    /// The dashes that have length.
    var solidDashes: Int { dashes.filter { !$0.isPoint }.count }

    /// The runs the strokes make where no two that meet are taken for one dash: the run cut at
    /// each such place, each piece a run by itself where it is one circle's.
    ///
    /// A writer that fits a pattern to each half of a circle ends one half and starts the next
    /// on a dash, and the two dashes meet; taken for one they are a dash twice as long as the
    /// pattern has, and the halves are dashed arcs where the whole is not.
    func pieces(tolerance: Double) -> [ArcDashRun] {
        var runs: [ArcDashRun] = []
        var piece: [Dash] = []
        func close() {
            if let run = ArcDashRun(piece, tolerance: tolerance) { runs.append(run) }
            piece = []
        }
        for dash in dashes {
            for (index, stroke) in dash.strokes.enumerated() {
                if index > 0, stroke.isPoint, !piece.isEmpty {
                    // A stroke of no length on the end of a dash stays with it.
                    piece[piece.count - 1].strokes.append(stroke)
                    piece[piece.count - 1].parts.append(dash.parts[index])
                    continue
                }
                if index > 0 { close() }
                piece.append(Dash(strokes: [stroke], parts: [dash.parts[index]]))
            }
        }
        close()
        // The point that ends the run ends its last piece.
        if !runs.isEmpty { runs[runs.count - 1].end(on: closing, tolerance: tolerance) }
        return runs
    }

    /// The runs among `strokes`, which are the drawing's entities in order, `nil` for one that
    /// is no solid line or open polyline.
    ///
    /// A stroke carries a run on where it is the next entity, has the run's style, nothing in
    /// `interruptions` was painted between it and the stroke before (``DashRun/interrupted``),
    /// lies within ``slack`` tolerances of the circle through the run and itself, and either
    /// starts where the run ends (it is more of the run's last dash) or starts within the
    /// options' longest gap of the run's end, by a gap within `tolerance` of the run's others.
    /// With `points`, a stroke of no length (a move and a line to one point) is a stroke like
    /// any other, but for this: it starts no run, and where it carries none on it ends the run
    /// and the stroke before it starts none. On the run's end it is more of the last dash; a
    /// gap ahead it is a dash of no length, which is how a writer draws a dash that the page's
    /// grid rounds to nothing and the end of an arc whose last dash is cut to nothing. Without
    /// `points` such a stroke ends the run.
    /// A stroke that does not ends the run and starts the next, together with the stroke before
    /// it where the run that ended is not kept: the first dash of an arc that a straight dashed
    /// line runs into can be taken with the line before the arc is seen to bend. A run that
    /// ends is kept where it is one circle's (``init(_:tolerance:)``) and has the dashes the
    /// options ask for, whole or, failing that, without a dash or two at its ends (``shed``).
    ///
    /// The first stroke of a run is turned to face the second, and nothing is turned after
    /// that: where the first two strokes meet and the third lies beyond the far end of the
    /// first, the run ends at the third, and at worst a dashed arc drawn in that order is
    /// missed.
    ///
    /// The search is linear in the vertices: the circle a run asks its next stroke to lie on
    /// comes from sums kept as the strokes arrive (``CircleMoments``), a run is fitted and
    /// checked as a whole a fixed number of times, when it ends, and a stroke is in two runs at
    /// most.
    static func find(
        _ strokes: [ArcDashStroke?], tolerance: Double, options: PDF.DashRecovery,
        interruptions: [Int] = [], points: Bool = false
    ) -> [ArcDashRun] {
        var search = Search(tolerance: tolerance, options: options)
        for candidate in strokes {
            guard let stroke = candidate, stroke.length <= options.maximumDash,
                points || !stroke.isPoint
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
                if stroke.isPoint {
                    // A stroke of no length that carries nothing on ends the run and starts
                    // none.
                    search.close()
                    search.last = nil
                    continue
                }
                // The run ends here. Where it is not kept, its last stroke may be the first of
                // the run this stroke carries on.
                if !search.close(), let last = search.last, !last.isPoint {
                    search.restart(from: last)
                    if search.take(stroke) { continue }
                }
            }
            search.close()
            if stroke.isPoint {
                search.last = nil
            } else {
                search.restart(from: stroke)
            }
        }
        search.close()
        return search.found
    }

    /// The run being gathered, with what its next stroke must meet.
    private struct Search {
        let tolerance: Double
        let options: PDF.DashRecovery
        var found: [ArcDashRun] = []
        var run: [Dash] = []
        /// The stroke taken last, which stays known after its run has ended.
        var last: ArcDashStroke?
        /// The narrowest and the widest gap of the run, end to start.
        var gaps: ClosedRange<Double>?
        /// The sums over the vertices of the run.
        var moments = CircleMoments()
        /// The stroke of no length that ended the run: nothing carries it on after that.
        var closing: ArcDashStroke?

        init(tolerance: Double, options: PDF.DashRecovery) {
            self.tolerance = tolerance
            self.options = options
        }

        /// Ends the run, and says whether it was kept.
        ///
        /// A stroke is taken into the run on a looser test than the run must pass as a whole
        /// (``ArcDashRun/slack``), and a run that was not kept gives its last stroke to the
        /// next, so a run can end, or start, on a stroke or two that are not its circle's: the
        /// first dashes of the line an arc runs into, the last dash of the line before it. A
        /// run that is no circle's whole is therefore tried once more without them
        /// (``trimmed()``). That is a fixed number of fits to a run, so the search stays linear.
        @discardableResult
        mutating func close() -> Bool {
            let least = max(options.minimumArcDashes, 3)
            var kept = false
            if run.count >= least {
                if var whole = ArcDashRun(run, tolerance: tolerance) {
                    whole.end(on: closing, tolerance: tolerance)
                    found.append(whole)
                    kept = true
                } else if let rest = trimmed(), rest.count >= least,
                    var arc = ArcDashRun(rest, tolerance: tolerance)
                {
                    // Where the run lost its last dash the point is not the next entity.
                    arc.end(on: closing, tolerance: tolerance)
                    found.append(arc)
                    kept = true
                }
            }
            run = []
            gaps = nil
            moments = CircleMoments()
            closing = nil
            return kept
        }

        /// The run without the dashes at its ends that are off the circle of its middle, or
        /// `nil` where there are none to leave out or more than ``ArcDashRun/shed``.
        ///
        /// The circle is fitted to the run less as many dashes at each end as may be left out,
        /// so that what is in doubt has no say in it, and a dash is off it where a vertex or
        /// the middle of a chord is further from it than the tolerance. Everything up to the
        /// last such dash at the start, and from the first at the end, goes.
        private func trimmed() -> [Dash]? {
            let least = max(options.minimumArcDashes, 3)
            var margin = min(ArcDashRun.shed, run.count - least)
            while margin > 0, run.count - 2 * margin < 3 { margin -= 1 }
            guard margin > 0 else { return nil }
            let core = run[margin..<(run.count - margin)].flatMap(\.points)
            guard let circle = Circle.fitting(core) else { return nil }
            func off(_ dash: Dash) -> Bool {
                let points = dash.points
                if points.contains(where: { abs(circle.deviation(of: $0)) > tolerance }) {
                    return true
                }
                return zip(points, points.dropFirst()).contains {
                    abs(circle.deviation(of: ($0 + $1) / 2)) > tolerance
                }
            }
            var front = 0
            var back = 0
            for index in 0..<margin {
                if off(run[index]) { front = index + 1 }
                if off(run[run.count - 1 - index]) { back = index + 1 }
            }
            let total = front + back
            guard total > 0, total <= ArcDashRun.shed else { return nil }
            return Array(run[front..<(run.count - back)])
        }

        mutating func restart(from stroke: ArcDashStroke) {
            run = [Dash(strokes: [stroke], parts: [stroke.points])]
            last = stroke
            gaps = nil
            closing = nil
            moments = CircleMoments()
            for point in stroke.points { moments.add(point) }
        }

        /// Takes `next` into the run if it carries it on.
        ///
        /// The run is changed in place: a dash of many strokes that meet is not copied for each
        /// stroke it gains.
        mutating func take(_ next: ArcDashStroke) -> Bool {
            guard closing == nil, !run.isEmpty, let a = next.points.first,
                let b = next.points.last
            else { return false }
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
            let gap = DashStroke.distance(points[0], end)
            let meets = gap <= ArcDashRun.meeting
            var all = gaps
            if next.isPoint, !meets, let gaps,
                gap < gaps.lowerBound - tolerance
                    || DashStroke.distance(a, run[0].start) <= ArcDashRun.meeting
            {
                // Nearer than a gap past the last dash, where the pattern stopped in a gap, or
                // on the start of the first: the run ends here, and the point is its end if it
                // is on the circle of the run (``ArcDashRun/end(on:tolerance:)``).
                closing = next
                last = next
                return true
            }
            if !meets {
                guard gap <= options.maximumGap else { return false }
                let range = min(gaps?.lowerBound ?? gap, gap)...max(gaps?.upperBound ?? gap, gap)
                guard range.upperBound - range.lowerBound <= tolerance else { return false }
                all = range
            }
            var sums = moments
            for point in points { sums.add(point) }
            if let circle = sums.circle {
                let bound = ArcDashRun.slack * tolerance
                guard points.allSatisfy({ abs(circle.deviation(of: $0)) <= bound }) else {
                    return false
                }
            }
            if turned { run[at].parts[0].reverse() }
            if meets {
                run[at].strokes.append(next)
                run[at].parts.append(points)
            } else {
                run.append(Dash(strokes: [next], parts: [points]))
            }
            last = next
            gaps = all
            moments = sums
            return true
        }
    }
}
