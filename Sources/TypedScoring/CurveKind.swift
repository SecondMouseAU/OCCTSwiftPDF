// CurveKind.swift
// TypedScoring
//
// What a curve is: the kinds a recovered drawing can hold and the families they belong to.

/// The kind of a recovered curve.
public enum CurveKind: String, CaseIterable, Hashable, Sendable {
    /// A `LINE`, or one straight segment of a polyline.
    case line
    /// A `CIRCLE`.
    case circle
    /// An `ARC`.
    case arc
    /// A whole `ELLIPSE`.
    case ellipse
    /// Part of an `ELLIPSE`.
    case ellipseArc = "ellipse-arc"
    /// A spline the reader fitted over a chain of curves or a run of chords.
    case spline
    /// One Bezier curve of the page that nothing recovered, left as it was drawn.
    case bezier

    /// The family the kind belongs to.
    public var family: CurveFamily {
        switch self {
        case .line: .straight
        case .circle, .arc: .circular
        case .ellipse, .ellipseArc: .elliptic
        case .spline, .bezier: .freeform
        }
    }
}

/// Kinds that stand for the same sort of geometry.
public enum CurveFamily: String, CaseIterable, Hashable, Sendable {
    case straight, circular, elliptic, freeform
}
