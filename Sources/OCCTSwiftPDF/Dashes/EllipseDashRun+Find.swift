// EllipseDashRun+Find.swift
// OCCTSwiftPDF
//
// The search for the runs of dashes round one ellipse among the strokes of a page.

import Foundation

extension EllipseDashRun {
    /// How far past one turn the directions of a run's dashes may have gone, in radians, and
    /// the run still be taken to have gone round once: the directions are those of chords on
    /// a rounded grid.
    static let turnSlack = 0.3
    /// The least the direction must have turned between the first dash of a run and the dash
    /// that brings it back to its start, in radians.
    ///
    /// All the way round is a whole turn less the turn from the last dash to the first, which
    /// at the end of the major axis of a flat ellipse of few dashes is most of a half turn:
    /// over ellipses of 6 to 60 dashes with axis ratios of 0.25 to 0.97 the least is 1.17
    /// half turns. Half way round is one half turn, and there a flat ellipse passes within a
    /// gap of its own other side: nearness alone does not say the run has come round.
    static let leastTurn = 1.1 * Double.pi
    /// The turn from one dash to the next, in radians, that is taken for a corner: a place
    /// where one shape may end and the next begin.
    static let corner = 0.5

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
    /// or two at its ends (``ArcDashRun/shed``), fitted to three dashes or more.
    ///
    /// A stroke is taken by the gap before it alone, so the dashes of an ellipse join the run
    /// of whatever was drawn before them a matching gap away, and the run goes on past the
    /// ellipse's last dash. The ellipse is found in such a run by where its dashes come back
    /// to:
    ///
    /// - A run has come round where the end of its last dash is within a gap of the start of
    ///   an earlier one (``gapGrowth`` times the last gap and the tolerance), there are
    ///   `least` dashes from that one on, and the direction of the dashes has turned at
    ///   least ``leastTurn`` between the two and no more than once round. Two earlier dashes
    ///   are asked: the first of the last turn (the first dash whose direction is less than
    ///   a whole turn and ``turnSlack`` from the last one's), and the dash after the first
    ///   corner of the run (a turn of more than ``corner``).
    /// - Where a later dash leads away again (it ends out of reach of that start, with a
    ///   direction a whole turn from that dash's or turned back), the dashes from that
    ///   earlier one to where the run had come round are kept where they are one ellipse's,
    ///   those before them likewise, and the rest starts the next run. Where they are none
    ///   (a dashed circle), the run goes on, and the one of the two dashes it had come back
    ///   to is looked for from then on after them.
    /// - A stroke that does not carry the run on starts the next together with what the run
    ///   left: the dashes a kept run was cut back by at its end, or the last dash of a run
    ///   that was not kept (a stray stroke before the first dash makes a run of two with it,
    ///   which the second dash ends).
    /// - A run that ends and is no ellipse's whole or cut back is asked once more where it
    ///   had come round and no dash had led away since, and then once more from the dash
    ///   that its last dash comes back to, the nearest of the last turn.
    ///
    /// So two ellipses drawn one after the other are two runs, and an ellipse drawn after a
    /// dashed circle, or after the dashes of a line that turn a corner into it, is a run of
    /// its own. Not found: an ellipse between other strokes that lead into its first dash
    /// within ``corner`` of its direction and carry on from its last.
    ///
    /// Whether the strokes lie on one ellipse is asked when a run ends or has come round, and
    /// not of each stroke, so the search is linear in the vertices: a stroke is in two runs
    /// at most, a run that ends is fitted a fixed number of times, and the dashes asked about
    /// where a run has come round to one of the two are not asked about for it again.
    static func find(
        _ strokes: [ArcDashStroke?], tolerance: Double, options: PDF.DashRecovery, least: Int,
        interruptions: [Int] = []
    ) -> [EllipseDashRun] {
        search(
            strokes, tolerance: tolerance, options: options, least: least,
            interruptions: interruptions
        ).found
    }

    /// The runs ``find(_:tolerance:options:least:interruptions:)`` gives, with how many
    /// dashes were fitted on the way, each as often as it was.
    ///
    /// `roundEnds` is whether a run is ended where it has come round; without it a run is
    /// asked about only where its strokes stop carrying it on.
    static func search(
        _ strokes: [ArcDashStroke?], tolerance: Double, options: PDF.DashRecovery, least: Int,
        interruptions: [Int] = [], roundEnds: Bool = true
    ) -> (found: [EllipseDashRun], fitted: Int) {
        var search = Search(
            tolerance: tolerance, options: options, least: max(least, 3), roundEnds: roundEnds)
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
        return (search.found, search.fitted)
    }

