// ArcSharing.swift
// OCCTSwiftPDF
//
// Spike tooling: which matched fits lie along the same stretch of the same reference circle or
// arc. `compareArcs` gives each fit one reference and is not one to one the other way, so a
// polygon drawn round a circle and wrongly read as a `CIRCLE` is matched with the circle the
// real one is matched with (issue 115). The pieces of one long arc are matched with one reference
// too, and are no such case: they lie end to end along it.

import Foundation
import SwiftDXF

extension PDF {
    /// The stretch of its reference that a matched fit lies along.
    struct ArcStretch: Sendable {
        /// Positions in the reference drawing's `entities` of the arcs or the circle the fit is
        /// matched with (``ArcMatch/references``).
        var references: [Int]
        /// The angles of the fit as seen from the reference's centre.
        var span: ArcSpan
        /// How many times the reference has that circle or arc: 1, or more where it is drawn
        /// twice or more.
        var copies: Int

        /// The stretch of `fit` on a reference of the centre `centre`.
        ///
        /// The fit's two ends and its middle are looked at from `centre`, so that a fit whose
        /// own centre is somewhere else has the angles the reference has for it.
        init(of fit: ArcFit, references: [Int], about centre: DXF.Point2, copies: Int = 1) {
            self.references = references
            self.copies = copies
            guard fit.shape == .arc else {
                span = .whole
                return
            }
            func angle(_ degrees: Double) -> Double {
                let point = fit.point(atDeg: degrees)
                return atan2(point.y - centre.y, point.x - centre.x) * 180 / Double.pi
            }
            let start = angle(fit.startDeg)
            let end = angle(fit.endDeg)
            let middle = angle(fit.startDeg + fit.sweepDeg / 2)
            let forward = ArcSpan(from: start, to: end)
            // Seen from the far side of the fit the ends are the other way about.
            span =
                Page.normalised(middle - start) <= forward.sweep
                ? forward : ArcSpan(from: end, to: start)
        }

        /// Whether the two lie along the same stretch: more than ``PDF/sharedStretch`` of the
        /// shorter of them is in both.
        func shares(with other: ArcStretch) -> Bool {
            let shorter = min(span.sweep, other.span.sweep)
            return shorter > 0 && span.shared(with: other.span) > shorter * PDF.sharedStretch
        }
    }

    /// How much of the shorter of two fits' stretches of one reference must be in both for the two
    /// to share it (``ArcMatch/sharing``).
    ///
    /// Half: two pieces of one arc that lie end to end have their ends in common, by the noise of
    /// an end, and a fit drawn over another has all of the shorter one.
    static let sharedStretch = 0.5

    /// For each stretch, in order, the number of the others that lie along the same stretch of a
    /// reference it is matched with, less those the reference has a copy for.
    ///
    /// A reference that draws a circle twice has a circle for each of two fits, though both
    /// are matched with the first of the two in the file. The cost is, for each reference, the
    /// square of the number of fits matched with it.
    static func sharing(_ stretches: [ArcStretch]) -> [Int] {
        var byReference: [Int: [Int]] = [:]
        for (position, stretch) in stretches.enumerated() {
            for reference in stretch.references {
                byReference[reference, default: []].append(position)
            }
        }
        // Two fits matched with the same two arcs laid end to end are one pair.
        var others: [Set<Int>] = Array(repeating: [], count: stretches.count)
        for (_, members) in byReference where members.count > 1 {
            for (place, first) in members.enumerated() {
                for second in members[(place + 1)...]
                where stretches[first].shares(with: stretches[second]) {
                    others[first].insert(second)
                    others[second].insert(first)
                }
            }
        }
        return others.indices.map { max(0, others[$0].count - (stretches[$0].copies - 1)) }
    }

    /// For each of `rounds` (a centre, a radius and, for an arc, its angles), in order, how many
    /// of them are that circle or that arc: 1 for one drawn once.
    ///
    /// The same circle is one within ``sameCircleTolerance`` in centre and radius, and the same
    /// arc one of the same circle whose two ends are within ``endJoinTolerance``, as
    /// ``ArcChains`` takes an arc drawn twice. The first of them in the file stands for the
    /// rest.
    static func copies(of rounds: [(centre: DXF.Point2, radius: Double, span: ArcSpan?)]) -> [Int] {
        let cell = 0.01
        func key(_ point: DXF.Point2, _ dx: Int = 0, _ dy: Int = 0) -> Int64? {
            guard let x = PieceEndIndex.index(point.x, cell: cell),
                let y = PieceEndIndex.index(point.y, cell: cell)
            else { return nil }
            return PieceEndIndex.key(x + dx, y + dy)
        }
        func end(_ position: Int, _ sweep: Double) -> DXF.Point2 {
            let round = rounds[position]
            let angle: Double = ((round.span?.start ?? 0) + sweep) * Double.pi / 180
            return DXF.Point2(
                round.centre.x + round.radius * cos(angle),
                round.centre.y + round.radius * sin(angle))
        }
        func same(_ first: Int, _ second: Int) -> Bool {
            let a = rounds[first]
            let b = rounds[second]
            guard a.centre.distance(to: b.centre) <= sameCircleTolerance,
                abs(a.radius - b.radius) <= sameCircleTolerance
            else { return false }
            guard let spanA = a.span, let spanB = b.span else { return a.span == b.span }
            return abs(spanA.sweep - spanB.sweep) < 180
                && end(first, 0).distance(to: end(second, 0)) <= endJoinTolerance
                && end(first, spanA.sweep).distance(to: end(second, spanB.sweep))
                    <= endJoinTolerance
        }
        // By where each starts (a circle at 0 degrees), so that the arcs of one circle and the
        // circles about one centre are not all asked of one another.
        var firsts: [Int64: [Int]] = [:]
        var standing: [Int] = Array(rounds.indices)
        var count: [Int] = Array(repeating: 1, count: rounds.count)
        for position in rounds.indices {
            var found: Int?
            search: for dx in -1...1 {
                for dy in -1...1 {
                    guard let cell = key(end(position, 0), dx, dy) else { continue }
                    if let other = firsts[cell]?.first(where: { same($0, position) }) {
                        found = other
                        break search
                    }
                }
            }
            if let found {
                standing[position] = found
                count[found] += 1
            } else if let cell = key(end(position, 0)) {
                firsts[cell, default: []].append(position)
            }
        }
        return rounds.indices.map { count[standing[$0]] }
    }
}
