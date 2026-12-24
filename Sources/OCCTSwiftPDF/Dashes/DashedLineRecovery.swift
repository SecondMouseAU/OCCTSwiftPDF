// DashedLineRecovery.swift
// OCCTSwiftPDF
//
// The pass over a page's typed drawing that takes each dashed line drawn as short solid strokes
// for one dashed line: it finds the runs, reads their patterns, checks that their dashes end
// free, and marks or merges their entities.

import Foundation
import SwiftDXF

/// The entities of a page's drawing while the dashed lines drawn dash by dash are recovered.
struct DashedLineRecovery {
    var entities: [DXF.Entity]
    var identities: [DXF.Identity]
    var lineTypes: [String?]
    /// The stroke width of each entity, in millimetres on the paper.
    var widths: [Double]
    var counts: DXF.Drawing.Counts
    /// The operator index of each entity's source, and those of what was painted and is not
    /// among the entities' strokes (a fill, an image, a text), in order: what tells whether
    /// something was drawn between two strokes.
    var orders: [Int] = []
    var interruptions: [Int] = []
    /// The lines recovered, in the order of their entities.
    var lines: [PDF.DashedLine] = []
    /// Where each entity the pass was given is afterwards: its own index, or that of the line
    /// it became part of.
    var moved: [Int] = []

    /// Recovers the dashed lines, on a page whose coordinates are rounded to `step` millimetres.
    mutating func recover(
        _ options: PDF.DashRecovery, step: Double, table: inout LineTypeTable
    ) {
        moved = Array(entities.indices)
        guard options.mode != .off else { return }
        let tolerance = options.tolerance(step: step)
        guard tolerance.isFinite, tolerance > 0 else { return }
        let strokes = entities.indices.map { index -> DashStroke? in
            guard lineTypes[index] == PDF.continuousLineType else { return nil }
            return DashStroke(
                entities[index], index: index, width: widths[index],
                forms: identities[index].via,
                order: index < orders.count ? orders[index] : 0, tolerance: tolerance)
        }
        var found: [(run: DashRun, pattern: DashPattern)] = []
        let runs = DashRun.find(
            strokes, tolerance: tolerance, options: options, interruptions: interruptions)
        for run in runs {
            if let pattern = DashPattern.read(
                dashes: run.dashes, gaps: run.gaps, tolerance: tolerance, options: options)
            {
                found.append((run, pattern))
            }
        }
        guard !found.isEmpty else { return }
        // Everything stroked on the page, to see what meets the ends of the dashes.
        var segments: [(DXF.Point2, DXF.Point2)] = []
        var owners: [Int] = []
        for (index, entity) in entities.enumerated() {
            let pieces = PDF.segments(DXF.Drawing(entities: [entity]), transform: nil)
            segments += pieces
            owners += Array(repeating: index, count: pieces.count)
        }
        let index = PDF.SegmentIndex(segments, cell: max(1, tolerance * 4))
        found.removeAll { !Self.endsFree($0.run, index: index, owners: owners, tolerance) }

        if options.mode == .marked {
            for (run, pattern) in found {
                let name = table.name(ofDash: pattern.rounded)
                guard name != PDF.continuousLineType else { continue }
                for placed in run.strokes { lineTypes[placed.stroke.entity] = name }
                lines.append(line(run, pattern, name, at: run.strokes[0].stroke.entity))
            }
            return
        }
        merge(found, table: &table)
    }

    /// Whether the dashes of `run` end free: fewer than half of the stroke ends inside it have
    /// geometry of another entity within `tolerance` that does not lie along the run's own line
    /// (a second line drawn over the first, or a solid line under the dashes, is along it).
    private static func endsFree(
        _ run: DashRun, index: PDF.SegmentIndex, owners: [Int], _ tolerance: Double
    ) -> Bool {
        let own = Set(run.strokes.map(\.stroke.entity))
        let ends = run.innerEnds
        var met = 0
        for end in ends {
            var touched = false
            index.each(near: DXF.Point2(end.x, end.y), within: tolerance) { segment in
                guard !touched, !own.contains(owners[segment]) else { return }
                let (a, b) = index.segments[segment]
                let along =
                    run.offset(SIMD2(a.x, a.y)) <= tolerance
                    && run.offset(SIMD2(b.x, b.y)) <= tolerance
                if !along { touched = true }
            }
            if touched { met += 1 }
        }
        return 2 * met < ends.count
    }

    /// The report of `run`, whose entities start at `entity`.
    private func line(
        _ run: DashRun, _ pattern: DashPattern, _ name: String, at entity: Int
    ) -> PDF.DashedLine {
        let first = run.strokes[0]
        let last = run.strokes[run.strokes.count - 1]
        return PDF.DashedLine(
            entities: entity..<(entity + run.strokes.count),
            start: DXF.Point(first.start.x, first.start.y),
            end: DXF.Point(last.end.x, last.end.y),
            strokes: run.strokes.map { identities[$0.stroke.entity] }, dashes: run.dashes,
            gap: pattern.gap, measured: pattern.measured,
            pattern: PDF.lineTypePattern(ofDash: pattern.rounded), lineType: name,
            lineWidth: first.stroke.style.width)
    }

    /// Puts one `LINE` in place of the strokes of each run, where its first stroke was.
    private mutating func merge(
        _ found: [(run: DashRun, pattern: DashPattern)], table: inout LineTypeTable
    ) {
        // The runs that have a line type, and which of them starts at each entity. The strokes
        // of a run are entities that follow one another.
        var runs: [(run: DashRun, pattern: DashPattern, name: String)] = []
        var starts: [Int: Int] = [:]
        for (run, pattern) in found {
            let name = table.name(ofDash: pattern.rounded)
            guard name != PDF.continuousLineType else { continue }
            starts[run.strokes[0].stroke.entity] = runs.count
            runs.append((run, pattern, name))
        }
        var newEntities: [DXF.Entity] = []
        var newIdentities: [DXF.Identity] = []
        var newLineTypes: [String?] = []
        var newWidths: [Double] = []
        newEntities.reserveCapacity(entities.count)
        var index = 0
        while index < entities.count {
            guard let which = starts[index] else {
                moved[index] = newEntities.count
                newEntities.append(entities[index])
                newIdentities.append(identities[index])
                newLineTypes.append(lineTypes[index])
                newWidths.append(widths[index])
                index += 1
                continue
            }
            let (run, pattern, name) = runs[which]
            let first = run.strokes[0]
            let last = run.strokes[run.strokes.count - 1]
            let style = first.stroke.style
            var report = line(run, pattern, name, at: newEntities.count)
            report.entities = newEntities.count..<(newEntities.count + 1)
            lines.append(report)
            for placed in run.strokes {
                moved[placed.stroke.entity] = newEntities.count
                if case .polyline = entities[placed.stroke.entity] {
                    counts.polyline -= 1
                } else {
                    counts.line -= 1
                }
            }
            counts.line += 1
            let identity = identities[index]
            newEntities.append(
                .line(
                    a: DXF.Point(first.start.x, first.start.y),
                    b: DXF.Point(last.end.x, last.end.y), layer: style.layer,
                    color: style.colour))
            newIdentities.append(
                DXF.Identity(
                    locator: identity.locator + ":\(PDF.ArcFit.provenance)", via: identity.via,
                    blocks: identity.blocks))
            newLineTypes.append(name)
            newWidths.append(style.width)
            index += run.strokes.count
        }
        entities = newEntities
        identities = newIdentities
        lineTypes = newLineTypes
        widths = newWidths
    }
}
