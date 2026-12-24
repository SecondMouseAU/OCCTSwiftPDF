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
    }

    var strokes: [Placed]
    /// Where the run starts and the direction it runs in.
    var origin: SIMD2<Double>
    var direction: SIMD2<Double>
    /// The length of each stroke along the run.
    var dashes: [Double]
    /// The gap after each stroke but the last.
    var gaps: [Double]

    init(_ strokes: [Placed]) {
        self.strokes = strokes
        let origin = strokes[0].start
        let span = strokes[strokes.count - 1].end - origin
        let direction = span / max((span.x * span.x + span.y * span.y).squareRoot(), 1e-300)
        func along(_ p: SIMD2<Double>) -> Double {
            let d = p - origin
            return d.x * direction.x + d.y * direction.y
        }
        self.origin = origin
        self.direction = direction
        dashes = strokes.map { along($0.end) - along($0.start) }
        gaps = zip(strokes, strokes.dropFirst()).map { along($1.start) - along($0.end) }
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
            if index < strokes.count - 1 { ends.append(placed.end) }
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
    /// A gap that differs ends the run, and the stroke starts the next: two dashed lines drawn
    /// one after the other along one line are two runs. Runs of fewer strokes than the options
    /// ask for are left out.
    ///
    /// The search is linear in the strokes: what a run asks of its next stroke is kept as the
    /// directions a line from the run's start may take and still pass every stroke end so far
    /// (``Search``), not found again from the strokes.
    static func find(
        _ strokes: [DashStroke?], tolerance: Double, options: PDF.DashRecovery,
        interruptions: [Int] = []
    ) -> [DashRun] {
        var search = Search(tolerance: tolerance, options: options)
        for candidate in strokes {
            guard let stroke = candidate, stroke.length > 0,
                stroke.length <= options.maximumDash
            else {
                search.close()
                continue
            }
            if let last = search.run.last, last.stroke.style == stroke.style,
                !Self.interrupted(interruptions, after: last.stroke.order, before: stroke.order)
            {
                if search.take(stroke) { continue }
                // Two strokes and a third that does not carry them on: the second may still be
                // the first stroke of a run the third carries on.
                if search.run.count == 2 {
                    search.restart(from: search.run[1].stroke)
                    if search.take(stroke) { continue }
                }
            }
            search.close()
            search.restart(from: stroke)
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

        init(tolerance: Double, options: PDF.DashRecovery) {
            self.tolerance = tolerance
            self.options = options
        }

        mutating func close() {
            if run.count >= max(options.minimumDashes, 3) { found.append(DashRun(run)) }
            run = []
            gaps = nil
        }

        mutating func restart(from stroke: DashStroke) {
            run = [Placed(stroke: stroke, start: stroke.a, end: stroke.b)]
            gaps = nil
            low = -.infinity
            high = .infinity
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
            var first = run[0]
            if run.count == 1 {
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
            let gap = along(near) - along(end)
            guard gap > 0, gap <= options.maximumGap, along(far) > along(near), along(end) > 0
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
