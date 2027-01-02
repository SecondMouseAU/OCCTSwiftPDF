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
    /// The least a recovered circle, arc or ellipse bows, in millimetres on the paper
    /// (``PDF/ArcFitting/minimumSagitta``); 0 for no limit.
    var minimumSagitta = 0.0
    /// The lines recovered, in the order of their entities.
    var lines: [PDF.DashedLine] = []
    /// The circles and arcs recovered, in the order of their entities.
    var arcs: [PDF.DashedArc] = []
    /// The ellipses recovered, in the order of their entities.
    var ellipses: [PDF.DashedEllipse] = []
    /// The runs given a line type and no shape, in the order of their entities.
    var strokes: [PDF.DashedStrokes] = []
    /// Where each entity the pass was given is afterwards: its own index, or that of the line,
    /// circle, arc or ellipse it became part of.
    var moved: [Int] = []

    /// A run taken for one dashed entity: its strokes are the entities `first` and those after
    /// it, `count` in all.
    struct Taken {
        enum Shape {
            case line(DashRun)
            case arc(ArcDashRun)
            case ellipse(EllipseDashRun)
            /// Dashes that one circle fits within the tolerance and an ellipse fits markedly
            /// better (``ArcDashRun/isBetterAnEllipse(_:sigma:)``): a piece of an ellipse,
            /// or of two curves that meet. They are dashes and no one shape is claimed for
            /// them.
            case dashes(ArcDashRun)

            /// How much the shape says: a line the least and an ellipse the most.
            var rank: Int {
                switch self {
                case .line: return 0
                case .arc, .dashes: return 1
                case .ellipse: return 2
                }
            }

            /// How many ranks there are.
            static let ranks = 3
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
            case .arc(let arc), .dashes(let arc): return arc.pointCount
            case .ellipse(let ellipse): return ellipse.closing == nil ? 0 : 1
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
        var found =
            straightRuns(options, tolerance) + curvedRuns(options, tolerance)
            + ellipticRuns(options, tolerance)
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
            guard
                let pattern = DashPattern.read(
                    dashes: run.lengths, gaps: run.gaps, tolerance: tolerance, options: options,
                    minimum: options.minimumArcDashes)
            else { return nil }
            // A piece of an ellipse lies within the tolerance of a circle too.
            let oval = options.ellipses && run.isBetterAnEllipse(vertices, sigma: sigma)
            // A circle or arc that bows under the floor is not claimed. A run that claims no
            // shape (`oval`) makes no arc, and the floor is not asked of it.
            if !oval && bowsTooLittle(run, pattern, tolerance) { return nil }
            return Taken(
                shape: oval ? .dashes(run) : .arc(run), pattern: pattern, first: run.first,
                count: run.count)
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

    /// Whether the circle or arc that the dashes of `run` would be bows less than
    /// ``minimumSagitta``: a circle by its radius, an arc from the start of its first dash to
    /// its end.
    private func bowsTooLittle(
        _ run: ArcDashRun, _ pattern: DashPattern, _ tolerance: Double
    ) -> Bool {
        guard minimumSagitta > 0 else { return false }
        let sweep =
            Self.isCircle(run, pattern, tolerance) ? 2 * .pi : run.sweep + run.closingSweep
        return ArcRecovery.sagitta(radius: run.circle.radius, sweep: sweep) < minimumSagitta
    }

    /// The runs of strokes all the way round one ellipse that show a line type.
    ///
    /// The lengths and gaps are measured on the circle the ellipse is a squashed copy of, and
    /// where they show no line type there, along the strokes themselves.
    private func ellipticRuns(_ options: PDF.DashRecovery, _ tolerance: Double) -> [Taken] {
        guard options.arcs, options.ellipses else { return [] }
        let strokes = entities.indices.map { index -> ArcDashStroke? in
            guard lineTypes[index] == PDF.continuousLineType else { return nil }
            return ArcDashStroke(
                entities[index], index: index, width: widths[index],
                forms: identities[index].via, order: index < orders.count ? orders[index] : 0)
        }
        let least = options.minimumEllipseDashes
        let runs = EllipseDashRun.find(
            strokes, tolerance: tolerance, options: options, least: least,
            interruptions: interruptions)
        return runs.compactMap { found -> Taken? in
            // A whole ellipse bows by its semi-minor axis.
            if minimumSagitta > 0 && found.ellipse.minor < minimumSagitta { return nil }
            for spacing in [PDF.DashedEllipse.Spacing.parameter, .length] {
                var run = found
                run.spacing = spacing
                // A vertex off by the tolerance is off by more on the circle of the major
                // axis, by the ratio of the axes where the ellipse is flattest.
                let bound = spacing == .parameter ? tolerance / run.ellipse.ratio : tolerance
                // An arc of an ellipse is not taken: only dashes that go all the way round.
                guard
                    let pattern = DashPattern.read(
                        dashes: run.measuredLengths, gaps: run.measuredGaps, tolerance: bound,
                        options: options, minimum: least),
                    Self.isWhole(run, pattern, tolerance)
                else { continue }
                if options.zeroLengthStrokes { run.closing = closing(run, among: strokes) }
                return Taken(
                    shape: .ellipse(run), pattern: pattern, first: run.first, count: run.count)
            }
            return nil
        }
    }

    /// The stroke of no length that ends `run`: the entity after its last stroke, where that is
    /// a point in the run's style, with nothing painted between, on the start of the run's
    /// first dash or on the end of its last.
    private func closing(_ run: EllipseDashRun, among strokes: [ArcDashStroke?])
        -> ArcDashStroke?
    {
        let next = run.first + run.count
        guard next < strokes.count, let point = strokes[next], point.isPoint,
            let last = run.dashes[run.dashes.count - 1].strokes.last,
            last.style == point.style,
            !DashRun.interrupted(interruptions, after: last.order, before: point.order)
        else { return nil }
        let ends = [run.dashes[0].start, run.dashes[run.dashes.count - 1].end]
        return ends.contains { DashStroke.distance($0, point.points[0]) <= ArcDashRun.meeting }
            ? point : nil
    }

    /// `found` with no stroke in two runs, in the order of their entities.
    ///
    /// A few dashes of a wide arc lie along one line as well as on its circle, so the search
    /// for lines takes them three or four at a time, and the dashes of an ellipse are taken a
    /// few at a time by both the other searches. A run keeps its strokes where every run that
    /// says less (``Taken/Shape/rank``) and shares one with it lies wholly within it, and
    /// those runs are dropped; where one of them reaches outside it, that one is kept and the
    /// run dropped. The ellipses are settled first, against the arcs and the lines alike, and
    /// then the arcs that are left against the lines that are left: an arc that has given its
    /// strokes to an ellipse says nothing about a line. The lines are therefore what they are
    /// without the other searches, less those that are pieces of an arc or an ellipse.
    ///
    /// Each search leaves no stroke in two of its own runs, so a stroke has one run of each
    /// rank at most, and each is looked at. Were two runs of one rank to share a stroke, the
    /// one that starts first would stand and the other be dropped.
    ///
    /// A run can give way to a run that then gives way itself: an ellipse to an arc that
    /// reaches outside it, and that arc to a line that reaches outside the arc. Its strokes
    /// would be left with no run for the sake of one that is not kept, so a run that was
    /// dropped comes back where none of its strokes is in a run that stands, an ellipse
    /// before an arc. After that every run that is not kept shares a stroke with one that
    /// is.
    static func settled(_ found: [Taken], entities: Int) -> [Taken] {
        var dropped = [Bool](repeating: false, count: found.count)
        // The run of each rank that holds each entity, by its place in `found`.
        var holders = [[Int32]](
            repeating: [Int32](repeating: -1, count: entities), count: Taken.Shape.ranks)
        for (position, run) in found.enumerated() {
            for entity in run.entities { holders[run.shape.rank][entity] = Int32(position) }
        }
        for rank in (1..<Taken.Shape.ranks).reversed() {
            for (position, run) in found.enumerated()
            where run.shape.rank == rank && !dropped[position] {
                var inside: [Int] = []
                var reachesOut = false
                for lower in holders[..<rank] {
                    for entity in run.entities where lower[entity] >= 0 {
                        let other = Int(lower[entity])
                        if inside.last == other || dropped[other] { continue }
                        let range = found[other].entities
                        if range.lowerBound >= run.entities.lowerBound
                            && range.upperBound <= run.entities.upperBound
                        {
                            inside.append(other)
                        } else {
                            reachesOut = true
                        }
                    }
                }
                if reachesOut {
                    dropped[position] = true
                } else {
                    for other in inside { dropped[other] = true }
                }
            }
        }
        // What is left shares no stroke unless two runs of one rank did.
        var kept: [Taken] = []
        var held = [Bool](repeating: false, count: entities)
        func free(_ run: Taken) -> Bool { !run.entities.contains { held[$0] } }
        let standing = found.indices.filter { !dropped[$0] }.sorted {
            (found[$0].first, -found[$0].shape.rank) < (found[$1].first, -found[$1].shape.rank)
        }
        for position in standing where free(found[position]) {
            kept.append(found[position])
            for entity in found[position].entities { held[entity] = true }
        }
        // A run that gave way to a run that then gave way itself comes back where its strokes
        // are free, the one that says most first.
        let fallen = found.indices.filter { dropped[$0] }.sorted {
            (-found[$0].shape.rank, found[$0].first) < (-found[$1].shape.rank, found[$1].first)
        }
        for position in fallen where free(found[position]) {
            kept.append(found[position])
            for entity in found[position].entities { held[entity] = true }
        }
        return kept.sorted { $0.first < $1.first }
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
                guard run.shape.rank >= other.shape.rank,
                    other.entities.lowerBound >= run.entities.lowerBound,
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
            // What was no circle's without the points is none with them.
            if case .arc(let arc) = run.shape,
                inside.contains(where: {
                    if case .dashes = base[$0].shape { return true }
                    return false
                })
            {
                run.shape = .dashes(arc)
            }
            if inside.count == 1 {
                let only = base[inside[0]]
                if run.shape.rank == only.shape.rank, only.first == run.first,
                    run.count - only.count == run.points
                {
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
        case .arc(let arc), .dashes(let arc):
            ends = arc.innerEnds
            offset = arc.offset
        case .ellipse(let ellipse):
            ends = ellipse.innerEnds
            offset = ellipse.offset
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
        case .ellipse(let found):
            let axis = found.ellipse.majorAxis
            ellipses.append(
                PDF.DashedEllipse(
                    entities: range,
                    center: DXF.Point(found.ellipse.centre.x, found.ellipse.centre.y),
                    majorAxis: DXF.Point(axis.x, axis.y), semiMajor: found.ellipse.major,
                    semiMinor: found.ellipse.minor, maxResidual: found.maxResidual,
                    circleResidual: found.circleResidual, strokes: strokes,
                    spacing: found.spacing, dashes: found.measuredLengths,
                    gap: run.pattern.gap, measured: run.pattern.measured, pattern: pattern,
                    lineType: run.name, lineWidth: found.dashes[0].strokes[0].style.width))
        case .dashes(let arc):
            // No shape is claimed: the report says whose dashes these are, and why.
            self.strokes.append(
                PDF.DashedStrokes(
                    entities: range, reason: .ellipseFitsBetter,
                    circleCenter: DXF.Point(arc.circle.centre.x, arc.circle.centre.y),
                    circleRadius: arc.circle.radius, circleResidual: arc.maxResidual,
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

    /// Whether the dashes of `run` go all the way round its ellipse: what is left after the
    /// last of them is no more than ``circleGaps`` gaps of the pattern and the tolerance, in
    /// the measure the pattern was read in.
    static func isWhole(
        _ run: EllipseDashRun, _ pattern: DashPattern, _ tolerance: Double
    ) -> Bool {
        let open = circleGaps * pattern.gap + tolerance
        switch run.spacing {
        case .parameter:
            return run.remainder <= open
        case .length:
            let last = run.dashes[run.dashes.count - 1].end
            return abs(run.sweep) >= 1.5 * .pi
                && DashStroke.distance(last, run.dashes[0].start) <= open
        }
    }

    /// The entity `run` becomes, with the style of its first stroke.
    private func entity(for run: Taken) -> DXF.Entity? {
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
        case .ellipse(let found):
            let style = found.dashes[0].strokes[0].style
            let axis = found.ellipse.majorAxis
            return .ellipse(
                center: DXF.Point(found.ellipse.centre.x, found.ellipse.centre.y),
                majorAxis: DXF.Point(axis.x, axis.y), ratio: found.ellipse.ratio,
                startParam: 0, endParam: 2 * .pi, layer: style.layer, color: style.colour)
        case .dashes:
            return nil
        }
    }

    /// Puts one entity in place of the strokes of each run, where its first stroke was; the
    /// strokes of a run that has no one shape stay, each with the run's line type.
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
            guard let entity = entity(for: run) else {
                report(run, at: newEntities.count..<(newEntities.count + run.count))
                for stroke in run.entities {
                    keep(stroke)
                    newLineTypes[newLineTypes.count - 1] = run.name
                }
                index = run.first + run.count
                continue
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
            switch entity {
            case .circle: counts.circle += 1
            case .arc: counts.arc += 1
            case .ellipse: counts.ellipse += 1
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
