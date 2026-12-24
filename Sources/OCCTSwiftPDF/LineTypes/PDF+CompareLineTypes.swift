// PDF+CompareLineTypes.swift
// OCCTSwiftPDF
//
// Spike tooling: the line type of each stroked entity of a page's drawing against that of the
// reference entity it lies along, by coordinates.

import Foundation
import SwiftDXF

extension PDF {
    /// Measurement tooling, not part of the reader: the length of each entity of a drawing, in
    /// the drawing's units.
    ///
    /// It is the length of the entity's strokes cut into straight pieces, and 0 for a text or
    /// anything else that is not stroked.
    public static func strokeLengths(of drawing: DXF.Drawing) -> [Double] {
        drawing.entities.map { entity in
            segments(DXF.Drawing(entities: [entity]), transform: nil)
                .reduce(0) { $0 + $1.0.distance(to: $1.1) }
        }
    }

    /// Measurement tooling, not part of the reader (as ``compare(_:with:tolerance:)`` is):
    /// compares the line type of each stroked entity of `drawing` (a page's, in millimetres on
    /// the paper) with that of the reference geometry it lies along, the reference being placed
    /// on the paper by `location`.
    ///
    /// Points are taken along each entity, and each point is asked which reference entities pass
    /// within `tolerance` of it. A reference entity's line type is the one it is drawn with,
    /// resolved through its layer where the entity says `BYLAYER` or nothing: solid where that
    /// is `Continuous` or a record with no pattern, dashed where it is a record with one, and
    /// unknown where the reference's table has no record of that name.
    ///
    /// An entity is matched where at least `coverage` of its points have reference geometry of
    /// ONE line type by them, and every line type that covers it so is of one kind, solid or
    /// dashed. Where a solid and a dashed line type both cover it the reference does not say
    /// which it is (``LineTypeComparison/ambiguous``); where only line types with no record do,
    /// it is ``LineTypeComparison/unknownReference``; where no one line type covers it but
    /// reference geometry of any does, it is ``LineTypeComparison/partial``; and with none of
    /// those it is unmatched. The match names the reference entity of the matched kind that the
    /// most points lie by. A piece of a long reference line is matched to it, so a dash drawn as
    /// a short solid stroke is matched to the dashed line it is a dash of, and disagrees with it.
    ///
    /// Only the reference's `entities` are looked at: read it with its block references
    /// expanded, or what its blocks hold is not seen.
    public static func compareLineTypes(
        _ drawing: DXF.Drawing, with reference: DXF.Drawing, placedBy location: Placement,
        within tolerance: Double = 0.2, coverage: Double = 0.8
    ) -> LineTypeComparison {
        enum Kind { case solid, dashed, unknown }
        let placement = Similarity(
            scale: location.scale, rotation: location.rotationDeg * .pi / 180,
            tx: location.translationX, ty: location.translationY)
        // The reference's line types, numbered, each with its kind and pattern.
        var classes: [String: Int] = [:]
        var kinds: [Kind] = []
        var patterns: [[Double]] = []
        var names: [String] = []
        // The reference as segments on the paper, each with the entity it is of.
        var segments: [(DXF.Point2, DXF.Point2)] = []
        var owners: [Int] = []
        var classOf: [Int] = []
        for (index, entity) in reference.entities.enumerated() {
            let name = reference.effectiveLineType(ofEntityAt: index)
            let key = name.uppercased()
            if classes[key] == nil {
                classes[key] = kinds.count
                let record = reference.lineType(named: name)
                names.append(name)
                patterns.append(record?.pattern ?? [])
                if let record {
                    kinds.append(record.isContinuous ? .solid : .dashed)
                } else {
                    kinds.append(key == continuousLineType.uppercased() ? .solid : .unknown)
                }
            }
            classOf.append(classes[key] ?? 0)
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
            // The points with any reference geometry by them, those with each line type by
            // them, and how many points each reference entity is by.
            var any = 0
            var byClass: [Int: Int] = [:]
            var hits: [Int: Int] = [:]
            for point in points {
                var found: Set<Int> = []
                index.each(near: point, within: tolerance) { found.insert(owners[$0]) }
                guard !found.isEmpty else { continue }
                any += 1
                for line in Set(found.map { classOf[$0] }) { byClass[line, default: 0] += 1 }
                for owner in found { hits[owner, default: 0] += 1 }
            }
            let needed = coverage * Double(points.count)
            let covering = byClass.filter { Double($0.value) >= needed }
            let solid = covering.contains { kinds[$0.key] == .solid }
            let dashed = covering.contains { kinds[$0.key] == .dashed }
            guard solid != dashed else {
                if solid {
                    out.ambiguous += 1
                    out.ambiguousEntities.append(position)
                    out.ambiguousLength += length
                } else if !covering.isEmpty {
                    out.unknownReference += 1
                    out.unknownReferenceEntities.append(position)
                    out.unknownReferenceLength += length
                } else if Double(any) >= needed {
                    out.partial += 1
                    out.partialEntities.append(position)
                    out.partialLength += length
                } else {
                    out.unmatched += 1
                    out.unmatchedEntities.append(position)
                    out.unmatchedLength += length
                }
                continue
            }
            // The reference entity, of a covering line type of the matched kind, that the most
            // points lie by; the first of those that tie.
            let kind: Kind = dashed ? .dashed : .solid
            let best = hits.filter {
                kinds[classOf[$0.key]] == kind && covering[classOf[$0.key]] != nil
            }.max { ($0.value, -$0.key) < ($1.value, -$1.key) }
            guard let best else { continue }
            let line = classOf[best.key]
            let lineType = drawing.effectiveLineType(ofEntityAt: position)
            out.matches.append(
                LineTypeMatch(
                    entity: position, reference: best.key, length: length,
                    covered: Double(covering[line] ?? 0) / Double(points.count),
                    lineType: lineType,
                    pattern: drawing.lineType(named: lineType)?.pattern ?? [],
                    referenceLineType: names[line], referencePattern: patterns[line]))
        }
        return out
    }
}
