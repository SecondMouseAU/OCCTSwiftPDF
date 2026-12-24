// DashedLineRecovery.swift
// OCCTSwiftPDF
//
// The pass over a page's typed drawing that takes each dashed line, circle or arc drawn as short
// solid strokes for the one entity it is: it finds the runs, reads their patterns, checks that
// their dashes end free, and marks or merges their entities.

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
    /// The standard deviation of a coordinate of the page, and the tolerance of the pass, in
    /// millimetres on the paper.
    var sigma = 0.0
    var tolerance = 0.0
    /// The lines recovered, in the order of their entities.
    var lines: [PDF.DashedLine] = []
    /// The circles and arcs recovered, in the order of their entities.
    var arcs: [PDF.DashedArc] = []
    /// Where each entity the pass was given is afterwards: its own index, or that of the line,
    /// circle or arc it became part of.
    var moved: [Int] = []

    /// A run taken for one dashed entity: its strokes are the entities `first` and those after
    /// it, `count` in all.
    struct Taken {
        enum Shape {
            case line(DashRun)
            case arc(ArcDashRun)
        }

        var shape: Shape
        var pattern: DashPattern
        var first: Int
        var count: Int
        var name = ""

        var entities: Range<Int> { first..<(first + count) }

        /// The strokes of no length among the run's entities.
        var points: Int {
            switch shape {
            case .line(let line): return line.pointCount
            case .arc(let arc): return arc.pointCount
            }
        }
    }

    /// Recovers the dashed lines, circles and arcs, on a page whose coordinates are rounded to
    /// `step` millimetres.
    mutating func recover(
        _ options: PDF.DashRecovery, step: Double, table: inout LineTypeTable
    ) {
        moved = Array(entities.indices)
        guard options.mode != .off else { return }
        let tolerance = options.tolerance(step: step)
        guard tolerance.isFinite, tolerance > 0 else { return }
        sigma = max(step / 12.0.squareRoot(), CoordinateNoise.floor)
        self.tolerance = tolerance
        var found = straightRuns(options, tolerance) + curvedRuns(options, tolerance)
        // The same again with the strokes of no length let into the runs; only the runs that
        // hold one are new.
        var grown: [Taken] = []
        if options.zeroLengthStrokes {
            grown =
                (straightRuns(options, tolerance, points: true)
                + curvedRuns(options, tolerance, points: true)).filter { $0.points > 0 }
        }
        guard !found.isEmpty || !grown.isEmpty else { return }
        // Everything stroked on the page, to see what meets the ends of the dashes.
        var segments: [(DXF.Point2, DXF.Point2)] = []
        var owners: [Int] = []
        for (index, entity) in entities.enumerated() {
            let pieces = PDF.segments(DXF.Drawing(entities: [entity]), transform: nil)
            segments += pieces
            owners += Array(repeating: index, count: pieces.count)
        }
        let index = PDF.SegmentIndex(segments, cell: max(1, tolerance * 4))
        func kept(_ runs: [Taken]) -> [Taken] {
            var runs = runs.filter {
                Self.endsFree($0, index: index, owners: owners, tolerance)
            }
            // A run with no line type to its name stays the strokes it is.
            for position in runs.indices {
                runs[position].name = table.name(ofDash: runs[position].pattern.rounded)
            }
            runs.removeAll { $0.name == PDF.continuousLineType }
            return Self.settled(runs, entities: entities.count)
        }
        found = kept(found)
        let taken =
            grown.isEmpty
            ? found : Self.extended(found, by: kept(grown), entities: entities.count)

        if options.mode == .marked {
            for run in taken {
                for entity in run.entities { lineTypes[entity] = run.name }
                report(run, at: run.entities)
            }
            return
        }
        merge(taken)
    }

    /// The runs of straight strokes along one line that show a line type.
    ///
    /// With `points`, a stroke of no length may carry a run on (``DashRun/find``); the run then
    /// needs two strokes that have length.
    private func straightRuns(
        _ options: PDF.DashRecovery, _ tolerance: Double, points: Bool = false
    ) -> [Taken] {
        let strokes = entities.indices.map { index -> DashStroke? in
            guard lineTypes[index] == PDF.continuousLineType else { return nil }
            return DashStroke(
                entities[index], index: index, width: widths[index],
                forms: identities[index].via,
                order: index < orders.count ? orders[index] : 0, tolerance: tolerance)
        }
        let runs = DashRun.find(
            strokes, tolerance: tolerance, options: options, interruptions: interruptions,
            points: points)
        return runs.compactMap { run in
            guard !points || run.strokes.filter({ !$0.stroke.isPoint }).count >= 2 else {
                return nil
            }
            return DashPattern.read(
                dashes: run.dashes, gaps: run.gaps, tolerance: tolerance, options: options
            ).map {
                Taken(
                    shape: .line(run), pattern: $0, first: run.strokes[0].stroke.entity,
                    count: run.entityCount)
            }
        }
    }

    /// The runs of strokes round one circle that show a line type, their lengths and gaps
    /// measured along the circle.
    ///
    /// With `points`, a stroke of no length may carry a run on (``ArcDashRun/find``); the run
    /// then needs as many dashes that have length as a run without one needs dashes.
    private func curvedRuns(
        _ options: PDF.DashRecovery, _ tolerance: Double, points: Bool = false
    ) -> [Taken] {
        guard options.arcs else { return [] }
        let strokes = entities.indices.map { index -> ArcDashStroke? in
            guard lineTypes[index] == PDF.continuousLineType else { return nil }
            return ArcDashStroke(
                entities[index], index: index, width: widths[index],
                forms: identities[index].via, order: index < orders.count ? orders[index] : 0)
        }
        func taken(_ found: ArcDashRun) -> Taken? {
            // The radius has to be told from the rounding of the coordinates.
            var run = found
            guard !points || run.solidDashes >= max(options.minimumArcDashes, 3) else {
                return nil
            }
            let vertices = DistinctPoints.of(run.dashes.flatMap(\.points)).points
            guard
                let error = RadiusUncertainty.of(run.circle, points: vertices, sigma: sigma)?
                    .radius, error <= options.maximumArcRadiusError * run.circle.radius
            else { return nil }
            run.radiusSigma = error
            return DashPattern.read(
                dashes: run.lengths, gaps: run.gaps, tolerance: tolerance, options: options,
                minimum: options.minimumArcDashes
            ).map { Taken(shape: .arc(run), pattern: $0, first: run.first, count: run.count) }
        }
        let runs = ArcDashRun.find(
            strokes, tolerance: tolerance, options: options, interruptions: interruptions,
            points: points)
        return runs.flatMap { run -> [Taken] in
            if let whole = taken(run) { return [whole] }
            // Strokes that meet were taken for one dash; where that shows no line type, the
            // run is read again cut where they meet.
            return run.hasSeam ? run.pieces(tolerance: tolerance).compactMap(taken) : []
        }
    }

    /// `found` with no stroke in two runs, in the order of their entities.
    ///
    /// A few dashes of a wide arc lie along one line as well as on its circle, so the search
    /// for lines takes them three or four at a time. A circle or arc keeps its strokes where
    /// every line that shares one with it lies wholly within it, and those lines are dropped;
    /// where a line reaches outside it, the line is kept and the circle or arc dropped. The
    /// lines are therefore what they are without the search for arcs, less those that are
    /// pieces of an arc.
    static func settled(_ found: [Taken], entities: Int) -> [Taken] {
        // The line that holds each entity, by its place in `found`.
        var lineOf = [Int32](repeating: -1, count: entities)
        for (position, run) in found.enumerated() {
            if case .line = run.shape {
                for entity in run.entities { lineOf[entity] = Int32(position) }
            }
        }
        var dropped = [Bool](repeating: false, count: found.count)
        for (position, run) in found.enumerated() {
            guard case .arc = run.shape else { continue }
            var inside: [Int] = []
            var reachesOut = false
            for entity in run.entities where lineOf[entity] >= 0 {
                let line = Int(lineOf[entity])
                if inside.last == line { continue }
                let other = found[line].entities
                if other.lowerBound >= run.entities.lowerBound
                    && other.upperBound <= run.entities.upperBound
                {
                    inside.append(line)
                } else {
                    reachesOut = true
                }
            }
            if reachesOut {
                dropped[position] = true
            } else {
                for line in inside { dropped[line] = true }
            }
        }
        return found.indices.filter { !dropped[$0] }.map { found[$0] }
            .sorted { $0.first < $1.first }
    }

    /// `base`, the runs found with every stroke of no length ending a run, with those of
    /// `grown` put in place of the runs they hold: `grown` are the runs found with such
    /// strokes let in, each holding one.
    ///
    /// A run of `grown` is taken where every run of `base` that shares an entity with it lies
    /// wholly within it, and those runs give way to it; a line does not take the place of a
    /// circle or arc. Where one of `base` reaches outside it, or is a circle or arc within a
    /// line, the run of `grown` is dropped. So every entity that has a line type without the
    /// strokes of no length has one with them, in a run that is the same or longer.
    ///
    /// A run of `grown` that is one run of `base` of its own shape and points after it keeps
    /// that run's pattern and name: a point at the end of a line does not change what the
    /// line's dashes are, and the last of them may still be a cut one.
    static func extended(_ base: [Taken], by grown: [Taken], entities: Int) -> [Taken] {
        var runOf = [Int32](repeating: -1, count: entities)
        for (position, run) in base.enumerated() {
            for entity in run.entities { runOf[entity] = Int32(position) }
        }
        var replaced = [Bool](repeating: false, count: base.count)
        var added: [Taken] = []
        for run in grown {
            var inside: [Int] = []
            var fits = true
            for entity in run.entities where runOf[entity] >= 0 {
                let position = Int(runOf[entity])
                if inside.last == position { continue }
                let other = base[position]
                var lineOverArc = false
                if case .line = run.shape, case .arc = other.shape { lineOverArc = true }
                guard !lineOverArc, other.entities.lowerBound >= run.entities.lowerBound,
                    other.entities.upperBound <= run.entities.upperBound
                else {
                    fits = false
                    break
                }
                inside.append(position)
            }
            guard fits else { continue }
            for position in inside { replaced[position] = true }
            var run = run
            if inside.count == 1 {
                let only = base[inside[0]]
                var sameShape = false
                switch (run.shape, only.shape) {
                case (.line, .line), (.arc, .arc): sameShape = true
                default: break
                }
                if sameShape, only.first == run.first, run.count - only.count == run.points {
                    run.pattern = only.pattern
                    run.name = only.name
                }
            }
            added.append(run)
        }
        return (base.indices.filter { !replaced[$0] }.map { base[$0] } + added)
            .sorted { $0.first < $1.first }
    }

    /// Whether the dashes of `run` end free: fewer than half of the stroke ends inside it have
    /// geometry of another entity within `tolerance` that does not lie along the run's own line
    /// or circle (a second line drawn over the first, or a solid line under the dashes, is
    /// along it; a flat that joins two lands of a round is a chord of their circle, and is
    /// not).
    private static func endsFree(
        _ run: Taken, index: PDF.SegmentIndex, owners: [Int], _ tolerance: Double
    ) -> Bool {
        let ends: [SIMD2<Double>]
        let offset: (SIMD2<Double>) -> Double
        switch run.shape {
        case .line(let line):
            ends = line.innerEnds
            offset = line.offset
        case .arc(let arc):
            ends = arc.innerEnds
            offset = arc.offset
        }
        let own = run.entities
        var met = 0
        for end in ends {
            var touched = false
            index.each(near: DXF.Point2(end.x, end.y), within: tolerance) { segment in
                guard !touched, !own.contains(owners[segment]) else { return }
                let (a, b) = index.segments[segment]
                // Along the run: both ends and the middle, since a chord of the run's circle
                // ends on it and is not along it.
                let (p, q) = (SIMD2(a.x, a.y), SIMD2(b.x, b.y))
                let along =
                    offset(p) <= tolerance && offset(q) <= tolerance
                    && offset((p + q) / 2) <= tolerance
                if !along { touched = true }
            }
            if touched { met += 1 }
        }
        return 2 * met < ends.count
    }

    /// Adds the report of `run`, whose entities in the drawing are `range`.
    private mutating func report(_ run: Taken, at range: Range<Int>) {
        let strokes = run.entities.map { identities[$0] }
        let pattern = PDF.lineTypePattern(ofDash: run.pattern.rounded)
        switch run.shape {
        case .line(let line):
            let first = line.strokes[0]
            lines.append(
                PDF.DashedLine(
                    entities: range, start: DXF.Point(first.start.x, first.start.y),
                    end: DXF.Point(line.end.x, line.end.y), strokes: strokes,
                    dashes: line.dashes, gap: run.pattern.gap, measured: run.pattern.measured,
                    pattern: pattern, lineType: run.name, lineWidth: first.stroke.style.width))
        case .arc(let arc):
            let whole = Self.isCircle(arc, run.pattern, tolerance)
            let span = arc.counterclockwiseDeg
            arcs.append(
                PDF.DashedArc(
                    entities: range, shape: whole ? .circle : .arc,
                    center: DXF.Point(arc.circle.centre.x, arc.circle.centre.y),
                    radius: arc.circle.radius, startDeg: whole ? 0 : span.start,
                    endDeg: whole ? 360 : span.end, maxResidual: arc.maxResidual,
                    radiusSigma: arc.radiusSigma,
                    strokes: strokes, dashes: arc.lengths, gap: run.pattern.gap,
                    measured: run.pattern.measured, pattern: pattern, lineType: run.name,
                    lineWidth: arc.dashes[0].strokes[0].style.width))
        }
    }

    /// How much of a circle may be left after the last dash of a run that goes all the way
    /// round, in gaps of its pattern.
    ///
    /// One gap is what a pattern that closes leaves. A circle drawn in pieces can have a dash
    /// cut away at a seam, which leaves up to two. On the paired corpus the nearest cases
    /// either side are circles of the reference left 1.57 gaps open and arcs of the reference
    /// left 2.44 open, and every bound from 1.5 to 2 gives the same result there; at 1 six
    /// reference circles become arcs and at 3 seven reference arcs become circles. So an arc
    /// that is truly open by less than two gaps, which those sheets do not have, is taken for
    /// a circle.
    static let circleGaps = 2.0

    /// Whether the dashes of `arc` go all the way round: what is left of the circle after the
    /// last of them is no more than ``circleGaps`` gaps of the pattern and the tolerance.
    static func isCircle(_ arc: ArcDashRun, _ pattern: DashPattern, _ tolerance: Double) -> Bool {
        arc.remainder <= circleGaps * pattern.gap + tolerance
    }

    /// The entity `run` becomes, with the style of its first stroke.
    private func entity(for run: Taken) -> DXF.Entity {
        switch run.shape {
        case .line(let line):
            let first = line.strokes[0]
            return .line(
                a: DXF.Point(first.start.x, first.start.y), b: DXF.Point(line.end.x, line.end.y),
                layer: first.stroke.style.layer, color: first.stroke.style.colour)
        case .arc(let arc):
            let style = arc.dashes[0].strokes[0].style
            let centre = DXF.Point(arc.circle.centre.x, arc.circle.centre.y)
            if Self.isCircle(arc, run.pattern, tolerance) {
                return .circle(
                    center: centre, radius: arc.circle.radius, layer: style.layer,
                    color: style.colour)
            }
            let span = arc.counterclockwiseDeg
            return .arc(
                center: centre, radius: arc.circle.radius, startDeg: span.start,
                endDeg: span.end, layer: style.layer, color: style.colour)
        }
    }

    /// Puts one entity in place of the strokes of each run, where its first stroke was.
    private mutating func merge(_ taken: [Taken]) {
        var newEntities: [DXF.Entity] = []
        var newIdentities: [DXF.Identity] = []
        var newLineTypes: [String?] = []
        var newWidths: [Double] = []
        newEntities.reserveCapacity(entities.count)
        func keep(_ index: Int) {
            moved[index] = newEntities.count
            newEntities.append(entities[index])
            newIdentities.append(identities[index])
            newLineTypes.append(lineTypes[index])
            newWidths.append(widths[index])
        }
        var index = 0
        for run in taken {
            while index < run.first {
                keep(index)
                index += 1
            }
            report(run, at: newEntities.count..<(newEntities.count + 1))
            for stroke in run.entities {
                moved[stroke] = newEntities.count
                if case .polyline = entities[stroke] {
                    counts.polyline -= 1
                } else {
                    counts.line -= 1
                }
            }
            let entity = entity(for: run)
            switch entity {
            case .circle: counts.circle += 1
            case .arc: counts.arc += 1
            default: counts.line += 1
            }
            let identity = identities[run.first]
            newEntities.append(entity)
            newIdentities.append(
                DXF.Identity(
                    locator: identity.locator + ":\(PDF.ArcFit.provenance)", via: identity.via,
                    blocks: identity.blocks))
            newLineTypes.append(run.name)
            newWidths.append(widths[run.first])
            index = run.first + run.count
        }
        while index < entities.count {
            keep(index)
            index += 1
        }
        entities = newEntities
        identities = newIdentities
        lineTypes = newLineTypes
        widths = newWidths
    }
}
