// ArcChains.swift
// OCCTSwiftPDF
//
// Spike tooling: which arcs of a reference lie end to end on one circle. A reference may draw
// one arc as two or more (an arc cut where it crosses 0 degrees, a circle in halves), and a PDF
// of the same sheet may draw it as one; `compareArcs` scores a fit that covers several such
// arcs against all of them together.

import Foundation
import SwiftDXF

extension PDF {
    /// The arcs of a reference, placed on the paper, and which of them start where another of the
    /// same circle ends.
    struct ArcChains: Sendable {
        /// An arc of the reference, placed on the paper.
        struct Arc: Sendable {
            var centre: DXF.Point2
            /// In millimetres on the paper.
            var radius: Double
            var span: ArcSpan

            /// The point of the arc `degrees` counterclockwise from its start.
            func point(after degrees: Double) -> DXF.Point2 {
                let angle: Double = (span.start + degrees) * Double.pi / 180
                return DXF.Point2(centre.x + radius * cos(angle), centre.y + radius * sin(angle))
            }
        }

        /// Arcs that follow one another counterclockwise, each starting where the one before
        /// ends.
        struct Run: Sendable, Equatable {
            /// Positions in ``ArcChains/arcs``, in order along the circle.
            var arcs: [Int]
            /// The last ends where the first starts: together they are a whole circle.
            var closed: Bool
            /// The angles they cover together.
            var span: ArcSpan
        }

        let arcs: [Arc]
        /// For each arc, the one that starts where it ends, or `nil`.
        private(set) var next: [Int?]
        /// For each arc, the one that ends where it starts, or `nil`.
        private(set) var previous: [Int?]
        /// How near an end and a start must be to meet, in millimetres on the paper.
        let join: Double

        /// The chains of `arcs`.
        ///
        /// Two arcs are joined where the end of one and the start of the other are within `join`
        /// millimetres and their centres and radii within ``PDF/sameCircleTolerance``, and no
        /// other arc of that circle ends or starts there: where three meet (an arc drawn twice)
        /// which two belong together is not given by the geometry, and none is joined, so the
        /// chains do not depend on the order of the file. An arc of a whole turn is in no chain.
        init(_ arcs: [Arc], join: Double = PDF.endJoinTolerance) {
            self.arcs = arcs
            self.join = join
            next = Array(repeating: nil, count: arcs.count)
            previous = Array(repeating: nil, count: arcs.count)
            let cell: Double = max(join, 0.01)
            func key(_ point: DXF.Point2, _ dx: Int = 0, _ dy: Int = 0) -> Int64? {
                guard let x = PieceEndIndex.index(point.x, cell: cell),
                    let y = PieceEndIndex.index(point.y, cell: cell)
                else { return nil }
                return PieceEndIndex.key(x + dx, y + dy)
            }
            let chained = arcs.indices.filter {
                arcs[$0].span.sweep < 360 && arcs[$0].radius.isFinite && arcs[$0].radius > 0
            }
            var starts: [Int64: [Int]] = [:]
            for position in chained {
                if let cell = key(arcs[position].point(after: 0)) {
                    starts[cell, default: []].append(position)
                }
            }
            var followers: [Int: [Int]] = [:]
            var arrivals = Array(repeating: 0, count: arcs.count)
            for position in chained {
                let arc = arcs[position]
                let end = arc.point(after: arc.span.sweep)
                var found: [Int] = []
                for dx in -1...1 {
                    for dy in -1...1 {
                        guard let cell = key(end, dx, dy) else { continue }
                        for other in starts[cell] ?? [] where other != position {
                            let candidate = arcs[other]
                            guard end.distance(to: candidate.point(after: 0)) <= join,
                                arc.centre.distance(to: candidate.centre)
                                    <= PDF.sameCircleTolerance,
                                abs(arc.radius - candidate.radius) <= PDF.sameCircleTolerance
                            else { continue }
                            found.append(other)
                        }
                    }
                }
                followers[position] = found
                for other in found { arrivals[other] += 1 }
            }
            for position in chained {
                guard let found = followers[position], found.count == 1, arrivals[found[0]] == 1
                else { continue }
                next[position] = found[0]
                previous[found[0]] = position
            }
        }

        /// Whether a fit of the angles `fit` covers the arc at `position`: lies along more than
        /// half of it.
        ///
        /// Half is where an end of the fit is nearer the far end of the arc than the near one.
        func covers(_ fit: ArcSpan, _ position: Int) -> Bool {
            let span = arcs[position].span
            return fit.shared(with: span) > span.sweep / 2
        }

        /// The arcs that `fit` covers and that lie end to end with the arc at `position`, that
        /// one among them, or `nil` where `fit` does not cover it.
        ///
        /// A closed run starts at its arc of the least position, so the run is the same whichever
        /// of its arcs is asked for.
        func run(holding position: Int, under fit: ArcSpan) -> Run? {
            guard covers(fit, position) else { return nil }
            var run = [position]
            var sweep: Double = arcs[position].span.sweep
            /// Whether the arc at `other` can be added without the run passing a whole turn.
            func fits(_ other: Int) -> Bool {
                let over: Double = sweep + arcs[other].span.sweep - 360
                let length: Double = over * Double.pi / 180 * arcs[other].radius
                return length <= join * Double(run.count + 1)
            }
            var closed = false
            while let last = run.last, let following = next[last], covers(fit, following) {
                if following == run[0] {
                    closed = true
                    break
                }
                guard fits(following) else { break }
                run.append(following)
                sweep += arcs[following].span.sweep
            }
            if closed, let least = run.min(), let at = run.firstIndex(of: least) {
                run = Array(run[at...] + run[..<at])
                return Run(arcs: run, closed: true, span: .whole)
            }
            while let before = previous[run[0]], before != run[run.count - 1],
                covers(fit, before), fits(before)
            {
                run.insert(before, at: 0)
                sweep += arcs[before].span.sweep
            }
            return Run(
                arcs: run, closed: false,
                span: ArcSpan(from: arcs[run[0]].span.start, sweeping: min(sweep, 360)))
        }
    }

    /// How near, in millimetres on the paper, the end of one reference arc and the start of
    /// another of its circle must be for ``compareArcs(_:with:placedBy:within:)`` to take the
    /// two as laid end to end.
    ///
    /// What a reference that holds its numbers in single precision leaves of one point written
    /// twice: up to 0.0001 mm from the centre, as much from the radius
    /// (``sameCircleTolerance``), and seven digits of an angle in degrees on a radius of a few
    /// hundred millimetres on the paper as much again.
    static let endJoinTolerance = 1e-3
}
