// ShapeTextAttempt.swift
// OCCTSwiftPDF
//
// One reading of a cluster of shapes, kept so that a caller sees what every reading gave and not
// only the first: where the readings disagree, the strings they gave are the evidence.

import Foundation

extension PDF {
    /// One reading of a cluster, at one of ``ShapeTextOptions/readingPixels``.
    public struct ShapeTextAttempt: Sendable, Equatable {
        /// The height, in pixels, the cluster was rendered at.
        public var pixels: Double
        /// What the recogniser read, where it read something.
        public var recognised: String?
        /// Whether this reading alone agreed with the shapes, or why it did not.
        public var outcome: ShapeTextOutcome
    }
}
