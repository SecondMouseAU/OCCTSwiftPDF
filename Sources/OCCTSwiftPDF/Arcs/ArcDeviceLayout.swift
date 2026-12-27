// ArcDeviceLayout.swift
// OCCTSwiftPDF
//
// Spike tooling: what a driver that lays a sheet out in whole device units makes of a whole
// circle, so that `compareArcs` does not read the driver's rounding as the reader's error
// (issue 140). Such a driver draws a circle in a square box of an odd number of units, so its
// radius is a whole number of units less a half: 0.5 to 1.5 units under the reference's where
// the fraction of the reference's radius is dropped, and up to one unit under or half a unit
// over where the radius is rounded to the nearest unit. The reader's circle is the one the PDF
// draws (`okf/experiments/option-1-spike.md`, "Circles a driver laid out in whole device
// units").

import Foundation

extension PDF {
    /// The layout in whole device units that the whole circles of a sheet show.
    public struct DeviceLayout: Sendable, Equatable {
        /// Which whole number of units a driver made of a reference radius.
        public enum Rule: String, Sendable {
            /// The radius with its fraction dropped: the reference's radius is from `k` up
            /// to `k + 1` units for a circle drawn at `k - 1/2`.
            case truncated
            /// The whole number nearest the radius: the reference's radius is within half a
            /// unit of `k`.
            case nearest
            /// The sheet's circles do not say which: a reference radius that either rule
            /// allows is taken.
            case either
        }

        /// The device step of the page, in millimetres on the paper.
        public var step: Double
        /// The rule the sheet's own circles show.
        public var rule: Rule

        /// How far, in units, a drawn radius may be from a whole number and a half.
        ///
        /// The fit of four curves is within 0.0013 mm of half their box on the sheets the
        /// rule was read from, which is 0.06 of the finest unit a page's grid has there
        /// (0.0212 mm, 1200 to the inch).
        static let onHalf = 0.06

        /// The share of a sheet's whole turns of curves that must be drawn at a whole
        /// number of units and a half for the sheet to show a layout in units.
        ///
        /// Four in five, as the census the rule was read from asked. Every sheet of the
        /// driver's has all of them there, and a sheet whose pen positions lie on a grid
        /// while its circles do not has 0.11 to 0.77 of them.
        static let leastShare = 0.8

        /// The fewest whole turns of curves that show a layout.
        static let fewestTurns = 5

        /// The fewest different radii, in units, among the turns drawn at a whole number
        /// and a half for a sheet to show a layout, and the fewest among the turns that
        /// say which rule it follows for them to say so.
        ///
        /// A radius is within ``onHalf`` of a half by chance about one time in eight, so
        /// three different radii are all there by chance about one time in five hundred.
        /// Equal circles are one sample of that, however many there are (five equal holes
        /// say what one says), so radii are counted and not turns.
        static let fewestRadii = 3

        /// How far, in units, a reference radius may be past the end of the range a rule
        /// allows and still follow it.
        ///
        /// The reference's radius is placed on the paper by a scale that was fitted, and is
        /// held in the file to seven digits: one of exactly `k` units computes as a hair
        /// under, and on two sheets of the pairs a turn of 2.5 units has a reference of
        /// 2.955 units. Less than ``onHalf``, so that a reference of the turn's own radius
        /// is never the nearest unit's by this alone.
        static let atBoundary = 0.05

        /// How far, in units, a whole turn of curves may be from the reference circle the
        /// layout gives for it, where that is more than the on-circle tolerance of the
        /// comparison: the distance between the two centres and the difference of the two
        /// radii, added.
        ///
        /// A turn is drawn up to a unit and a half inside its circle (``Rule/truncated``),
        /// and its box is laid on whole units, which with the placement puts its centre a
        /// unit or so from the reference's: two and a half together, so the centre may be
        /// up to two units off where the radius is half a unit short and one where it is a
        /// unit and a half short. (On the paired sheets the turns the rule takes are 0.98 to
        /// 1.58 units off centre and 0.79 to 1.44 short.) For a turn that goes round the
        /// centre of its circle the sum is the distance of its farthest point from the
        /// circle; the sum is asked so that a small ring wholly outside a circle, every
        /// point of which is near it, is not taken. With the default tolerance of 0.2 mm
        /// this is more than the tolerance only on a grid coarser than 0.08 mm: 0.212 mm
        /// at 300 to the inch, where the tolerance left a turn on the next circle in
        /// (issue 151), and 0.106 and 0.053 mm at 600 and 1200, where it changes nothing.
        /// On a grid coarser than any of the pairs the length grows with the unit, and the
        /// comparison caps it at its bound (0.5 mm, reached at 127 to the inch).
        static let farthestUnits = 2.5

