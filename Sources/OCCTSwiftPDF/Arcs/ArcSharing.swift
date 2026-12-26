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
        /// What two stretches are asked to share: for each reference, a number that those the
        /// reference draws twice or more have in common (``PDF/copyGroups(of:)``), so that a
        /// fit on a circle and a fit on a copy of it are on one circle; the references
        /// themselves where none is given.
        var places: [Int]
        /// The angles of the fit as seen from the reference's centre.
        var span: ArcSpan
        /// How many times the reference has that circle or arc: 1, or more where it is drawn
        /// twice or more.
        var copies: Int
        /// The fit's own centre and radius, in millimetres on the paper.
        var centre: DXF.Point2
        var radius: Double
        /// The fit's own angles, about its own centre: a whole turn for a circle.
        var own: ArcSpan

        /// The stretch of `fit` on a reference of the centre `centre`.
        init(
            of fit: ArcFit, references: [Int], places: [Int]? = nil, about centre: DXF.Point2,
            copies: Int = 1
        ) {
            self.references = references
            self.places = places ?? references
            self.copies = copies
            self.centre = DXF.Point2(fit.center.x, fit.center.y)
            radius = fit.radius
            own = fit.shape == .arc ? ArcSpan(from: fit.startDeg, to: fit.endDeg) : .whole
            span = Self.span(of: fit, about: centre)
        }

        /// The angles the points of `fit` are at as seen from `centre`.
        ///
        /// The fit is walked from its start in steps of ``step`` degrees at most, and the angle
        /// about `centre` is followed from point to point, each within a half turn of the one
        /// before: the span is from the least angle met to the greatest. From a centre inside
        /// the fit's circle the angle only grows, to a whole turn for a circle. From one
        /// outside it the angle comes back, and the fit is seen under less than a half turn
        /// however much of its own circle it is: a small fit whose radius is less than the
        /// distance between the centres (issue 121) is seen so, and so is a small circle
        /// beside a long arc.
        static func span(of fit: ArcFit, about centre: DXF.Point2) -> ArcSpan {
            let sweep: Double = fit.shape == .arc ? fit.sweepDeg : 360
            let start: Double = fit.shape == .arc ? fit.startDeg : 0
            let steps = max(8, Int((sweep / step).rounded(.up)))
            func angle(_ place: Int) -> Double {
                let point = fit.point(atDeg: start + sweep * Double(place) / Double(steps))
                return atan2(point.y - centre.y, point.x - centre.x) * 180 / Double.pi
            }
            let first = angle(0)
            var before = first
            var turned = 0.0
            var least = 0.0
            var most = 0.0
            for place in 1...steps {
                let next = angle(place)
                var change: Double = Page.normalised(next - before)
                if change > 180 { change -= 360 }
                turned += change
                before = next
                least = min(least, turned)
                most = max(most, turned)
            }
            guard most - least < 360 else { return .whole }
            return ArcSpan(from: first + least, sweeping: most - least)
        }

        /// The step, in degrees of the fit, its points are looked at in.
        static let step = 5.0

        /// Whether the two lie along the same stretch: more than ``PDF/sharedStretch`` of the
        /// shorter of them is in both.
        func shares(with other: ArcStretch) -> Bool {
            let shorter = min(span.sweep, other.span.sweep)
            return shorter > 0 && span.shared(with: other.span) > shorter * PDF.sharedStretch
        }

        /// Whether the two fits are one stroke drawn twice: the same circle and the same ends
        /// within ``PDF/sameStroke``.
        func isCopy(of other: ArcStretch) -> Bool {
            guard centre.distance(to: other.centre) <= PDF.sameStroke,
                abs(radius - other.radius) <= PDF.sameStroke
            else { return false }
            let turn: Double = PDF.sameStroke / max(radius, PDF.sameStroke) * 180 / Double.pi
            var apart: Double = Page.normalised(own.start - other.own.start)
            if apart > 180 { apart = 360 - apart }
            return abs(own.sweep - other.own.sweep) <= 2 * turn
                && (own.sweep >= 360 || apart <= turn)
        }
    }

    /// How much of the shorter of two fits' stretches of one reference must be in both for the two
    /// to share it (``ArcMatch/sharing``).
    ///
    /// Half: two pieces of one arc that lie end to end have their ends in common, by the noise of
    /// an end, and a fit drawn over another has all of the shorter one.
    static let sharedStretch = 0.5

    /// How far apart, in millimetres on the paper, the centres, the radii and the ends of two
    /// fits may be for the two to be one stroke drawn twice.
    ///
    /// A writer that draws a stroke twice writes the same numbers twice, so this is far above
    /// what two copies differ by and far below what tells two strokes of a drawing apart.
    static let sameStroke = 1e-3

    /// For each stretch, in order, the number of the others that lie along the same stretch of a
    /// reference it is matched with, less the copies of itself the reference has a copy for.
    ///
    /// A reference that draws a circle twice has a circle for each of two fits that are one
    /// stroke drawn twice (``ArcStretch/isCopy(of:)``), though both are matched with the first
    /// of the two in the file: of the fits that are copies of this one, one fewer is counted
    /// for each further copy the reference has. A fit that is no copy is counted whatever the
    /// reference draws, so a polygon read as a circle beside the real circle shows where the
    /// reference draws that circle twice.
    ///
    /// The fits of each reference are put in the order of where their stretches start, and
    /// each is asked only of those that start inside it, so the cost is the number of fits
    /// (times its logarithm, for the order) and the number of pairs whose stretches meet: fits
    /// laid end to end along one reference cost each a neighbour or two. The pairs are counted
    /// and not kept.
    ///
    /// A reference that is drawn twice is one place (``ArcStretch/places``): a fit paired
    /// with one copy and a fit paired with the other lie along the same stretch.
    static func sharing(_ stretches: [ArcStretch]) -> [Int] {
        var others = Array(repeating: 0, count: stretches.count)
        var copies = Array(repeating: 0, count: stretches.count)
        forEachSharedPair(stretches) { first, second, copy in
            if copy {
                copies[first] += 1
                copies[second] += 1
            } else {
                others[first] += 1
                others[second] += 1
            }
        }
        return stretches.indices.map {
            others[$0] + max(0, copies[$0] - (stretches[$0].copies - 1))
        }
    }

    /// Calls `body` with each pair of stretches that lie along the same stretch of a place
    /// both are matched with (``ArcStretch/places``, ``ArcStretch/shares(with:)``), each pair
    /// once, and with whether the two are one stroke drawn twice (``ArcStretch/isCopy(of:)``).
    ///
    /// Which pairs there are depends on nothing but the stretches; which of a pair is given
    /// first, and the order of the pairs, follow the order of the stretches, so a caller must
    /// not let its result hang on either. No pair is kept here: strokes drawn over one
    /// another make the square of their number in pairs, and a caller that kept them would
    /// hold that much. The cost is that of ``sharing(_:)``, which counts them.
    static func forEachSharedPair(
        _ stretches: [ArcStretch], _ body: (_ first: Int, _ second: Int, _ copy: Bool) -> Void
    ) {
        var byReference: [Int: [Int]] = [:]
        for (position, stretch) in stretches.enumerated() {
            for reference in stretch.places {
                byReference[reference, default: []].append(position)
            }
        }
        /// Whether the stretch at `a` is before the one at `b` in the order of a reference.
        func precedes(_ a: Int, _ b: Int) -> Bool {
            let first = stretches[a].span.start
            let second = stretches[b].span.start
            return first < second || (first == second && a < b)
        }
        for reference in byReference.keys {
            byReference[reference]?.sort(by: precedes)
        }
        // Two fits matched with the same two arcs laid end to end are one pair: of two fits
        // the same one finds the other under every reference they have, and `found` holds
        // which fit last found each.
        var found = Array(repeating: -1, count: stretches.count)
        func ask(_ fit: Int, _ other: Int) {
            guard found[other] != fit else { return }
            found[other] = fit
            guard stretches[fit].shares(with: stretches[other]) else { return }
            body(fit, other, stretches[fit].isCopy(of: stretches[other]))
        }
        for (fit, stretch) in stretches.enumerated() {
            let start = stretch.span.start
            let end = start + stretch.span.sweep
            for reference in stretch.places {
                guard let members = byReference[reference], members.count > 1 else { continue }
                // Where the fit is among them.
                var low = 0
                var high = members.count
                while low < high {
                    let middle = (low + high) / 2
                    if precedes(members[middle], fit) { low = middle + 1 } else { high = middle }
                }
                // Those that start inside it: after it in the order, and, where it runs past
                // 360 degrees, at the front. One at the front that itself reaches this fit's
                // start finds this fit, as one after it in the order.
                var place = low + 1
                while place < members.count, stretches[members[place]].span.start < end {
                    ask(fit, members[place])
                    place += 1
                }
                place = 0
                while place < low, stretches[members[place]].span.start + 360 < end {
                    let other = stretches[members[place]].span
                    if other.start + other.sweep <= start { ask(fit, members[place]) }
                    place += 1
                }
            }
        }
    }

    /// For each of `rounds` (a centre, a radius and, for an arc, its angles), in order, how many
    /// of them are that circle or that arc: 1 for one drawn once.
    ///
    /// The same circle is one within ``sameCircleTolerance`` in centre and radius, and the same
    /// arc one of the same circle whose two ends are within ``endJoinTolerance``, as
    /// ``ArcChains`` takes an arc drawn twice. "The same within a tolerance" does not carry
    /// from one pair to the next, so the copies are the circles or arcs joined by such pairs,
    /// as ``ArcChains`` groups them, and the count does not depend on the order of the file.
    /// A reference that draws one circle thousands of times costs the square of that number.
    static func copies(of rounds: [(centre: DXF.Point2, radius: Double, span: ArcSpan?)]) -> [Int] {
        copyGroups(of: rounds).count
    }

    /// For each of `rounds`, in order, how many of them are that circle or that arc
    /// (``copies(of:)``), and which group of copies it is in: a position in `rounds` that
    /// the copies of one circle or arc have in common, and no others.
    static func copyGroups(
        of rounds: [(centre: DXF.Point2, radius: Double, span: ArcSpan?)]
    ) -> (count: [Int], group: [Int]) {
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
        // circles about one centre are not all asked of one another. "The same within a
        // tolerance" does not carry from one pair to the next, so the copies are those joined
        // by such pairs, however many pairs lie between two of them: which are copies does
        // not depend on the order of the file.
        var starts: [Int64: [Int]] = [:]
        var groups = DisjointSets(count: rounds.count)
        for position in rounds.indices {
            let start = end(position, 0)
            for dx in -1...1 {
                for dy in -1...1 {
                    guard let cell = key(start, dx, dy) else { continue }
                    for other in starts[cell] ?? [] where same(other, position) {
                        groups.union(other, position)
                    }
                }
            }
            if let cell = key(start) { starts[cell, default: []].append(position) }
        }
        var count: [Int] = Array(repeating: 0, count: rounds.count)
        let standing: [Int] = rounds.indices.map { groups.find($0) }
        for position in rounds.indices { count[standing[position]] += 1 }
        return (rounds.indices.map { count[standing[$0]] }, standing)
    }
}
