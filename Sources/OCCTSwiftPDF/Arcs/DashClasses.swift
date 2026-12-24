// DashClasses.swift
// OCCTSwiftPDF
//
// The dash patterns of a page as classes, so that strokes can be keyed by pattern: two patterns
// that differ only by a rounding (the same dash under two transforms) are one class, which a key
// made of the rounded lengths would split at a half step.

import Foundation

/// The distinct dash patterns met so far, each with a number.
struct DashClasses {
    /// The patterns, by class; the first is the solid line.
    private var patterns: [[Double]] = [[]]

    /// The class of `pattern`, which is as ``StrokeStyle/pattern(of:)`` gives it.
    ///
    /// It is the class of the first pattern met that it is the same as
    /// (``StrokeStyle/samePattern(_:_:)``), or a new one. A solid line is class 0.
    mutating func index(of pattern: [Double]) -> Int {
        if let known = patterns.firstIndex(where: { StrokeStyle.samePattern($0, pattern) }) {
            return known
        }
        patterns.append(pattern)
        return patterns.count - 1
    }
}
