// ArcParting.swift
// OCCTSwiftPDF
//
// Spike tooling: which fits `compareArcs` gives another reference because they lie along the
// same stretch of one reference as another fit, and the reference has a circle or arc beside
// it that no fit has (issue 127). The moves are chosen from the fits and the references alone:
// the order of the fits says nothing, and that of the reference's file only which of two
// references with the same numbers a fit is given.

import Foundation

extension PDF {
    /// The moves that part fits which share a stretch of a reference.
    struct ArcParting {
        /// Another reference a fit could have been paired with.
        struct Place {
            /// Where it is among the options of its fit.
            var number: Int
            /// The group of copies of each circle or arc it is (``PDF/copyGroups(of:)``), in
            /// ascending order.
            var groups: [Int]
            /// How much worse the fit is on it than on the reference it has, in millimetres
            /// on the paper: by the end error where it has one on both, and else by how far
            /// it is off the circle of each.
            var worse: Double
            /// The end error of the fit on it, in millimetres on the paper; infinite where
            /// it has none there.
            var ends: Double
            /// Its centre, radius and angles, by which two places as good are told apart.
            var key: [Double]
        }

        /// A fit, by its position among the stretches, and the option it is given.
        struct Move: Equatable {
            var fit: Int
            var number: Int
        }

        /// One stroke, with every copy of it, and a place that is free for all of them.
        private struct Offer {
            var stroke: Int
            /// The option of each copy, in the order of the stroke's members.
            var numbers: [Int]
            var groups: [Int]
            var worse: Double
            var ends: Double
            var fit: [Double]
            var place: [Double]
        }

        /// The moves for `stretches`, the stretch of each matched fit on the reference it has.
        ///
        /// `taken` holds the group of copies of every circle and arc that a fit has, and
        /// `places` gives what else the fit at a position may have. A place is free where
        /// no group of it is taken: a reference drawn twice with a fit on one copy is not
        /// free on the other, since that would put two fits on one circle.
        ///
        /// Fits that are one stroke drawn twice (``ArcStretch/isCopy(of:)``) and share their
        /// reference are one stroke here, and move together or not at all: to a place that
        /// each of them may have, by the worst of them. A stroke that shares its stretch
        /// with a fit that is no copy of it is offered every free place that is no more
        /// than ``PDF/partingTolerance`` worse. The offers of all strokes are then taken in
        /// order, the least worse first; of those as good, the one with the smaller end
        /// error on its place first, since two places a fit is as far off the circle of may
        /// differ in that (issue 122), and one with no end error there last; of those alike
        /// in that too, by the numbers of the fit
        /// (centre, radius, angles) and then of the place, so that the order of the fits
        /// does not say which, and the order of the file only between two places with the
        /// same numbers. An offer is taken where its stroke has not moved, still shares its
        /// stretch with a fit that has not moved, and its place is still free.
        ///
        /// A place is free or not by the first pairing and by the moves made: a reference
        /// that a move leaves without a fit (a moved fit that covered two arcs laid end to
        /// end, of which the other fit has one) is not given to a later move. Giving it
        /// would make a chain of moves whose end hangs on their order, and this step moves
        /// a fit once, to a place the first pairing left without a fit.
        ///
        /// The cost is that of ``PDF/sharing(_:)``, and for each offer the fits on the
        /// stroke's reference.
        static func moves(
            _ stretches: [ArcStretch], taken: Set<Int>, places: (Int) -> [Place]
        ) -> [Move] {
            var strokes = DisjointSets(count: stretches.count)
            var shared = Array(repeating: false, count: stretches.count)
            PDF.forEachSharedPair(stretches) { first, second, copy in
                if copy {
                    strokes.union(first, second)
                } else {
                    shared[first] = true
                    shared[second] = true
                }
            }
            guard shared.contains(true) else { return [] }
            let stroke: [Int] = stretches.indices.map { strokes.find($0) }
            var members: [Int: [Int]] = [:]
            for fit in stretches.indices { members[stroke[fit], default: []].append(fit) }

            var offers: [Offer] = []
            for (root, fits) in members where fits.contains(where: { shared[$0] }) {
                let offered: [[Place]] = fits.map(places)
                guard let key = fits.map({ Self.key(stretches[$0]) }).min(by: Self.precedes)
                else { continue }
                for place in offered[0] where place.groups.allSatisfy({ !taken.contains($0) }) {
                    var numbers = [place.number]
                    var worse = place.worse
                    var ends = place.ends
                    for others in offered.dropFirst() {
                        guard let same = others.first(where: { $0.groups == place.groups })
                        else { break }
                        numbers.append(same.number)
                        worse = max(worse, same.worse)
                        ends = max(ends, same.ends)
                    }
                    guard numbers.count == fits.count, worse <= PDF.partingTolerance else {
                        continue
                    }
                    offers.append(
                        Offer(
                            stroke: root, numbers: numbers, groups: place.groups, worse: worse,
                            ends: ends, fit: key, place: place.key))
                }
            }
            offers.sort { first, second in
                if first.worse != second.worse { return first.worse < second.worse }
                if first.ends != second.ends { return first.ends < second.ends }
                if first.fit != second.fit { return Self.precedes(first.fit, second.fit) }
                if first.place != second.place { return Self.precedes(first.place, second.place) }
                return first.numbers[0] < second.numbers[0]
            }

            // The fits on each place, to ask whether a stroke still shares its stretch.
            var holders: [Int: [Int]] = [:]
            for (fit, stretch) in stretches.enumerated() {
                for place in stretch.places { holders[place, default: []].append(fit) }
            }
            var taken = taken
            var moved = Array(repeating: false, count: stretches.count)
            var moves: [Move] = []
            for offer in offers {
                guard let fits = members[offer.stroke], let first = fits.first, !moved[first],
                    offer.groups.allSatisfy({ !taken.contains($0) })
                else { continue }
                let shares = fits.contains { fit in
                    stretches[fit].places.contains { place in
                        (holders[place] ?? []).contains { other in
                            !moved[other] && stroke[other] != offer.stroke
                                && stretches[fit].shares(with: stretches[other])
                        }
                    }
                }
                guard shares else { continue }
                for (fit, number) in zip(fits, offer.numbers) {
                    moved[fit] = true
                    moves.append(Move(fit: fit, number: number))
                }
                taken.formUnion(offer.groups)
            }
            return moves
        }

        /// The numbers of a fit, by which two strokes with offers as good are told apart.
        private static func key(_ stretch: ArcStretch) -> [Double] {
            [
                stretch.centre.x, stretch.centre.y, stretch.radius, stretch.own.start,
                stretch.own.sweep,
            ]
        }

        /// Whether `first` is before `second`, number by number.
        private static func precedes(_ first: [Double], _ second: [Double]) -> Bool {
            first.lexicographicallyPrecedes(second)
        }
    }
}
