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
    /// A stroke carries a run on where it is the next entity, has the run's style, lies with
    /// every stroke of the run within `tolerance` of one line, starts ahead of the run's end by
    /// a gap of no more than the options allow, and that gap is within `tolerance` of the run's
    /// others.
    /// A gap that differs ends the run, and the stroke starts the next: two dashed lines drawn
    /// one after the other along one line are two runs. Runs of fewer strokes than the options
    /// ask for are left out.
    static func find(
        _ strokes: [DashStroke?], tolerance: Double, options: PDF.DashRecovery
    ) -> [DashRun] {
        var out: [DashRun] = []
        var run: [Placed] = []
        var gaps: [Double] = []
        let fewest = max(options.minimumDashes, 3)

        func close() {
            if run.count >= fewest { out.append(DashRun(run)) }
            run = []
            gaps = []
        }
        /// The first stroke of a run of one turned towards `next`, the stroke `next` turned to
        /// carry the run on, and the gap between them, where `next` does carry it on.
        func carried(by next: DashStroke) -> (first: Placed, placed: Placed, gap: Double)? {
            var first = run[0]
            if run.count == 1 {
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
            guard length > 0, length.isFinite else { return nil }
            let u = span / length
            func off(_ p: SIMD2<Double>) -> Double {
                let d = p - origin
                return abs(d.x * u.y - d.y * u.x)
            }
            func along(_ p: SIMD2<Double>) -> Double {
                let d = p - origin
                return d.x * u.x + d.y * u.y
            }
            guard off(first.end) <= tolerance, off(near) <= tolerance else { return nil }
            for placed in run.dropFirst() {
                guard off(placed.start) <= tolerance, off(placed.end) <= tolerance else {
                    return nil
                }
            }
            let gap = along(near) - along(end)
            guard gap > 0, gap <= options.maximumGap,
                along(far) > along(near), along(end) > 0
            else { return nil }
            return (first, Placed(stroke: next, start: near, end: far), gap)
        }
        func take(_ next: DashStroke) -> Bool {
            guard let found = carried(by: next) else { return false }
            let all = gaps + [found.gap]
            guard (all.max() ?? 0) - (all.min() ?? 0) <= tolerance else { return false }
            run[0] = found.first
            run.append(found.placed)
            gaps.append(found.gap)
            return true
        }

        for candidate in strokes {
            guard let stroke = candidate, stroke.length > 0,
                stroke.length <= options.maximumDash
            else {
                close()
                continue
            }
            if let last = run.last, last.stroke.style == stroke.style {
                if take(stroke) { continue }
                // Two strokes and a third that does not carry them on: the second may still be
                // the first stroke of a run the third carries on.
                if run.count == 2 {
                    let second = run[1].stroke
                    run = [Placed(stroke: second, start: second.a, end: second.b)]
                    gaps = []
                    if take(stroke) { continue }
                }
            }
            close()
            run = [Placed(stroke: stroke, start: stroke.a, end: stroke.b)]
        }
        close()
        return out
    }
}
