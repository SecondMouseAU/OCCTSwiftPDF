// Page+Drawing.swift
// OCCTSwiftPDF
//
// A page as a DXF.Drawing: upright, in millimetres on the paper, one entity per stroked piece and
// text run, each with an identity that names where it came from.

import CoreGraphics
import Foundation
import SwiftDXF

extension PDF.Page {
    /// The transform from page coordinates to millimetres on the upright sheet, with the crop
    /// box's lower left corner at the origin and the page's `/Rotate` applied.
    public var toPaper: CGAffineTransform {
        let box = cropBox
        let millimetres = 25.4 / 72
        let w = box.width
        let h = box.height
        // Upright coordinates for a page shown turned clockwise by `rotation`.
        let upright: CGAffineTransform
        switch rotation {
        case 90: upright = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
        case 180: upright = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 270: upright = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
        default: upright = .identity
        }
        return CGAffineTransform(translationX: -box.minX, y: -box.minY)
            .concatenating(upright)
            .concatenating(CGAffineTransform(scaleX: millimetres, y: millimetres))
    }

    /// The page as a drawing in millimetres on the paper.
    ///
    /// Stroked paths become lines, polylines (runs of straight segments) and degree-3 splines
    /// (one per Bezier curve), so SwiftDXF's `Entity.fitted(tolerance:)` can turn curves into arcs.
    /// This is the unrecovered read: it never fits, and a circle is still four splines.
    /// ``fittedDrawing(_:)`` is the typed read, which recovers circles, arcs, ellipses and one
    /// spline for each smooth chain.
    /// Text runs with characters become text, including invisible ones (render mode 3): a writer
    /// that draws text as shapes often lays the same text invisibly over them, so it can be
    /// searched, and that is then the only text there is. Filled-only paths, images, text with no
    /// characters and a frame drawn on the page's own edge (`PAGE BORDER`) are counted in
    /// `skipped` by layer, not drawn. Content in no optional content group is on layer `0`, and
    /// each group is on a layer of its own, named as ``PDF/Document/layers`` says.
    ///
    /// Each stroked entity has a line type in `entityLineTypes`, index for index with `entities`
    /// as `identities` is: ``PDF/continuousLineType`` for a solid stroke, and for a dashed one the
    /// name ``PDF/lineTypeName(ofDash:)`` makes of its pattern, the same on every page and in
    /// every read. `lineTypes` has a record for each name in use, with the pattern in
    /// millimetres on the paper (a dash positive, a gap negative): there is no line type scale
    /// to apply. A text has no line type. The dash phase is not read, and a dashed line that a
    /// writer draws as short solid strokes is `Continuous`, stroke by stroke
    /// (``fittedDrawing(_:)`` can take it for one line, circle or arc:
    /// ``PDF/ArcFitting/dashedLines``).
    ///
    /// Text recovered from shapes by OCR (``PDF/TextDecoding/ocr``, only on a page from
    /// ``PDF/Document/recoveringShapeText(options:)``) is drawn like any other, and its entity's
    /// identity ends in `:ocr` and its place among the OCR text (`p1:op5:ocr0`), so a consumer can
    /// tell it from text read from the file (the number depends on which text was accepted, so it
    /// is not stable across recognisers). The filled shapes the text came from are still counted
    /// in `skipped["FILL"]`; the stroked ones are not drawn either, since they are the text now,
    /// and are counted in `skipped["OCR TEXT"]`.
    public func drawing() -> DXF.Drawing {
        build(fitting: nil).drawing
    }

