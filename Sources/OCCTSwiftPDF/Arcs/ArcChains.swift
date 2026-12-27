// ArcChains.swift
// OCCTSwiftPDF
//
// Spike tooling: which arcs of a reference lie end to end on one circle. A reference may draw
// one arc as two or more (an arc cut where it crosses 0 degrees, a circle in halves), and a PDF
// of the same sheet may draw it as one; `compareArcs` scores a fit that covers several such
// arcs, as seen from their centres, against all of them together.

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

        /// Arcs that lie end to end, all there are of them: an arc that is one of several
        /// ended and begun by others.
        struct Chain: Sendable, Equatable {
            /// Positions in ``ArcChains/arcs``, in order along the circle; where the chain
            /// closes, from the arc of the least position.
            var arcs: [Int]
            /// The last ends where the first starts, and together they are one turn.
            var closed: Bool
        }

        let arcs: [Arc]
        /// For each arc, the one that starts where it ends, or `nil`.
        private(set) var next: [Int?]
        /// For each arc, the one that ends where it starts, or `nil`.
        private(set) var previous: [Int?]
        /// The chains: every arc that meets another is in one, and in one only.
        private(set) var chains: [Chain] = []
        /// For each arc, the position in ``chains`` of its chain, or `nil` for an arc that
        /// meets no other.
        private(set) var chainOf: [Int?]
        /// For each arc of a chain, its position in ``Chain/arcs``; 0 for any other.
        private(set) var placeOf: [Int]
        /// For an arc drawn twice or more, the first in the file of its group of copies (the same
        /// circle and the same two ends), which stands for it in the chains; `nil` for that
        /// first and for any other.
        let twin: [Int?]
        /// How near an end and a start must be to meet, in millimetres on the paper.
        let join: Double

        /// The chains of `arcs`.
        ///
        /// Two arcs are joined where the end of one and the start of the other are within `join`
        /// millimetres and their centres and radii within ``PDF/sameCircleTolerance``, and no
        /// other arc of that circle ends or starts there: where three meet which two belong
        /// together is not given by the geometry, and none is joined, so the chains do not
        /// depend on the order of the file. An arc drawn twice is no third arc (issue 120): of
        /// arcs of one circle with the same two ends, the first in the file stands for all of
        /// them (``twin``), and the others are in no chain. The copies of an arc are those
        /// joined to it by pairs that are the same within the tolerances, so three arcs each
        /// within the tolerance of the next are one group whichever is first in the file. Three more kinds of arc are in no
        /// chain:
        ///
        /// - an arc of a whole turn, which has no end to meet at;
        /// - an arc no longer than `join`, whose two ends are one point as far as meeting can
        ///   tell, so that two such arcs would each follow the other;
        /// - arcs that meet end to end and together pass a whole turn, or come back to their
        ///   start without making one. They lie over one another, which one arc drawn in
        ///   pieces does not, and where to cut them is not given by the geometry.
        ///
        /// A turn is 360 degrees give or take `join` for each joint, as a length on the circle:
        /// each joint may be that far out.
        init(_ arcs: [Arc], join: Double = PDF.endJoinTolerance) {
            self.arcs = arcs
            self.join = join
            next = Array(repeating: nil, count: arcs.count)
            previous = Array(repeating: nil, count: arcs.count)
            chainOf = Array(repeating: nil, count: arcs.count)
            placeOf = Array(repeating: 0, count: arcs.count)
            let cell: Double = max(join, 0.01)
            func key(_ point: DXF.Point2, _ dx: Int = 0, _ dy: Int = 0) -> Int64? {
                guard let x = PieceEndIndex.index(point.x, cell: cell),
                    let y = PieceEndIndex.index(point.y, cell: cell)
                else { return nil }
                return PieceEndIndex.key(x + dx, y + dy)
            }
            let long = arcs.indices.filter {
                let arc = arcs[$0]
                guard arc.span.sweep < 360, arc.radius.isFinite, arc.radius > 0 else {
                    return false
                }
                return arc.span.sweep * Double.pi / 180 * arc.radius > join
            }
            // An arc drawn twice: arcs of the same circle, start and end. Both run
            // counterclockwise, so the same two ends are the same side of the circle unless one
            // is next to nothing and the other next to a turn, which the sweeps say. "The same
            // within a tolerance" does not carry from one pair to the next, so the copies are
            // the arcs joined by such pairs, however many pairs lie between two of them, and
            // the first in the file of each such group stands for it: which arcs are copies
            // does not depend on the order of the file.
            var starts: [Int64: [Int]] = [:]
            for position in long {
                if let cell = key(arcs[position].point(after: 0)) {
                    starts[cell, default: []].append(position)
                }
            }
            var group: [Int] = Array(arcs.indices)
            /// The least position of the group of `position`.
            func head(_ position: Int) -> Int {
                var at = position
                while group[at] != at { at = group[at] }
                var walk = position
                while group[walk] != at {
                    let above = group[walk]
                    group[walk] = at
                    walk = above
                }
                return at
            }
            for position in long {
                let arc = arcs[position]
                let start = arc.point(after: 0)
                let end = arc.point(after: arc.span.sweep)
                for dx in -1...1 {
                    for dy in -1...1 {
                        guard let cell = key(start, dx, dy) else { continue }
                        for other in starts[cell] ?? [] where other < position {
                            let candidate = arcs[other]
                            guard start.distance(to: candidate.point(after: 0)) <= join,
                                end.distance(to: candidate.point(after: candidate.span.sweep))
                                    <= join,
                                arc.centre.distance(to: candidate.centre)
                                    <= PDF.sameCircleTolerance,
                                abs(arc.radius - candidate.radius) <= PDF.sameCircleTolerance,
                                abs(arc.span.sweep - candidate.span.sweep) < 180
                            else { continue }
                            let (a, b) = (head(position), head(other))
                            group[max(a, b)] = min(a, b)
                        }
                    }
                }
            }
            var twin: [Int?] = Array(repeating: nil, count: arcs.count)
            var first: [Int] = []
            for position in long {
                let stands = head(position)
                if stands == position { first.append(position) } else { twin[position] = stands }
            }
            self.twin = twin
            let chained = first
            // What follows a group of copies is what starts where any of them ends, and it
            // follows as a group: an end and a start meet whichever copy is first in the file.
            var followers: [Int: [Int]] = [:]
            var arrivals = Array(repeating: 0, count: arcs.count)
            for position in long {
                let arc = arcs[position]
                let end = arc.point(after: arc.span.sweep)
                let stands = head(position)
                for dx in -1...1 {
                    for dy in -1...1 {
                        guard let cell = key(end, dx, dy) else { continue }
                        for other in starts[cell] ?? [] {
                            let candidate = arcs[other]
                            let follows = head(other)
                            guard follows != stands,
                                followers[stands]?.contains(follows) != true,
                                end.distance(to: candidate.point(after: 0)) <= join,
                                arc.centre.distance(to: candidate.centre)
                                    <= PDF.sameCircleTolerance,
                                abs(arc.radius - candidate.radius) <= PDF.sameCircleTolerance
                            else { continue }
                            followers[stands, default: []].append(follows)
                            arrivals[follows] += 1
                        }
                    }
                }
            }
            for position in chained {
                guard let found = followers[position], found.count == 1, arrivals[found[0]] == 1
                else { continue }
                next[position] = found[0]
                previous[found[0]] = position
            }
            gather()
        }

        /// Puts the arcs that meet into ``chains``, and parts those that are no chain.
        private mutating func gather() {
            var seen = Array(repeating: false, count: arcs.count)
            /// The arcs from `first` on, each the next of the one before.
            func walk(from first: Int) -> [Int] {
                var members = [first]
                seen[first] = true
                while let following = next[members[members.count - 1]], !seen[following] {
                    members.append(following)
                    seen[following] = true
                }
                return members
            }
            // The open ones from the arc that follows none, then what is left, which goes
            // round: in the order of the positions, so from the least of each.
            var found: [(arcs: [Int], round: Bool)] = []
            for position in arcs.indices where previous[position] == nil && next[position] != nil {
                found.append((walk(from: position), false))
            }
            for position in arcs.indices where !seen[position] && next[position] != nil {
                found.append((walk(from: position), true))
            }
            for (members, round) in found {
                let sweep: Double = members.reduce(0) { $0 + arcs[$1].span.sweep }
                let over: Double = (sweep - 360) * Double.pi / 180 * arcs[members[0]].radius
                let slack: Double = join * Double(members.count)
                guard round ? abs(over) <= slack : over <= slack else {
                    for position in members {
                        next[position] = nil
                        previous[position] = nil
                    }
                    continue
                }
                for (place, position) in members.enumerated() {
                    chainOf[position] = chains.count
                    placeOf[position] = place
                }
                chains.append(Chain(arcs: members, closed: round))
            }
        }

        /// Whether a fit that is seen under the angles `seen` from the centre of the arc at
        /// `position` covers that arc.
        ///
        /// It does where it lies along more than half of the arc: half is where an end of
        /// the fit is nearer the far end of the arc than the near one. This is the first case
        /// of ``PDF/lies(_:along:onCircle:)`` asked of the arc in place of the fit, and from
        /// the same place, the arc's centre, where the fit's own angles were asked before
        /// (issue 134): a short fit with a loose centre has by its own angles two or three
        /// times the angle it is seen under, and a fitted circle has every angle. The other
        /// two cases are not carried over. An arc shorter than the noise of an end that the
        /// fit stops short of is not covered: taken in, it moved the end the fit is measured
        /// to away from the fit's own on 16 fits of the pairs and nearer on one. Nor is an
        /// arc covered by the fit's own angles where it is near the fit along its circle,
        /// as a reference placed off is asked: the arc beside the fit's own is as near.
        func covers(_ seen: ArcSpan, _ position: Int) -> Bool {
            let arc = arcs[position]
            return seen.shared(with: arc.span) > arc.span.sweep / 2
        }

        /// The runs of two or more arcs of the chain at `chain` that a fit seen under the
        /// angles `fit` from the chain's centre covers (``covers(_:_:)``).
        func runs(of chain: Int, under fit: ArcSpan) -> [Run] {
            runs(of: chain) { _ in fit }
        }

        /// The runs of two or more arcs of the chain at `chain` that a fit covers, one after
        /// another: each as long as it can be, so no arc is in two.
        ///
        /// `seen` gives the angles the fit is seen under from the centre of the arc at a
        /// position, and each arc is asked of those (``covers(_:_:)``): the arcs of a chain
        /// are of one circle within ``PDF/sameCircleTolerance``, and each has its own centre
        /// in the file. Where the fit covers every arc of a chain that closes, the one run is
        /// closed: the reference's circle, whatever of it the fit leaves out. The cost is
        /// the length of the chain, and what `seen` costs for each arc of it.
        func runs(of chain: Int, seen: (Int) -> ArcSpan) -> [Run] {
            let members = chains[chain].arcs
            let covered = members.map { covers(seen($0), $0) }
            // A chain that closes is read from after an arc that is not covered, so that a
            // run across its first arc is not cut there.
            var first = 0
            if chains[chain].closed {
                guard let gap = covered.firstIndex(of: false) else {
                    return [Run(arcs: members, closed: true, span: .whole)]
                }
                first = gap + 1
            }
            var found: [Run] = []
            var run: [Int] = []
            var sweep = 0.0
            func end() {
                if run.count > 1 {
                    found.append(
                        Run(
                            arcs: run, closed: false,
                            span: ArcSpan(
                                from: arcs[run[0]].span.start, sweeping: min(sweep, 360))))
                }
                run = []
                sweep = 0
            }
            for step in 0..<members.count {
                let place = (first + step) % members.count
                guard covered[place] else {
                    end()
                    continue
                }
                run.append(members[place])
                sweep += arcs[members[place]].span.sweep
            }
            end()
            return found
        }

        /// The run of two or more arcs that `fit` covers with the arc at `position` among them,
        /// or `nil`.
        ///
        /// For one arc: the cost is the length of its chain, so the runs of a whole chain are
        /// asked of ``runs(of:under:)`` once.
        func run(holding position: Int, under fit: ArcSpan) -> Run? {
            guard let chain = chainOf[position] else { return nil }
            return runs(of: chain, under: fit).first { $0.arcs.contains(position) }
        }
    }

    /// How near, in millimetres on the paper, the end of one reference arc and the start of
    /// another of its circle must be for ``compareArcs(_:with:placedBy:within:onCircle:)`` to
    /// take the two as laid end to end.
    ///
    /// What a reference that holds its numbers in single precision leaves of one point written
    /// twice: up to 0.0001 mm from the centre, as much from the radius
    /// (``sameCircleTolerance``), and seven digits of an angle in degrees on a radius of a few
    /// hundred millimetres on the paper as much again.
    static let endJoinTolerance = 1e-3
}
