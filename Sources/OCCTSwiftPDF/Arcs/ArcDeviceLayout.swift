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
        ///
        /// A radius is within ``onHalf`` of a half by chance about one time in eight, so
        /// four of five are there by chance under one time in a thousand.
        static let fewestTurns = 5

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
        /// (``Rule/either``).
        public func follows(drawn: Double, reference: Double) -> Bool {
            guard let whole = units(ofRadius: drawn) else { return false }
            let over: Double = reference / step - Double(whole)
            let dropped = over >= 0 && over < 1
            let rounded = abs(over) <= 0.5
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
        /// paper. The sheet is laid out in units where there are ``fewestTurns`` of them and
        /// ``leastShare`` are drawn at a whole number of units and a half. Which rule it
        /// follows is read from the turns that have one reference circle to be paired with,
        /// so that the answer does not hang on a choice between two: those whose reference
        /// is over half a unit above `k` are the fraction dropped and cannot be the nearest,
        /// those whose reference is under `k` are the nearest and cannot be the fraction
        /// dropped, and the more of the two says which. Where neither is more it is
        /// ``Rule/either``.
        static func shown(
            step: Double, turns: [(radius: Double, references: [Double])]
        ) -> DeviceLayout? {
            guard step > 0, step.isFinite, turns.count >= fewestTurns else { return nil }
            var layout = DeviceLayout(step: step, rule: .either)
            var onHalf = 0
            var dropped = 0
            var rounded = 0
            for turn in turns {
                guard let whole = layout.units(ofRadius: turn.radius) else { continue }
                onHalf += 1
                guard turn.references.count == 1 else { continue }
                let over: Double = turn.references[0] / step - Double(whole)
                if over > 0.5, over < 1 { dropped += 1 }
                if over < 0, over >= -0.5 { rounded += 1 }
            }
            guard Double(onHalf) >= leastShare * Double(turns.count) else { return nil }
            if dropped > rounded { layout.rule = .truncated }
            if rounded > dropped { layout.rule = .nearest }
            return layout
        }
    }
}