    /// The page as a drawing in millimetres on the paper, with what it recognises typed: a circle
    /// or arc as `CIRCLE` or `ARC`, an ellipse or elliptical arc as `ELLIPSE`, a smooth curve as
    /// one spline, never as chords, samples or a spline for each Bezier curve.
    ///
    /// With the default `fitting` this is the typed read, the one a consumer that builds geometry
    /// wants, and ``drawing()`` is the unrecovered read: it never recovers anything. A run of
    /// curves, or of short straight lines, is taken for one circle when a circle fitted over the
    /// whole run passes within the tolerances of `fitting` of all of it, or when the calibrated
    /// test takes it for one; for an ellipse when an ellipse does and the best circle does not; a
    /// chain of Bezier curves that runs smoothly, and a long smooth run of chords, are one spline.
    /// A corner ends any of them, and a real polyline stays lines. Everything else is as
    /// ``drawing()`` has it, except that the pieces of a path after a recovered run are numbered
    /// from where it left off (a circle of four curves is one piece, so a line after it is `:1`,
    /// not `:4`), and that a point a subpath repeats (a `lineto` to where the pen already is, in
    /// a subpath that also draws a line or a curve) is no entity and takes no number, where
    /// ``drawing()`` has a `LINE` of no length for one that lies beside a curve. Such a point is
    /// a vertex written twice: a circle, arc, ellipse or spline is fitted across it as if it
    /// were written once, and it is no segment of the run. Where it lies between a run of lines
    /// and a curve or a recovered entity, the polyline of those lines has the joint as one
    /// vertex, and is a `LINE` where one line is left. A stroke of no length that is a
    /// subpath of its own is an entity in both.
    /// Each circle or arc has a ``PDF/ArcFit`` with its radius, centre and residual,
    /// each ellipse a ``PDF/EllipseFit``, and each spline a ``PDF/CurveChain``, all tagged
    /// `FITTED`, and the entity's identity locator ends in `:FITTED`. Each kind can be turned off
    /// on ``PDF/ArcFitting``. Line types are as ``drawing()`` gives them: a recovered entity has
    /// that of the strokes it replaced, which all have one dash pattern, and its report has the
    /// pattern in `dash`.
    ///
    /// With ``PDF/ArcFitting/dashedLines`` set, which it is not by default, a dashed line,
    /// circle or arc that the writer drew dash by dash as short solid strokes is recovered too:
    /// the strokes become one `LINE`, `CIRCLE` or `ARC` with a line type named from the
    /// measured pattern, or keep their entities and take that line type, and
    /// ``PDF/FittedDrawing/dashedLines`` and ``PDF/FittedDrawing/dashedArcs`` list each
    /// (``PDF/DashRecovery`` says what is taken for one). A dashed ellipse is in
    /// ``PDF/FittedDrawing/dashedEllipses``, and a run of dashes that takes a line type and no
    /// shape in ``PDF/FittedDrawing/dashedStrokes``, so that every entity whose line type was
    /// read from its strokes, and not stated by the file, is in one of the four lists.
    public func fittedDrawing(_ fitting: PDF.ArcFitting = PDF.ArcFitting()) -> PDF.FittedDrawing {
        build(fitting: fitting)
    }

