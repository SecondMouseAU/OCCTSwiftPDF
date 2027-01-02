// ShapeTextAttempt.swift
// OCCTSwiftPDF
//
// One reading of a cluster of shapes, kept so that a caller sees what every reading gave and not
// only the first: where the readings disagree, the strings they gave are the evidence.

import Foundation

extension PDF {
    /// One reading of a cluster, at one of ``ShapeTextOptions/readingPixels``.
    ///
    /// A size has one, or two where the first failed and the cluster was read again the other way
    /// round.
    public struct ShapeTextAttempt: Sendable, Equatable {
        /// The height, in pixels, the cluster was rendered at.
        public var pixels: Double
        /// What the recogniser read, where it read something.
        public var recognised: String?
        /// Whether this reading alone agreed with the shapes, or why it did not.
        public var outcome: ShapeTextOutcome
        /// The shapes were read turned half a turn from the way the cluster is first taken to
        /// run (left to right, or upward): the second try of a size whose first try failed.
        public var isReversed = false
    }
}
