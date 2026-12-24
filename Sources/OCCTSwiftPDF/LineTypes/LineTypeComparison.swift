// LineTypeComparison.swift
// OCCTSwiftPDF
//
// Spike tooling: what a line type comparison reports for a page's drawing against a reference
// drawing of the same sheet.

import Foundation
import SwiftDXF

extension PDF {
    /// The line type of each stroked entity of a page's drawing beside that of the reference
    /// geometry it lies along; see ``compareLineTypes(_:with:placedBy:within:coverage:)``.
    public struct LineTypeComparison: Sendable {
        /// The entities with reference geometry of one kind (solid or dashed) along them.
        public var matches: [LineTypeMatch] = []
        /// The entities that lie along solid reference geometry and along dashed reference
        /// geometry at once (one drawn over the other), so that the reference does not say which
        /// they are: their number and their length, in millimetres on the paper.
        public var ambiguous = 0
        public var ambiguousLength = 0.0
        /// The entities with no reference geometry along enough of them.
        public var unmatched = 0
        public var unmatchedLength = 0.0

        /// The matches whose two sides are both solid or both dashed.
        public var agreeing: [LineTypeMatch] { matches.filter(\.agrees) }
        /// The matches where one side is solid and the other dashed.
        public var disagreeing: [LineTypeMatch] { matches.filter { !$0.agrees } }
    }
}