    private func build(fitting: PDF.ArcFitting?) -> PDF.FittedDrawing {
        let transform = toPaper
        // The circles and arcs, and the splines, to put in place of curves and lines, where they
        // were drawn.
        var plan: ArcPlan?
        var curvePlan = CurvePlan()
        // The step of the grid the page's coordinates are rounded to, as far as it is known.
        var gridStep = 0.0
        if let fitting {
            let grids = subpathGrids()
            let searched = searchedSubpaths()
            let noise = coordinateNoise(fitting, grids: grids, searched: searched)
            gridStep = noise.gridStep
            let ends =
                fitting.curveContinuation == .never ? nil : subpathEnds(searched: searched)
            var arcs = arcPlan(
                fitting, grids: grids, searched: searched, noise: noise, ends: ends)
            curvePlan = self.curvePlan(
                fitting, arcs: &arcs, grids: grids, searched: searched, noise: noise, ends: ends)
            // Last, over what all of that left: an arc that is a circle whose start the
            // driver rounded to the page's grid.
            // The second reads the driver's smallest circle, which the tolerances took no
            // whole arc of, from where its stroke ends.
            if fitting.gridGapCircles {
                planGridGapCircles(&arcs)
                planGridStartCircles(
                    fitting, arcs: &arcs, curves: &curvePlan, grids: grids, searched: searched,
                    noise: noise)
            }
            // And an arc joined from strokes that close on themselves, short of the turn
            // by a piece of curve one step of that grid long.
            if fitting.bridgedCircles {
                planBridgedCircles(fitting, &arcs, curves: &curvePlan)
            }
            plan = arcs
        }
        var fits: [PDF.ArcFit] = []
        var emitted = Set<Int32>()
        var curvesReplaced = 0
        var linesReplaced = 0
        var chains: [PDF.CurveChain] = []
        var ellipses: [PDF.EllipseFit] = []
        var entities: [DXF.Entity] = []
        var identities: [DXF.Identity] = []
        // One line type name for each entity, as `identities` has one identity: that of the
        // stroke's dash pattern, and none for a text.
        var lineTypes: [String?] = []
        // The stroke width of each entity, in millimetres on the paper; 0 for a text.
        var widths: [Double] = []
        // The operator index of each entity's source, and those of what is painted and is not
        // a stroke among the entities (fills, texts, images): the recovery of dashed lines
        // asks whether anything was drawn between two strokes.
        var orders: [Int] = []
        var interruptions: [Int] = []
        var table = LineTypeTable()
        var counts = DXF.Drawing.Counts()
        var skipped: [String: Int] = [:]
        var skippedByLayer: [String: [String: Int]] = [:]
        var layerNames: [String] = ["0"]

        func layerName(_ layer: String?) -> String {
            let name = layer ?? "0"
            if !layerNames.contains(name) { layerNames.append(name) }
            return name
        }
        func skip(_ type: String, _ layer: String) {
            skipped[type, default: 0] += 1
            skippedByLayer[type, default: [:]][layer, default: 0] += 1
        }
        func point(_ p: CGPoint) -> DXF.Point {
            let q = p.applying(transform)
            return DXF.Point(q.x, q.y)
        }
        // One painted path can become several entities, so each gets the path's source and its
        // place among them: `p1:op5:0`, `p1:op5:1`. A text is `p1:op7`. Text recovered by OCR is
        // `p1:op5:ocr0`: the first shape it was drawn with, and its place among the OCR text.
        func add(
            _ entity: DXF.Entity, _ source: PDF.Source, piece: Int? = nil, fitted: Bool = false,
            recovered: Int? = nil, lineType: String? = nil, width: Double = 0
        ) {
            entities.append(entity)
            lineTypes.append(lineType)
            widths.append(width)
            orders.append(source.operatorIndex)
            let locator =
                "p\(source.page):op\(source.operatorIndex)" + (piece.map { ":\($0)" } ?? "")
                + (recovered.map { ":ocr\($0)" } ?? "")
                + (fitted ? ":\(PDF.ArcFit.provenance)" : "")
            identities.append(
                DXF.Identity(
                    locator: locator, via: source.forms,
                    blocks: source.forms.map { String($0.split(separator: "#").first ?? "") }))
        }

        // The subpaths of shapes that text recovered by OCR was drawn with: they are the text now.
        let consumed = ocrShapes

        // What is left out below is restated in `hasDrawnContent`, which `kind` goes by.
        for (pathIndex, path) in paths.enumerated() {
            let layer = layerName(path.layer)
            guard path.paint != .fill else {
                skip("FILL", layer)
                interruptions.append(path.source.operatorIndex)
                continue
            }
            let colour = Self.aci(path.strokeColour)
            // Every entity of a path is stroked with the path's one dash pattern, so each takes
            // its line type, and a recovered one reports the pattern too. A recovery that reads
            // across paths (the joining of arcs) joins only strokes of one pattern.
            let dash = LineTypeTable.millimetres(of: path.dash)
            let lineType = table.name(ofDash: dash)
            var piece = 0
            func addPiece(_ entity: DXF.Entity, fitted: Bool = false) {
                add(
                    entity, path.source, piece: piece, fitted: fitted, lineType: lineType,
                    width: path.lineWidth * 25.4 / 72)
                piece += 1
            }
            for (subpathIndex, subpath) in path.subpaths.enumerated() {
                // A subpath that is OCR text is converted like any other and then taken out
                // again, so the pieces after it in its path keep the numbers they have on a page
                // that was not recovered, whatever the recogniser accepted.
                let mark = (entities.count, identities.count, counts)
                let isText = consumed[pathIndex]?.contains(subpathIndex) == true
                defer {
                    if isText {
                        entities.removeSubrange(mark.0...)
                        identities.removeSubrange(mark.1...)
                        lineTypes.removeSubrange(mark.0...)
                        widths.removeSubrange(mark.0...)
                        orders.removeSubrange(mark.0...)
                        counts = mark.2
                        skip("OCR TEXT", layer)
                    }
                }
                if isPageBorder(subpath) {
                    skip("PAGE BORDER", layer)
                    continue
                }
                var run: [DXF.Point] = [point(subpath.start)]
                var previous = subpath.start
                // Whether the run starts where a curve or a recovered entity ended.
                var followsPiece = false
                func flush(closed: Bool, beforePiece: Bool = false) {
                    defer { followsPiece = true }
                    // The typed read has no entity for a point the subpath's own geometry
                    // starts or ends on (issue 56).
                    if fitting != nil, Self.isOnePoint(run), hasLength(subpath) { return }
                    // Nor a second vertex where the run meets a curve or a recovered entity:
                    // the joint is a vertex once (issue 67).
                    var run = run
                    if fitting != nil {
                        let once = Self.joined(run, after: followsPiece, before: beforePiece)
                        if once.count < run.count, hasLength(subpath) { run = once }
                    }
                    if run.count == 2 && !closed {
                        addPiece(.line(a: run[0], b: run[1], layer: layer, color: colour))
                        counts.line += 1
                    } else if run.count >= 2 {
                        let vertices = (closed ? run.dropLast() : run[...]).map {
                            DXF.PolyVertex($0)
                        }
                        addPiece(
                            .polyline(
                                vertices: vertices, closed: closed, layer: layer, color: colour))
                        counts.polyline += 1
                    }
                }
                var hasCurve = false
                let segments = subpath.segments
                // Whether the subpath's first element that has length is a curve or part of a
                // recovered entity: a run that comes back to the start then ends on that piece.
                let startsOnPiece: Bool = {
                    guard fitting != nil else { return false }
                    var from = subpath.start
                    for (place, segment) in segments.enumerated() {
                        if let plan, plan.owner[pathIndex][subpathIndex][place] >= 0 { return true }
                        switch segment {
                        case .curve: return true
                        case .line(let to):
                            if to != from { return false }
                            from = to
                        }
                    }
                    return false
                }()
                var index = 0
                while index < segments.count {
                    if let plan, case let id = plan.owner[pathIndex][subpathIndex][index], id >= 0 {
                        // A circle or arc takes this segment and those after it that it owns.
                        flush(closed: false, beforePiece: true)
                        hasCurve = true
                        var end = index
                        while end < segments.count,
                            plan.owner[pathIndex][subpathIndex][end] == id
                        {
                            end += 1
                        }
                        if emitted.insert(id).inserted {
                            let placed = plan.arcs[Int(id)]
                            var fit = Self.fit(of: placed, entityIndex: entities.count)
                            // Arcs are joined only within one dash pattern, so this path's,
                            // the stroke of the run drawn first, is that of every stroke of it.
                            fit.dash = dash
                            fits.append(fit)
                            let entity = Self.entity(for: placed.arc, layer: layer, colour: colour)
                            addPiece(entity, fitted: true)
                            if case .circle = entity { counts.circle += 1 } else { counts.arc += 1 }
                            curvesReplaced += placed.arc.curves
                            linesReplaced += placed.arc.lines
                        }
                        previous = segments[end - 1].end
                        run = [point(previous)]
                        index = end
                        continue
                    }
                    if !curvePlan.items.isEmpty,
                        let item = curvePlan.items[pathIndex][subpathIndex][index]
                    {
                        flush(closed: false, beforePiece: true)
                        hasCurve = true
                        switch item {
                        case .spline(let chain):
                            var report = chain.report
                            report.entityIndex = entities.count
                            report.dash = dash
                            addPiece(
                                .spline(
                                    DXF.Spline(
                                        degree: 3, flags: 8,
                                        controlPoints: chain.spline.control.map {
                                            DXF.Point($0.x, $0.y)
                                        }, knots: chain.spline.knots, layer: layer,
                                        color: colour)), fitted: true)
                            chains.append(report)
                            counts.spline += 1
                        case .ellipse(let placed):
                            var fit = Self.ellipseFit(of: placed, entityIndex: entities.count)
                            fit.dash = dash
                            addPiece(
                                .ellipse(
                                    center: fit.center, majorAxis: fit.majorAxis,
                                    ratio: fit.ratio, startParam: fit.startParameter,
                                    endParam: fit.endParameter, layer: layer, color: colour),
                                fitted: true)
                            ellipses.append(fit)
                            counts.ellipse += 1
                            if placed.input == .curves {
                                curvesReplaced += placed.segments
                            } else {
                                linesReplaced += placed.segments
                            }
                        }
                        previous = segments[item.range.upperBound - 1].end
                        run = [point(previous)]
                        index = item.range.upperBound
                        continue
                    }
                    switch segments[index] {
                    case .line(let to):
                        run.append(point(to))
                    case .curve(let c1, let c2, let to):
                        hasCurve = true
                        flush(closed: false, beforePiece: true)
                        let spline = DXF.Spline(
                            degree: 3, flags: 8,
                            controlPoints: [point(previous), point(c1), point(c2), point(to)],
                            knots: [0, 0, 0, 0, 1, 1, 1, 1], layer: layer, color: colour)
                        addPiece(.spline(spline))
                        counts.spline += 1
                        run = [point(to)]
                    }
                    previous = segments[index].end
                    index += 1
                }
                let closed = subpath.isClosed && !hasCurve && run.count > 3
                flush(
                    closed: closed,
                    beforePiece: !closed && startsOnPiece && run.last == point(subpath.start))
            }
        }

        let paperRotation = Double(rotation)
        var recoveredCount = 0
        for text in texts {
            let layer = layerName(text.layer)
            guard let string = text.text, !string.isEmpty else {
                skip("TEXT", layer)
                continue
            }
            add(
                .text(
                    at: point(text.origin), height: text.height * 25.4 / 72,
                    rotationDeg: Self.normalised(text.rotationDeg - paperRotation), string: string,
                    layer: layer, color: 7),
                text.source, recovered: text.decoding == .ocr ? recoveredCount : nil)
            if text.decoding == .ocr { recoveredCount += 1 }
            counts.text += 1
        }
        for _ in images { skip("IMAGE", layerName(nil)) }

        // A dashed line, circle or arc drawn dash by dash: its strokes marked, or made one
        // entity.
        var dashedLines: [PDF.DashedLine] = []
        var dashedArcs: [PDF.DashedArc] = []
        var dashedEllipses: [PDF.DashedEllipse] = []
        var dashedStrokes: [PDF.DashedStrokes] = []
        if let recovery = fitting?.dashedLines, recovery.mode != .off {
            interruptions += texts.map(\.source.operatorIndex)
            interruptions += images.map(\.source.operatorIndex)
            var pass = DashedLineRecovery(
                entities: entities, identities: identities, lineTypes: lineTypes, widths: widths,
                counts: counts, orders: orders, interruptions: interruptions.sorted())
            pass.minimumSagitta = fitting?.minimumSagitta ?? 0
            pass.recover(recovery, step: gridStep, table: &table)
            entities = pass.entities
            identities = pass.identities
            lineTypes = pass.lineTypes
            counts = pass.counts
            dashedLines = pass.lines
            dashedArcs = pass.arcs
            dashedEllipses = pass.ellipses
            dashedStrokes = pass.strokes
            for index in fits.indices {
                fits[index].entityIndex = pass.moved[fits[index].entityIndex]
            }
            for index in chains.indices {
                chains[index].entityIndex = pass.moved[chains[index].entityIndex]
            }
            for index in ellipses.indices {
                ellipses[index].entityIndex = pass.moved[ellipses[index].entityIndex]
            }
        }

        var drawing = DXF.Drawing(
            version: "PDF", entities: entities, counts: counts, insUnits: 4, skipped: skipped,
            skippedByLayer: skippedByLayer,
            layers: layerNames.map {
                DXF.Layer(name: $0, identity: DXF.Identity(locator: "LAYER:\($0)"))
            }, lineTypes: table.records(for: lineTypes))
        drawing.identities = identities
        drawing.entityLineTypes = lineTypes
        return PDF.FittedDrawing(
            drawing: drawing, fits: fits, curvesReplaced: curvesReplaced,
            linesReplaced: linesReplaced, chains: chains, ellipses: ellipses,
            dashedLines: dashedLines, dashedArcs: dashedArcs, dashedEllipses: dashedEllipses,
            dashedStrokes: dashedStrokes)
    }

