// LineTypeMatch.swift
// OCCTSwiftPDF
//
// Spike tooling: one entity of a page's drawing and the reference entity it lies along, with the
// line type of each.

import Foundation
import SwiftDXF

extension PDF {
    /// Measurement tooling, not part of the reader: an entity of a page's drawing matched by
    /// coordinates with reference geometry, and the line type each has.
    public struct LineTypeMatch: Sendable, Equatable {
        /// The index of the entity in the page's drawing.
        public var entity: Int
        /// The index of the reference entity that lies along the most of it.
        public var reference: Int
        /// The entity's length, in millimetres on the paper.
        public var length: Double
        /// The fraction of the entity that lies along reference geometry of the matched line
        /// type.
        public var covered: Double
        /// The entity's line type, as the page's drawing names it.
        public var lineType: String
        /// One period of the entity's line type, a dash positive and a gap negative, in
        /// millimetres on the paper; empty for a solid line.
        public var pattern: [Double]
        /// The reference entity's line type, resolved through its layer where it is `BYLAYER`.
        public var referenceLineType: String
        /// One period of the reference's line type, as its `LTYPE` record has it, in the
        /// reference's own units and before any line type scale; empty for a solid line.
        public var referencePattern: [Double]

        /// Whether the entity was stroked with a dash pattern.
        public var isDashed: Bool { !pattern.isEmpty }
        /// Whether the reference's line type has a pattern.
        public var referenceIsDashed: Bool { !referencePattern.isEmpty }
        /// Whether both are solid or both dashed.
        public var agrees: Bool { isDashed == referenceIsDashed }
        /// Whether both are dashed with the same number of dashes and gaps in a period, so a
        /// plain dash is told from a chain line.
        public var samePatternShape: Bool {
            isDashed && referenceIsDashed && pattern.count == referencePattern.count
        }
    }
}
