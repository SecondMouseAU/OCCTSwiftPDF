// PairScorer+Precision.swift
// TypedScoring
//
// What each recovered curve lies on, and for a circle, arc, ellipse or spline how close it is.

import simd

extension PairScorer {
    /// The truth on the sheet, indexed once for all the recovered curves.
    private struct Ground {
        var truth: TruthDrawing
        var geometry: SegmentGrid
        var furniture: SegmentGrid

        init(_ truth: TruthDrawing) {
            self.truth = truth
            geometry = SegmentGrid(truth.geometry.map(\.curve))
            furniture = SegmentGrid(truth.furniture.map(\.curve))
        }
    }

    /// What one recovered curve lies on, piece by piece.
    struct Lie {
        var landings: [Landing: Double] = [:]
        var supports: [Support: Double] = [:]
        /// The length of the curve along each truth curve of its family, by the truth's place.
        var overlap: [Int: Double] = [:]

        /// The length on view geometry, of any family.
        var onGeometry: Double {
            landings.filter {
                switch $0.key {
                case .right, .wrong: true
                default: false
                }
            }.values.sumInOrder()
        }

        /// The length on truth splines, of any of their three kinds.
        var onSplines: Double {
            supports.filter {
                if case .truth(let kind) = $0.key { kind.isSpline } else { false }
            }.values.sumInOrder()
        }
    }

    /// Scores the recovered curves, and returns the places of the whole circles and ellipses that
    /// lie on truth of their family: at least 98 per cent of their length.
    func precision(
        _ truth: TruthDrawing, _ recovered: [RecoveredCurve], into score: inout PairScore
    ) -> Set<Int> {
        let ground = Ground(truth)
        var counted = Set<Int>()
        var whole = Set<Int>()
        for (place, curve) in recovered.enumerated() {
            let lie = lie(of: curve, on: ground)
            if curve.kind == .circle || curve.kind == .ellipse,
                (lie.landings[.right] ?? 0) >= curve.curve.length * 0.98
            {
                whole.insert(place)
            }
            score.precision[curve.kind, default: [:]].merge(lie.landings, uniquingKeysWith: +)
            let onView = lie.onGeometry >= curve.curve.length / 2
            // A polyline's segments are counted each; every other entity is one curve.
            if onView, curve.kind == .line || counted.insert(curve.entity).inserted {
                score.recoveredCount[curve.kind, default: 0] += 1
            }
            if let conic = curve.conic {
                score.fits.append(fit(curve, conic, lie))
                if let error = error(of: curve, conic, lie, truth) { score.conics.append(error) }
            }
            if curve.kind.family == .freeform, onView {
                score.splines.append(deviation(of: curve, lie, ground.geometry))
            }
        }
        return whole
    }

    private func lie(of curve: RecoveredCurve, on ground: Ground) -> Lie {
        var lie = Lie()
        let truth = ground.truth
        for piece in curve.curve.pieces {
            var right: (index: Int, distance: Double)?
            var wrong: (index: Int, distance: Double)?
            var along: [Int] = []
            ground.geometry.visit(
                near: piece.mid, direction: piece.direction, radius: settings.tolerance,
                cosGate: cosGate
            ) { index, distance in
                if truth.geometry[index].kind.acceptsFamily(of: curve.kind) {
                    if distance < (right?.distance ?? .infinity) { right = (index, distance) }
                    if !along.contains(index) { along.append(index) }
                } else if distance < (wrong?.distance ?? .infinity) {
                    wrong = (index, distance)
                }
            }
            for index in along { lie.overlap[index, default: 0] += piece.length }
            let landing: Landing
            let support: Support
            if let best = right {
                landing = .right
                support = .truth(truth.geometry[best.index].kind)
            } else if let best = wrong {
                landing = .wrong(truth.geometry[best.index].kind)
                support = .truth(truth.geometry[best.index].kind)
            } else if let layer = furnitureLayer(at: piece, in: ground) {
                landing = .furniture
                support = .furniture(layer)
            } else {
                landing =
                    truth.isInView(piece.mid, margin: settings.viewMargin)
                    ? .nothingInView : .nothingOutside
                support = .nothing
            }
            lie.landings[landing, default: 0] += piece.length
            lie.supports[support, default: 0] += piece.length
        }
        return lie
    }

    private func furnitureLayer(at piece: CurvePiece, in ground: Ground) -> String? {
        var best: (index: Int, distance: Double)?
        ground.furniture.visit(
            near: piece.mid, direction: piece.direction, radius: settings.tolerance,
            cosGate: cosGate
        ) { index, distance in
            if distance < (best?.distance ?? .infinity) { best = (index, distance) }
        }
        return best.map { ground.truth.furniture[$0.index].layer }
    }

    private func fit(_ curve: RecoveredCurve, _ conic: ConicShape, _ lie: Lie) -> FitSupport {
        // A tie goes by name, so that a run's table does not depend on a dictionary's order.
        let best = lie.supports.max {
            $0.value < $1.value
                || ($0.value == $1.value && "\($0.key)" > "\($1.key)")
        }
        let support: Support =
            best.map { $0.value >= curve.curve.length / 2 ? $0.key : .mixed } ?? .nothing
        return FitSupport(
            entity: curve.entity, kind: curve.kind, support: support, length: curve.curve.length,
            radius: conic.major, sweepDeg: conic.sweepDeg, center: conic.center)
    }

    /// The errors against the truth conic the curve runs longest along, where at least half of the
    /// curve lies on truth of its family.
    private func error(
        of curve: RecoveredCurve, _ conic: ConicShape, _ lie: Lie, _ truth: TruthDrawing
    ) -> ConicError? {
        guard (lie.landings[.right] ?? 0) >= curve.curve.length / 2 else { return nil }
        let conics = lie.overlap.filter { truth.geometry[$0.key].conic != nil }
        // The lowest place wins a tie, so the answer does not depend on the order of a dictionary.
        guard
            let best = conics.max(by: { a, b in
                a.value == b.value ? a.key > b.key : a.value < b.value
            }), let real = truth.geometry[best.key].conic
        else { return nil }
        let kind = truth.geometry[best.key].kind
        let turns = curve.kind.family == .elliptic && real.minor < 0.98 * real.major
        return ConicError(
            entity: curve.entity, kind: curve.kind, truthKind: kind,
            center: simd_length(conic.center - real.center),
            major: abs(conic.major - real.major), minor: abs(conic.minor - real.minor),
            rotationDeg: turns ? conic.rotationError(to: real) : nil)
    }

    private func deviation(
        of curve: RecoveredCurve, _ lie: Lie, _ geometry: SegmentGrid
    ) -> SplineDeviation {
        return SplineDeviation(
            kind: curve.kind, length: curve.curve.length,
            maxDistance: farthest(curve.curve, from: geometry),
            onSpline: lie.onSplines >= curve.curve.length / 2)
    }

    /// The largest distance of a point of `curve` from the pieces of `grid`, up to the far search.
    func farthest(_ curve: SampledCurve, from grid: SegmentGrid) -> Double {
        var worst = 0.0
        for point in curve.pieces.map(\.mid) + [curve.start, curve.end] {
            worst = max(
                worst, grid.nearest(to: point, within: settings.farSearch) ?? settings.farSearch)
        }
        return worst
    }
}