    /// Whether a run of vertices is one point written again: a `lineto` to where the pen is.
    static func isOnePoint(_ run: [DXF.Point]) -> Bool {
        guard let first = run.first, run.count >= 2 else { return false }
        return run.allSatisfy { $0 == first }
    }

    /// A run of vertices without the copies of its first vertex that follow it, where the run
    /// starts on the end of a curve or a recovered entity (`after`), and without those of its
    /// last, where one starts on its end (`before`).
    ///
    /// Such a copy is a `lineto` to where the pen is, at the joint of the run and its neighbour:
    /// the joint written twice. A run that is one point throughout comes back as it is.
    static func joined(_ run: [DXF.Point], after: Bool, before: Bool) -> [DXF.Point] {
        var run = run[...]
        if after {
            while run.count > 2, run[run.startIndex + 1] == run[run.startIndex] {
                run = run.dropFirst()
            }
        }
        if before {
            while run.count > 2, run[run.endIndex - 2] == run[run.endIndex - 1] {
                run = run.dropLast()
            }
        }
        return Array(run)
    }

    /// Whether a subpath draws anything but one point.
    ///
    /// It does where it has a line or a curve that goes somewhere else on the paper than the
    /// subpath starts. A curve whose controls and end are all on that start has no length.
    func hasLength(_ subpath: PDF.Subpath) -> Bool {
        let transform = toPaper
        let start = subpath.start.applying(transform)
        for segment in subpath.segments {
            switch segment {
            case .line(let end):
                if end.applying(transform) != start { return true }
            case .curve(let control1, let control2, let end):
                let points = [control1, control2, end].map { $0.applying(transform) }
                if points.contains(where: { $0 != start }) { return true }
            }
        }
        return false
    }