    /// The run being gathered, with what its next stroke must meet.
    private struct Search {
        let tolerance: Double
        let options: PDF.DashRecovery
        let least: Int
        let roundEnds: Bool
        var found: [EllipseDashRun] = []
        /// How many dashes have been fitted, each as often as it was.
        var fitted = 0
        var run: [Dash] = []
        var last: ArcDashStroke?
        /// The gap before the last dash of the run.
        var gap: Double?
        /// The direction of each dash of the run from its start to its end, in radians, each
        /// within a half turn of the one before: the directions are not wrapped, so the
        /// difference of two is how far the run has turned between them.
        var headings: [Double] = []
        /// The first dash of the last turn of the run: the first whose direction is less
        /// than a whole turn and ``EllipseDashRun/turnSlack`` from the last dash's, and none
        /// before ``asked``.
        var turnStart = 0
        /// The dash after the first corner of the run at or after ``asked``.
        var cornerStart: Int?
        /// How many dashes the run had when it last came round to ``turnStart`` or to
        /// ``cornerStart`` and was no ellipse's.
        ///
        /// Each of the two is then looked for from here on, so the dashes fitted where a run
        /// has come round to one of them and is no ellipse's are not fitted for it again:
        /// that is what keeps the search linear.
        var asked = (turn: 0, corner: 0)
        /// The dash the run last came back to, whether that was ``cornerStart``, how many
        /// dashes the run had when it was last there, and how far it had then turned from
        /// that dash, in radians.
        var cameRound: (from: Int, corner: Bool, count: Int, turned: Double)?

        /// Ends the run, keeps it where it is one ellipse's, and says whether it left anything
        /// for the next run to start with.
        ///
        /// With `leaving`, what a kept run was cut back by at its end stays as the run, and
        /// so does the last dash of a run that was not kept.
        @discardableResult
        mutating func close(leaving: Bool = false) -> Bool {
            var kept = ellipse(in: run[...])
            var end = run.count
            if kept == nil, let round = cameRound, round.count < run.count || round.from > 0 {
                // Where it had come round, and has not led away since.
                kept = ellipse(in: run[round.from..<round.count])
                if kept != nil {
                    end = round.count
                    if let before = ellipse(in: run[..<round.from]) { found.append(before.run) }
                }
            }
            if kept == nil, roundEnds, let from = lastTurn() {
                if let before = ellipse(in: run[..<from]) { found.append(before.run) }
                kept = ellipse(in: run[from...])
            }
            var left: [Dash] = []
            if let kept {
                found.append(kept.run)
                left = Array(run[(end - kept.back)...])
            } else if let dash = run.last {
                left = [dash]
            }
            start(with: [])
            guard leaving else { return false }
            start(with: left)
            return !left.isEmpty
        }

        /// The dash the last dash of the run comes back to: the nearest start among the
        /// dashes of the last turn, or `nil` where none is within reach.
        ///
        /// It is asked once, when the run ends, so that it looks at every dash of a turn
        /// costs no more than the run is long.
        private func lastTurn() -> Int? {
            let last = run.count - 1
            guard last >= least, let gap else { return nil }
            let reach = gap * EllipseDashRun.gapGrowth + tolerance
            var best: (from: Int, distance: Double)?
            var from = last - least + 1
            while from >= 1 {
                let turned = abs(headings[last] - headings[from])
                if turned >= 2 * .pi + EllipseDashRun.turnSlack { break }
                let distance = DashStroke.distance(run[last].end, run[from].start)
                if turned >= EllipseDashRun.leastTurn, distance <= reach,
                    distance < (best?.distance ?? .infinity)
                {
                    best = (from, distance)
                }
                from -= 1
            }
            return best?.from
        }

        /// Starts a run with `dashes`, which a run that ended had in this order.
        private mutating func start(with dashes: [Dash]) {
            run = dashes
            gap = nil
            if dashes.count >= 2 {
                gap = DashStroke.distance(
                    dashes[dashes.count - 2].end, dashes[dashes.count - 1].start)
            }
            headings = []
            for index in dashes.indices { head(index) }
            turnStart = 0
            cornerStart = nil
            asked = (0, 0)
            cameRound = nil
        }

        /// Sets the direction of the dash at `index`, the last of the run, from where it
        /// starts and ends now.
        private mutating func head(_ index: Int) {
            let span = run[index].end - run[index].start
            var heading = atan2(span.y, span.x)
            if index > 0 {
                var turn = heading - headings[index - 1]
                turn -= 2 * .pi * (turn / (2 * .pi)).rounded()
                heading = headings[index - 1] + turn
            }
            if index < headings.count {
                headings[index] = heading
            } else {
                headings.append(heading)
            }
        }

