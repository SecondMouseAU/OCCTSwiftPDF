// DashRun.swift
// OCCTSwiftPDF
//
// Strokes that follow one another in the file along one straight line with one gap between them:
// what a dashed line drawn dash by dash is, before its pattern is read.

import Foundation

/// A run of strokes along one line, each ahead of the one before by the same gap.
struct DashRun {
    /// One stroke of the run, turned to run the way the run does.
    struct Placed {
        var stroke: DashStroke
        var start: SIMD2<Double>
        var end: SIMD2<Double>
        /// The strokes of no length that lie on the end of this one, in the order of the file:
        /// more of this dash, and entities of the run.
        var joined: [DashStroke] = []
    }

    var strokes: [Placed]
    /// The stroke of no length that ends the run, where it has one.
    ///
    /// It is a point nearer than a gap past the last stroke, which is where a line ends whose
    /// pattern stopped in a gap, or a point on the start of the first stroke. It is an entity
    /// of the run and no dash of it.
    var closing: DashStroke?
    /// Where the run starts and the direction it runs in.
    var origin: SIMD2<Double>
    var direction: SIMD2<Double>
    /// Where the run ends: the end of its last stroke, or the point past it that ends the run.
    var end: SIMD2<Double>
    /// The length of each stroke along the run.
    var dashes: [Double]
    /// The gap after each stroke but the last.
    var gaps: [Double]

    init(_ strokes: [Placed], closing: DashStroke? = nil) {
        self.strokes = strokes
        self.closing = closing
        let origin = strokes[0].start
        let span = strokes[strokes.count - 1].end - origin
        let direction = span / max((span.x * span.x + span.y * span.y).squareRoot(), 1e-300)
        func along(_ p: SIMD2<Double>) -> Double {
            let d = p - origin
            return d.x * direction.x + d.y * direction.y
        }
        self.origin = origin
        self.direction = direction
        let last = strokes[strokes.count - 1].end
        if let closing, along(closing.a) > along(last) { end = closing.a } else { end = last }
        dashes = strokes.map { along($0.end) - along($0.start) }
        gaps = zip(strokes, strokes.dropFirst()).map { along($1.start) - along($0.end) }
    }

    /// The entities of the run: its strokes, the strokes of no length joined to them, and the
    /// one that ends it.
    var entityCount: Int {
        strokes.reduce(closing == nil ? 0 : 1) { $0 + 1 + $1.joined.count }
    }

    /// The strokes of no length among the run's entities.
    var pointCount: Int {
        strokes.reduce(closing == nil ? 0 : 1) {
            $0 + ($1.stroke.isPoint ? 1 : 0) + $1.joined.count
        }
    }

    /// How far `p` lies from the run's line.
    func offset(_ p: SIMD2<Double>) -> Double {
        let d = p - origin
        return abs(d.x * direction.y - d.y * direction.x)
    }

    /// The stroke ends inside the run: every end but the start of the first stroke and the end
    /// of the last.
    var innerEnds: [SIMD2<Double>] {
        var ends: [SIMD2<Double>] = []
        for (index, placed) in strokes.enumerated() {
            if index > 0 { ends.append(placed.start) }
            // A stroke of no length has one end, not two.
            if index < strokes.count - 1, !placed.stroke.isPoint { ends.append(placed.end) }
        }
        return ends
    }