    /// The subpaths that text recovered by OCR was drawn with, by path: ``drawing()`` leaves them
    /// out, and no circle or arc is looked for in them.
    var ocrShapes: [Int: Set<Int>] {
        var shapes: [Int: Set<Int>] = [:]
        for text in texts where text.decoding == .ocr {
            for shape in text.shapes { shapes[shape.path, default: []].insert(shape.subpath) }
        }
        return shapes
    }

    /// A closed run of straight segments whose corners are the page's corners, within one point:
    /// the frame some PDF writers draw round the page (MicroArts JWtoPDF does), which is not part
    /// of the drawing.
    func isPageBorder(_ subpath: PDF.Subpath) -> Bool {
        guard subpath.isClosed, (4...5).contains(subpath.segments.count) else { return false }
        var points = [subpath.start]
        for segment in subpath.segments {
            guard case .line(let to) = segment else { return false }
            points.append(to)
        }
        let box = cropBox
        let corners = [
            CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY),
        ]
        func near(_ a: CGPoint, _ b: CGPoint) -> Bool { abs(a.x - b.x) <= 1 && abs(a.y - b.y) <= 1 }
        return corners.allSatisfy { corner in points.contains { near($0, corner) } }
            && points.allSatisfy { point in corners.contains { near($0, point) } }
    }

    static func normalised(_ degrees: Double) -> Double {
        let r = degrees.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    /// The nearest of the eight basic AutoCAD colours: black and white are 7.
    static func aci(_ colour: PDF.Colour) -> Int {
        let palette: [(Int, Double, Double, Double)] = [
            (1, 1, 0, 0), (2, 1, 1, 0), (3, 0, 1, 0), (4, 0, 1, 1), (5, 0, 0, 1), (6, 1, 0, 1),
            (7, 0, 0, 0), (7, 1, 1, 1), (8, 0.5, 0.5, 0.5),
        ]
        return palette.min { a, b in
            distance(colour, a) < distance(colour, b)
        }!.0
    }

    private static func distance(_ c: PDF.Colour, _ p: (Int, Double, Double, Double)) -> Double {
        let dr = c.red - p.1
        let dg = c.green - p.2
        let db = c.blue - p.3
        return dr * dr + dg * dg + db * db
    }
}