        /// The ellipse `dashes` are the dashes of, whole or without a dash or two at their
        /// ends, and how many it leaves out at the end.
        private mutating func ellipse(in dashes: ArraySlice<Dash>)
            -> (run: EllipseDashRun, back: Int)?
        {
            guard dashes.count >= least else { return nil }
            fitted += dashes.count
            if let whole = EllipseDashRun(Array(dashes), tolerance: tolerance) {
                return (whole, 0)
            }
            fitted += dashes.count
            guard let (front, back) = shed(from: dashes),
                dashes.count - front - back >= least
            else { return nil }
            fitted += dashes.count
            guard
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
            start(with: [Dash(strokes: [stroke], parts: [stroke.points])])
            last = stroke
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
            if turned {
                run[at].parts[0].reverse()
                head(at)
            }
            if meets {
                run[at].strokes.append(next)
                run[at].parts.append(points)
                head(at)
            } else {
                run.append(Dash(strokes: [next], parts: [points]))
                gap = step
                head(at + 1)
                if roundEnds {
                    endWhereRound(within: step * EllipseDashRun.gapGrowth + tolerance)
                }
            }
            last = next
            return true
        }

        /// Ends the run before its last dash where that dash leads away from a run that had
        /// come round: one whose end was within `reach` of the start of an earlier dash, a
        /// turn of the directions back.
        ///
        /// A dash leads away where it ends out of reach of that start and its direction is
        /// within ``EllipseDashRun/turnSlack`` of a whole turn from that dash's or past it,
        /// or has turned back by as much from where the run was when it had come round.
        /// Neither is so of a dash that is still on its way round: at the end of the major
        /// axis of a flat ellipse the dashes are short and near each other, a run is within
        /// reach of its start three dashes before its last, and the next dash, round the end
        /// of the axis, is out of reach again.
        ///
        /// The dashes from that earlier one to where the run had come round are kept where
        /// they are one ellipse's, those before them likewise, and what is not taken, with the
        /// last dash, is the run from then on. Where they are none, the run goes on, and the
        /// dash it had come back to is looked for again after them (``asked``).
        private mutating func endWhereRound(within reach: Double) {
            let last = run.count - 1
            guard let round = cameRound else {
                if let back = cameBack(within: reach) { cameRound = back }
                return
            }
            let turned = abs(headings[last] - headings[round.from])
            let whole = 2 * Double.pi + EllipseDashRun.turnSlack
            if turned < whole,
                DashStroke.distance(run[last].end, run[round.from].start) <= reach
            {
                // Still where it came back to.
                cameRound = (round.from, round.corner, run.count, turned)
                return
            }
            guard
                turned >= 2 * .pi - EllipseDashRun.turnSlack
                    || turned <= round.turned - EllipseDashRun.turnSlack
            else { return }
            cameRound = nil
            guard let kept = ellipse(in: run[round.from..<round.count]) else {
                if round.corner {
                    asked.corner = round.count
                    cornerStart = nil
                } else {
                    asked.turn = round.count
                    turnStart = max(turnStart, round.count)
                }
                if let back = cameBack(within: reach) { cameRound = back }
                return
            }
            if let before = ellipse(in: run[..<round.from]) { found.append(before.run) }
            found.append(kept.run)
            start(with: Array(run[(round.count - kept.back)...]))
        }

        /// Where the last dash of the run has come back to, of the two dashes that are asked,
        /// the first of the last turn before the dash after the first corner.
        private mutating func cameBack(within reach: Double)
            -> (from: Int, corner: Bool, count: Int, turned: Double)?
        {
            let last = run.count - 1
            let whole = 2 * Double.pi + EllipseDashRun.turnSlack
            while turnStart < last, abs(headings[last] - headings[turnStart]) >= whole {
                turnStart += 1
            }
            if cornerStart == nil, last > asked.corner,
                abs(headings[last] - headings[last - 1]) > EllipseDashRun.corner
            {
                cornerStart = last
            }
            for (start, corner) in [(turnStart, false), (cornerStart ?? turnStart, true)]
            where last - start + 1 >= least && (!corner || start != turnStart) {
                let turned = abs(headings[last] - headings[start])
                if turned >= EllipseDashRun.leastTurn, turned < whole,
                    DashStroke.distance(run[last].end, run[start].start) <= reach
                {
                    return (start, corner, run.count, turned)
                }
            }
            return nil
        }
    }
}