    /// The runs among `strokes`, which are the drawing's entities in order, `nil` for one that
    /// is no straight solid stroke.
    ///
    /// A stroke carries a run on where it is the next entity, has the run's style, nothing in
    /// `interruptions` was painted between it and the stroke before (the sorted operator
    /// indexes of what the drawing leaves out or draws elsewhere: a fill, an image, a text),
    /// lies with every stroke of the run within `tolerance` of one line, starts ahead of the
    /// run's end by a gap of no more than the options allow, and that gap is within `tolerance`
    /// of the run's others.
    /// With `points`, a stroke of no length (a move and a line to one point) may carry a run
    /// on: on the run's end (to 1e-6 mm, the same numbers) it is more of the last dash
    /// (``Placed/joined``), and on the run's line a gap ahead of its end, the run's gap, it is
    /// a dash of no length, which is how a writer draws a dash that the page's grid rounds to
    /// nothing and the end of a line whose last dash is cut to nothing. It starts no run, so a
    /// row of points is none. Without `points` such a stroke ends the run.
    /// A gap that differs ends the run, and the stroke starts the next: two dashed lines drawn
    /// one after the other along one line are two runs. Runs of fewer strokes than the options
    /// ask for are left out.
    ///
    /// The search is linear in the strokes: what a run asks of its next stroke is kept as the
    /// directions a line from the run's start may take and still pass every stroke end so far
    /// (``Search``), not found again from the strokes.
    static func find(
        _ strokes: [DashStroke?], tolerance: Double, options: PDF.DashRecovery,
        interruptions: [Int] = [], points: Bool = false
    ) -> [DashRun] {
        var search = Search(tolerance: tolerance, options: options)
        for candidate in strokes {
            guard let stroke = candidate, stroke.length <= options.maximumDash,
                points || !stroke.isPoint
            else {
                search.close()
                continue
            }
            // The style and the place in the file of the run's last stroke, and not the stroke
            // itself: a copy of it held here would share the points joined to it, and each one
            // more joined would copy them all.
            let last = search.run.last.map {
                (style: $0.stroke.style, order: ($0.joined.last ?? $0.stroke).order)
            }
            if let last, last.style == stroke.style,
                !Self.interrupted(interruptions, after: last.order, before: stroke.order)
            {
                if search.take(stroke) { continue }
                // Two strokes and a third that does not carry them on: the second may still be
                // the first stroke of a run the third carries on. A stroke of no length starts
                // no run, and one joined to the second holds it to the way it was turned.
                if search.run.count == 2, !stroke.isPoint, !search.run[1].stroke.isPoint,
                    search.run[1].joined.isEmpty, search.closing == nil
                {
                    search.restart(from: search.run[1].stroke)
                    if search.take(stroke) { continue }
                }
            }
            search.close()
            if !stroke.isPoint { search.restart(from: stroke) }
        }
        search.close()
        return search.found
    }

