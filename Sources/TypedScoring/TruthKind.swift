// TruthKind.swift
// TypedScoring
//
// What a truth entity is, and which recovered kinds count as reading it correctly.

/// The kind of an entity of the ground truth drawing.
public enum TruthKind: String, CaseIterable, Hashable, Sendable {
    case line, circle, arc, ellipse
    case ellipseArc = "ellipse-arc"
    case spline
    /// A spline that lies within 0.005 mm of a circle, so a circle or arc is a fair reading of it.
    case circularSpline = "spline(circle)"
    /// A spline, on no circle, that lies within 0.005 mm of an ellipse, so an ellipse or elliptical
    /// arc is a fair reading of it.
    case ellipticSpline = "spline(ellipse)"

    /// Whether the truth entity is a spline, whatever conic it lies on.
    public var isSpline: Bool {
        self == .spline || self == .circularSpline || self == .ellipticSpline
    }

    /// Whether a recovered curve of `kind` is the same kind as this truth.
    public func accepts(_ kind: CurveKind) -> Bool {
        switch self {
        case .line: kind == .line
        case .circle: kind == .circle
        case .arc: kind == .arc
        case .ellipse: kind == .ellipse
        case .ellipseArc: kind == .ellipseArc
        case .spline: kind == .spline || kind == .bezier
        case .circularSpline:
            kind == .spline || kind == .bezier || kind == .circle || kind == .arc
        case .ellipticSpline:
            kind == .spline || kind == .bezier || kind == .ellipse || kind == .ellipseArc
        }
    }

    /// Whether `outcome` is a correct reading of this truth.
    public func isRead(by outcome: RecallOutcome) -> Bool {
        switch outcome {
        case .recovered(let kind): accepts(kind)
        case .joined: true
        case .missed: false
        }
    }

    /// The whole conic a truth of this kind may be part of.
    var whole: CurveKind? {
        switch self {
        case .arc: .circle
        case .ellipseArc: .ellipse
        default: nil
        }
    }

    /// Whether a recovered curve of `kind` lying on this truth is the right sort of geometry: the
    /// same family, so an arc over a circle is right and an ellipse over a circle is not.
    public func acceptsFamily(of kind: CurveKind) -> Bool {
        switch self {
        case .line: kind.family == .straight
        case .circle, .arc: kind.family == .circular
        case .ellipse, .ellipseArc: kind.family == .elliptic
        case .spline: kind.family == .freeform
        case .circularSpline: kind.family == .freeform || kind.family == .circular
        case .ellipticSpline: kind.family == .freeform || kind.family == .elliptic
        }
    }
}
