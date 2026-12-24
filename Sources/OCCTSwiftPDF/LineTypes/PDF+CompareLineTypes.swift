// PDF+CompareLineTypes.swift
// OCCTSwiftPDF
//
// Spike tooling: the line type of each stroked entity of a page's drawing against that of the
// reference entity it lies along, by coordinates.

import Foundation
import SwiftDXF

extension PDF {
    /// The length of each entity of a drawing, in the drawing's units: that of its strokes cut
    /// into straight pieces, and 0 for a text or anything else that is not stroked.
    public static func strokeLengths(of drawing: DXF.Drawing) -> [Double] {
        drawing.entities.map { entity in
            segments(DXF.Drawing(entities: [entity]), transform: nil)
                .reduce(0) { $0 + $1.0.distance(to: $1.1) }
        }
    }

    /// Compares the line type of each stroked entity of `drawing` (a page's, in millimetres on
    /// the paper) with that of the reference geometry it lies along, the reference being placed
    /// on the paper by `location`.
    ///
    /// Points are taken along each entity, and each point is asked which reference entities pass
    /// within `tolerance` of it. An entity is matched where at least `coverage` of its points
    /// have solid reference geometry by them, or at least that much have dashed: with both, the
    /// reference does not say which it is (``LineTypeComparison/ambiguous``), and with neither it
    /// is unmatched. A reference entity is dashed where its line type, resolved through its
    /// layer where the entity says `BYLAYER` or nothing, has a pattern in the reference's table;
    /// a name the table does not have is taken for solid. The match names the reference entity
    /// of the matched kind that the most points lie by. A piece of a long reference line is
    /// matched to it, so a dash drawn as a short solid stroke is matched to the dashed line it
    /// is a dash of, and disagrees with it.
    public static func compareLineTypes(
        _ drawing: DXF.Drawing, with reference: DXF.Drawing, placedBy location: Placement,
        within tolerance: Double = 0.2, coverage: Double = 0.8
    ) -> LineTypeComparison {
        let placement = Similarity(
            scale: location.scale, rotation: location.rotationDeg * .pi / 180,
            tx: location.translationX, ty: location.translationY)
        // The reference as segments on the paper, each with the entity it is of.
        var segments: [(DXF.Point2, DXF.Point2)] = []
        var owners: [Int] = []
        var patterns: [[Double]] = []
        var names: [String] = []
        for (index, entity) in reference.entities.enumerated() {
            let name = reference.effectiveLineType(ofEntityAt: index)
            names.append(name)
            patterns.append(reference.lineType(named: name)?.pattern ?? [])
            let pieces = Self.segments(DXF.Drawing(entities: [entity]), transform: placement)
            segments += pieces
            owners += Array(repeating: index, count: pieces.count)
        }
        let index = SegmentIndex(segments, cell: max(2, tolerance * 4))

        var out = LineTypeComparison()
        for (position, entity) in drawing.entities.enumerated() {
            let pieces = Self.segments(DXF.Drawing(entities: [entity]), transform: nil)
            let length = pieces.reduce(0) { $0 + $1.0.distance(to: $1.1) }
            guard length > 0, length.isFinite else { continue }
            let points = samples(pieces, step: min(0.25, length / 4))
            guard !points.isEmpty else { continue }
            // For each kind, the points with reference geometry of it by them, and how many
            // points each reference entity is by.
            var near = (solid: 0, dashed: 0)
            var hits: [Int: Int] = [:]
            for point in points {
                var found: Set<Int> = []
                index.each(near: point, within: tolerance) { found.insert(owners[$0]) }
                if found.contains(where: { patterns[$0].isEmpty }) { near.solid += 1 }
                if found.contains(where: { !patterns[$0].isEmpty }) { near.dashed += 1 }
                for owner in found { hits[owner, default: 0] += 1 }
            }
            let needed = coverage * Double(points.count)
            let solid = Double(near.solid) >= needed
            let dashed = Double(near.dashed) >= needed
            guard solid != dashed else {
                if solid {
                    out.ambiguous += 1
                    out.ambiguousLength += length
                } else {
                    out.unmatched += 1
                    out.unmatchedLength += length
                }
                continue
            }
            let best = hits.filter { patterns[$0.key].isEmpty != dashed }
                .max { ($0.value, -$0.key) < ($1.value, -$1.key) }
            guard let best else { continue }
            let lineType = drawing.effectiveLineType(ofEntityAt: position)
            out.matches.append(
                LineTypeMatch(
                    entity: position, reference: best.key, length: length,
                    covered: Double(dashed ? near.dashed : near.solid) / Double(points.count),
                    lineType: lineType,
                    pattern: drawing.lineType(named: lineType)?.pattern ?? [],
                    referenceLineType: names[best.key], referencePattern: patterns[best.key]))
        }
        return out
    }
}