    /// Whether one of `sorted` lies strictly between `first` and `second`.
    static func interrupted(_ sorted: [Int], after first: Int, before second: Int) -> Bool {
        guard second - first > 1 else { return false }
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = (low + high) / 2
            if sorted[middle] <= first { low = middle + 1 } else { high = middle }
        }
        return low < sorted.count && sorted[low] < second
    }

    /// The run being gathered, with what its next stroke must meet.
    private struct Search {
        let tolerance: Double
        let options: PDF.DashRecovery
        var found: [DashRun] = []
        var run: [Placed] = []
        /// The narrowest and the widest gap of the run.
        var gaps: ClosedRange<Double>?
        /// The direction from the first stroke's start to the second's end: what the angles
        /// are measured from.
        var base = SIMD2<Double>(1, 0)
        /// The angles, from `base`, of the lines through the run's start that pass within the
        /// tolerance of every stroke end taken so far.
        var low = -Double.infinity
        var high = Double.infinity
        /// Whether the first stroke is held to the way it is turned, a stroke of no length
        /// being joined to its end.
        var held = false
        /// The stroke of no length that ended the run: nothing carries it on after that.
        var closing: DashStroke?

        init(tolerance: Double, options: PDF.DashRecovery) {
            self.tolerance = tolerance
            self.options = options
        }

        mutating func close() {
            if run.count >= max(options.minimumDashes, 3) {
                found.append(DashRun(run, closing: closing))
            }
            run = []
            gaps = nil
            closing = nil
        }

        mutating func restart(from stroke: DashStroke) {
            run = [Placed(stroke: stroke, start: stroke.a, end: stroke.b)]
            gaps = nil
            low = -.infinity
            high = .infinity
            held = false
            closing = nil
        }

        /// The angle of `p` from `base`, seen from the run's start, and how far a line from the
        /// start may turn from it and still pass within the tolerance of `p`.
        private func bearing(_ p: SIMD2<Double>) -> (angle: Double, slack: Double) {
            let d = p - run[0].start
            let reach = (d.x * d.x + d.y * d.y).squareRoot()
            let angle = atan2(base.x * d.y - base.y * d.x, base.x * d.x + base.y * d.y)
            return (angle, reach > tolerance ? asin(tolerance / reach) : .infinity)
        }

        /// Narrows the lines the run allows to those that pass `p`.
        private mutating func keep(_ p: SIMD2<Double>) {
            let (angle, slack) = bearing(p)
            guard slack.isFinite else { return }
            low = max(low, angle - slack)
            high = min(high, angle + slack)
        }

        /// Takes `next` into the run if it carries it on.
        mutating func take(_ next: DashStroke) -> Bool {
            guard closing == nil else { return false }
            if next.isPoint, run.count >= 2,
                DashStroke.distance(next.a, run[0].start) <= ArcDashRun.meeting
            {
                // On the start of the run: where a line that comes back to its start ends.
                closing = next
                return true
            }
            var first = run[0]
            if run.count == 1, !held {
                // The first stroke is turned towards the second.
                func reach(_ p: SIMD2<Double>) -> Double {
                    min(DashStroke.distance(p, next.a), DashStroke.distance(p, next.b))
                }
                let stroke = first.stroke
                first =
                    reach(stroke.b) <= reach(stroke.a)
                    ? Placed(stroke: stroke, start: stroke.a, end: stroke.b)
                    : Placed(stroke: stroke, start: stroke.b, end: stroke.a)
            }
            let origin = first.start
            let end = run.count == 1 ? first.end : run[run.count - 1].end
            let forward =
                DashStroke.distance(next.a, end) <= DashStroke.distance(next.b, end)
            let near = forward ? next.a : next.b
            let far = forward ? next.b : next.a
            let span = far - origin
            let length = (span.x * span.x + span.y * span.y).squareRoot()
            guard length > 0, length.isFinite else { return false }
            let u = span / length
            func off(_ p: SIMD2<Double>) -> Double {
                let d = p - origin
                return abs(d.x * u.y - d.y * u.x)
            }
            func along(_ p: SIMD2<Double>) -> Double {
                let d = p - origin
                return d.x * u.x + d.y * u.y
            }
            // Every stroke end of the run within the tolerance of the line from its start to
            // the far end of this stroke.
            guard off(near) <= tolerance else { return false }
            if run.count == 1 {
                guard off(first.end) <= tolerance else { return false }
            } else {
                let angle = bearing(far).angle
                guard angle >= low, angle <= high else { return false }
            }
            if next.isPoint, DashStroke.distance(near, end) <= ArcDashRun.meeting {
                // On the end of the run: more of its last dash.
                if run.count == 1 {
                    if !held {
                        run[0] = first
                        held = true
                    }
                    // `first` lets go of the points it shares with the stroke, so that the
                    // one more is added in place and a row of them costs no copy of the rest.
                    first.joined = []
                }
                run[run.count - 1].joined.append(next)
                return true
            }
            let gap = along(near) - along(end)
            if next.isPoint, let gaps, gap > 0, gap < gaps.lowerBound - tolerance {
                // Nearer than a gap past the last stroke: the pattern stopped in a gap, and
                // this is where the line ends.
                closing = next
                return true
            }
            guard gap > 0, gap <= options.maximumGap, along(end) > 0,
                next.isPoint || along(far) > along(near)
            else { return false }
            let all = min(gaps?.lowerBound ?? gap, gap)...max(gaps?.upperBound ?? gap, gap)
            guard all.upperBound - all.lowerBound <= tolerance else { return false }
            if run.count == 1 {
                run[0] = first
                base = u
                low = -.infinity
                high = .infinity
                keep(first.end)
            }
            run.append(Placed(stroke: next, start: near, end: far))
            gaps = all
            keep(near)
            keep(far)
            return true
        }
    }
}