        /// The whole number of units `k` for which `radius`, in millimetres on the paper,
        /// is `k - 1/2` units within ``onHalf``, or `nil` for a radius that is not drawn so.
        public func units(ofRadius radius: Double) -> Int? {
            let over: Double = radius / step + 0.5
            let whole: Double = over.rounded()
            guard whole >= 1, whole < 1e9, abs(over - whole) <= Self.onHalf else { return nil }
            return Int(whole)
        }

        /// Whether a circle drawn at the radius `drawn` is what the driver makes of a
        /// reference circle of the radius `reference`, both in millimetres on the paper.
        ///
        /// `drawn` is `k - 1/2` units, and `reference` is from `k` up to `k + 1` units
        /// (``Rule/truncated``), within half a unit of `k` (``Rule/nearest``) or either
        /// (``Rule/either``), each range taken ``atBoundary`` wider at both ends.
        public func follows(drawn: Double, reference: Double) -> Bool {
            guard let whole = units(ofRadius: drawn) else { return false }
            let over: Double = reference / step - Double(whole)
            let dropped = over >= -Self.atBoundary && over < 1 + Self.atBoundary
            let rounded = abs(over) <= 0.5 + Self.atBoundary
            switch rule {
            case .truncated: return dropped
            case .nearest: return rounded
            case .either: return dropped || rounded
            }
        }

        /// The layout that whole turns of curves show on a page whose device step is `step`
        /// millimetres on the paper, or `nil` where they show none.
        ///
        /// `turns` has, for each whole turn of curves the page has, its radius and the radii
        /// of the reference's whole circles it may be paired with, all in millimetres on the
        /// paper. The sheet is laid out in units where there are ``fewestTurns`` of them,
        /// ``leastShare`` are drawn at a whole number of units and a half, and those are of
        /// ``fewestRadii`` different radii. Which rule it follows is read from the turns
        /// that have one reference circle to be paired with, so that the answer does not
        /// hang on a choice between two; a circle the reference draws twice, the radii
        /// within ``PDF/sameCircleTolerance``, is one. Those whose reference is over half a
        /// unit above `k` are the fraction dropped and cannot be the nearest, and those
        /// whose reference is under `k` are the nearest and cannot be the fraction dropped,
        /// each by more than ``atBoundary``. The rule is the one that turns of
        /// ``fewestRadii`` different radii say and that more radii say than say the other;
        /// with fewer, or as many for each, it is ``Rule/either``.
        static func shown(
            step: Double, turns: [(radius: Double, references: [Double])]
        ) -> DeviceLayout? {
            guard step > 0, step.isFinite, turns.count >= fewestTurns else { return nil }
            var layout = DeviceLayout(step: step, rule: .either)
            var onHalf = 0
            var radii = Set<Int>()
            var dropped = Set<Int>()
            var rounded = Set<Int>()
            for turn in turns {
                guard let whole = layout.units(ofRadius: turn.radius) else { continue }
                onHalf += 1
                radii.insert(whole)
                guard let reference = turn.references.first,
                    turn.references.allSatisfy({
                        abs($0 - reference) <= PDF.sameCircleTolerance
                    })
                else { continue }
                let over: Double = reference / step - Double(whole)
                if over > 0.5 + atBoundary, over < 1 + atBoundary { dropped.insert(whole) }
                if over < -atBoundary, over >= -0.5 - atBoundary { rounded.insert(whole) }
            }
            guard Double(onHalf) >= leastShare * Double(turns.count),
                radii.count >= fewestRadii
            else { return nil }
            if dropped.count >= fewestRadii, dropped.count > rounded.count {
                layout.rule = .truncated
            }
            if rounded.count >= fewestRadii, rounded.count > dropped.count {
                layout.rule = .nearest
            }
            return layout
        }
    }
}
