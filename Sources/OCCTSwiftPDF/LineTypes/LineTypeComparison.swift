// LineTypeComparison.swift
// OCCTSwiftPDF
//
// Spike tooling: what a line type comparison reports for a page's drawing against a reference
// drawing of the same sheet.

import Foundation
import SwiftDXF

extension PDF {
    /// Measurement tooling, not part of the reader (as ``Comparison`` is): the line type of each
    /// stroked entity of a page's drawing beside that of the reference geometry it lies along.
    ///
    /// See ``compareLineTypes(_:with:placedBy:within:coverage:)``. Every stroked entity is in
    /// exactly one of ``matches``, ``ambiguous``, ``unknownReference``, ``partial`` and
    /// ``unmatched``.
    public struct LineTypeComparison: Sendable {
        /// The entities with reference geometry of one line type along them, solid or dashed.
        public var matches: [LineTypeMatch] = []
        /// The number of entities that lie along a solid reference line type and along a dashed
        /// one at once (one drawn over the other), so that the reference does not say which they
        /// are.
        public var ambiguous = 0
        /// The length of the ``ambiguous`` entities, in millimetres on the paper.
        public var ambiguousLength = 0.0
        /// The number of entities that lie along reference geometry whose line type has no
        /// record in the reference's table (and is not `Continuous`), so that whether the
        /// reference is dashed there is not known.
        public var unknownReference = 0
        /// The length of the ``unknownReference`` entities, in millimetres on the paper.
        public var unknownReferenceLength = 0.0
        /// The number of entities with reference geometry along enough of them, but of no one
        /// line type along enough: part of the entity lies on one line type and part on another.
        public var partial = 0
        /// The length of the ``partial`` entities, in millimetres on the paper.
        public var partialLength = 0.0
        /// The number of entities with no reference geometry along enough of them.
        public var unmatched = 0
        /// The length of the ``unmatched`` entities, in millimetres on the paper.
        public var unmatchedLength = 0.0
        /// The entities counted in ``ambiguous``, by index in the page's drawing.
        public var ambiguousEntities: [Int] = []
        /// The entities counted in ``unknownReference``, by index in the page's drawing.
        public var unknownReferenceEntities: [Int] = []
        /// The entities counted in ``partial``, by index in the page's drawing.
        public var partialEntities: [Int] = []
        /// The entities counted in ``unmatched``, by index in the page's drawing.
        public var unmatchedEntities: [Int] = []

        /// The matches whose two sides are both solid or both dashed.
        public var agreeing: [LineTypeMatch] { matches.filter(\.agrees) }
        /// The matches where one side is solid and the other dashed.
        public var disagreeing: [LineTypeMatch] { matches.filter { !$0.agrees } }
    }
}
