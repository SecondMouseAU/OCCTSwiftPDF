// PairScorer.swift
// TypedScoring
//
// Scores a recovered drawing against the truth by coverage of length, not one entity to one: the
// truth splits curves where they become hidden and draws coincident edges once, and the reader may
// join or split them elsewhere. Each curve is cut into short pieces, and a piece lies on another
// curve when it is within the tolerance of it and runs the same way.

import simd

/// Scores one recovered drawing against the truth of its sheet.
public struct PairScorer: Sendable {
    public var settings: ScoreSettings

    public init(settings: ScoreSettings) {
        self.settings = settings
    }

    var cosGate: Double { cos(settings.gateDeg * .pi / 180) }

    /// The whole score: recall, precision, conic errors, splines and corners.
    public func score(_ truth: TruthDrawing, against recovered: [RecoveredCurve]) -> PairScore {
        var score = PairScore()
        let found = SegmentGrid(recovered.map(\.curve))
        let whole = precision(truth, recovered, into: &score)
        recall(truth, recovered, found, whole: whole, into: &score)
        truthSplines(truth, recovered, found, into: &score)
        corners(truth, found, into: &score)
        return score
    }

    /// What became of each length of truth: the same kind if any curve of it lies there, else
    /// joined into a whole conic (the places in `whole`), else the nearest of another, else
    /// missed.
    func recall(
        _ truth: TruthDrawing, _ recovered: [RecoveredCurve], _ found: SegmentGrid,
        whole: Set<Int>, into score: inout PairScore
    ) {
        var records: [String: Int] = [:]
        for curve in truth.geometry {
            var outcomes: [RecallOutcome: Double] = [:]
            for piece in curve.curve.pieces {
                var same: (kind: CurveKind, distance: Double)?
                var joined: CurveKind?
                var other: (kind: CurveKind, distance: Double)?
                found.visit(
                    near: piece.mid, direction: piece.direction, radius: settings.tolerance,
                    cosGate: cosGate
                ) { index, distance in
                    let kind = recovered[index].kind
                    if curve.kind.accepts(kind) {
                        if distance < (same?.distance ?? .infinity) { same = (kind, distance) }
                    } else if kind == curve.kind.whole, whole.contains(index) {
                        joined = kind
                    } else if distance < (other?.distance ?? .infinity) {
                        other = (kind, distance)
                    }
                }
                let outcome: RecallOutcome =
                    if let same {
                        .recovered(same.kind)
                    } else if let joined {
                        .joined(joined)
                    } else {
                        other.map { .recovered($0.kind) } ?? .missed
                    }
                outcomes[outcome, default: 0] += piece.length
            }
            score.recall[curve.kind, default: [:]].merge(outcomes, uniquingKeysWith: +)
            // The segments of a polyline are one entity, with one record.
            if let at = records[curve.handle] {
                score.records[at].length += curve.curve.length
                score.records[at].outcomes.merge(outcomes, uniquingKeysWith: +)
            } else {
                records[curve.handle] = score.records.count
                score.records.append(
                    TruthRecord(
                        handle: curve.handle, view: curve.view, layer: curve.layer,
                        kind: curve.kind, length: curve.curve.length, outcomes: outcomes))
                score.truthCount[curve.kind, default: 0] += 1
            }
        }
    }
}
