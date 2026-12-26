// ArcSpan.swift
// OCCTSwiftPDF
//
// Spike tooling: the angles an arc covers on its circle, and how much two arcs of one circle
// cover in common. `compareArcs` picks, among the reference arcs of one circle, the one a fit
// stands for by it.

import Foundation

extension PDF {
    /// The angles an arc covers on its circle, counterclockwise, in degrees.
    struct ArcSpan: Sendable, Equatable {
        /// Where it starts, from 0 up to 360.
        var start: Double
        /// How far it runs, from 0 to 360.
        var sweep: Double

        /// A whole circle.
        static let whole = ArcSpan(start: 0, sweep: 360)

        /// The span counterclockwise from `start` to `end`, each in degrees.
        ///
        /// Equal angles give a whole turn, as `missedArcs` reads a DXF `ARC` whose ends coincide:
        /// an arc from 0 to 360 is one, and no arc has no length.
        init(from start: Double, to end: Double) {
            self.start = Page.normalised(start)
            let sweep = Page.normalised(end - start)
            self.sweep = sweep < Self.leastSweep ? 360 : sweep
        }

        /// The sweep, in degrees, under which the two angles of an arc are taken as equal: what
        /// turning the reference onto the paper can leave of a difference of none.
        static let leastSweep = 1e-9

        /// The span counterclockwise from `start` for `sweep` degrees, which is from 0 to 360.
        init(from start: Double, sweeping sweep: Double) {
            self.start = Page.normalised(start)
            self.sweep = sweep
        }

        private init(start: Double, sweep: Double) {
            self.start = start
            self.sweep = sweep
        }

        /// The degrees that lie in both spans.
        ///
        /// Two long spans can share two separate stretches, one at each end: both are counted.
        func shared(with other: ArcSpan) -> Double {
            // `other` seen from this span's start runs from `offset` to `offset + other.sweep`,
            // and this span is 0 to `sweep` and, a turn later, 360 to `360 + sweep`.
            let offset = Page.normalised(other.start - start)
            let reach = offset + other.sweep
            let first = max(0, min(sweep, reach) - offset)
            let second = max(0, min(360 + sweep, reach) - 360)
            return min(first + second, min(sweep, other.sweep))
        }

        /// The degrees between the two spans the shorter way round: 0 where they share an angle
        /// or touch.
        func gap(to other: ArcSpan) -> Double {
            let after = Page.normalised(other.start - start)
            let before = Page.normalised(start - other.start)
            guard after > sweep, before > other.sweep else { return 0 }
            return min(after - sweep, before - other.sweep)
        }

        /// How well the two spans correspond: the degrees in both over the degrees in either, 1
        /// for the same span and 0 for spans that share no more than a point.
        func correspondence(with other: ArcSpan) -> Double {
            let both = shared(with: other)
            let either = min(360, sweep + other.sweep - both)
            return either > 0 ? both / either : 0
        }
    }
}
