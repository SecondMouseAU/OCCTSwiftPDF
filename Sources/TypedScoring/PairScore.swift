// PairScore.swift
// TypedScoring
//
// What one comparison found: lengths of truth and of recovered curves by what became of them, and
// the parameter errors of the conics. Scores add up over many pairs.

/// What became of a length of truth.
public enum RecallOutcome: Hashable, Sendable {
    /// A recovered curve of this kind lies on it.
    case recovered(CurveKind)
    /// An arc of the truth lies under a whole circle or ellipse that is itself on the truth: the
    /// reader joined the pieces the truth draws it in, which is a correct reading.
    case joined(CurveKind)
    /// No recovered curve lies on it.
    case missed
}

/// What a length of recovered curve lies on.
public enum Landing: Hashable, Sendable {
    /// Truth geometry of the same family.
    case right
    /// Truth geometry of another family.
    case wrong(TruthKind)
    /// Only the sheet's furniture: not scored.
    case furniture
    /// Nothing, inside the bounds of a view.
    case nothingInView
    /// Nothing, outside every view.
    case nothingOutside
}

/// What most of a recovered circle, arc or ellipse lies on.
public enum Support: Hashable, Sendable {
    case truth(TruthKind)
    case furniture(String)
    case nothing
    /// No one of these covers half of it.
    case mixed
}

/// A recovered circle, arc or ellipse and what it lies on.
public struct FitSupport: Sendable {
    public var entity: Int
    public var kind: CurveKind
    public var support: Support
    public var length: Double
    public var radius: Double
    public var sweepDeg: Double
    public var center: SIMD2<Double>
}

/// How far a recovered conic's parameters are from those of the truth it lies on, in millimetres
/// and degrees.
public struct ConicError: Sendable {
    public var entity: Int
    public var kind: CurveKind
    public var truthKind: TruthKind
    public var center: Double
    public var major: Double
    public var minor: Double
    /// `nil` where the truth is too nearly a circle for its axis to mean anything.
    public var rotationDeg: Double?
}

/// The largest distance between a spline and the other drawing.
public struct SplineDeviation: Sendable {
    public var kind: CurveKind
    public var length: Double
    /// In millimetres, no more than ``ScoreSettings/farSearch``.
    public var maxDistance: Double
    /// Whether most of it lies on truth splines.
    public var onSpline: Bool
}

/// One truth entity and what became of its length.
public struct TruthRecord: Sendable {
    public var handle: String
    public var view: String
    public var layer: String
    public var kind: TruthKind
    public var length: Double
    public var outcomes: [RecallOutcome: Double]
}

/// The score of one pair, or the sum of many.
public struct PairScore: Sendable {
    /// Truth length by truth kind and what became of it.
    public var recall: [TruthKind: [RecallOutcome: Double]] = [:]
    /// Recovered length by recovered kind and what it lies on.
    public var precision: [CurveKind: [Landing: Double]] = [:]
    public var conics: [ConicError] = []
    /// Each recovered spline lying mostly on view geometry: its farthest point from the truth.
    public var splines: [SplineDeviation] = []
    /// Each truth spline: its farthest point from the recovered drawing.
    public var truthSplines: [SplineDeviation] = []
    public var fits: [FitSupport] = []
    /// Corners of the truth, and the distances of those no recovered curve passes through.
    public var corners = 0
    public var cornerMisses: [Double] = []
    public var truthCount: [TruthKind: Int] = [:]
    /// Recovered entities lying mostly on view geometry.
    public var recoveredCount: [CurveKind: Int] = [:]
    public var records: [TruthRecord] = []

    public init() {}

    /// Adds another pair's score, leaving out its records and fits, which name entities of one
    /// drawing.
    public mutating func add(_ other: PairScore) {
        for (kind, outcomes) in other.recall {
            recall[kind, default: [:]].merge(outcomes, uniquingKeysWith: +)
        }
        for (kind, landings) in other.precision {
            precision[kind, default: [:]].merge(landings, uniquingKeysWith: +)
        }
        conics += other.conics
        splines += other.splines
        truthSplines += other.truthSplines
        corners += other.corners
        cornerMisses += other.cornerMisses
        truthCount.merge(other.truthCount, uniquingKeysWith: +)
        recoveredCount.merge(other.recoveredCount, uniquingKeysWith: +)
    }

    /// The truth length of `kind`.
    public func truthLength(_ kind: TruthKind) -> Double {
        recall[kind]?.values.sumInOrder() ?? 0
    }

    /// The share of the truth length of `kind` whose outcome passes `test`, from 0 to 1.
    public func share(_ kind: TruthKind, where test: (RecallOutcome) -> Bool) -> Double {
        let total = truthLength(kind)
        guard total > 0 else { return 0 }
        return (recall[kind] ?? [:]).filter { test($0.key) }.values.sumInOrder() / total
    }

    /// The share of the truth length of `kind` recovered as the same kind, or joined into the
    /// whole conic it is part of.
    public func sameShare(_ kind: TruthKind) -> Double {
        share(kind) { kind.isRead(by: $0) }
    }

    /// The share of the truth length of `kind` with no recovered curve on it.
    public func missedShare(_ kind: TruthKind) -> Double {
        share(kind) { $0 == .missed }
    }

    /// The length of recovered curves of `kind` that is scored: all but what lies on furniture.
    public func scoredLength(_ kind: CurveKind) -> Double {
        (precision[kind] ?? [:]).filter { $0.key != .furniture }.values.sumInOrder()
    }

    /// The length of recovered curves of `kind` on truth of another family, or on nothing.
    public func falseLength(_ kind: CurveKind) -> Double {
        (precision[kind] ?? [:]).filter { $0.key != .furniture && $0.key != .right }.values
            .sumInOrder()
    }

    /// The length of recovered curves of `kind` on truth geometry of another family.
    public func wrongLength(_ kind: CurveKind) -> Double {
        (precision[kind] ?? [:]).filter { if case .wrong = $0.key { true } else { false } }.values
            .sumInOrder()
    }
}
