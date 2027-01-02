// LineTypePairs.swift
// pdfprobe
//
// `pdfprobe line-type-pairs`: the line type of each stroked entity of a PDF's first page against
// that of the reference entity it lies along, by coordinates, by producer.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF
    import TypedScoring

    /// The agreement of one pair, or of the pairs of one producer.
    ///
    /// Lengths are in millimetres on the paper.
    struct LineTypePairTally {
        var files = 0
        var entities = 0
        var matched = 0
        var matchedLength = 0.0
        /// Both solid, and both dashed.
        var bothSolid = 0
        var bothDashed = 0
        /// Both dashed with as many dashes and gaps in a period, and with another number.
        var sameShape = 0
        /// The PDF's entity is solid where the reference is dashed, how many of those are in a
        /// run of solid dashes (``DashRuns``), and the files with any.
        var solidOnDashed = 0
        var solidOnDashedLength = 0.0
        var solidOnDashedInRuns = 0
        var filesSolidOnDashed = 0
        /// The PDF's entity is dashed where the reference is solid.
        var dashedOnSolid = 0
        var dashedOnSolidLength = 0.0
        var ambiguous = 0
        var unmatched = 0
        /// The entities on reference geometry whose line type has no record in the reference's
        /// table, and those that no one reference line type lies along enough of.
        var unknownReference = 0
        var partial = 0
        /// The pairs whose reference has no line type record with a pattern, so that nothing of
        /// it can be dashed.
        var referencesWithoutPatterns = 0
        /// The entities in a run of solid dashes that lie on solid reference geometry: what
        /// ``DashRuns`` takes for dashes and the reference says are not.
        var runsOnSolid = 0
        /// The dashed lines recovered from short solid strokes (``PDF/DashRecovery``), the
        /// strokes they were made of, and the line type names they were given, counted in each
        /// file.
        var recoveredLines = 0
        var recoveredStrokes = 0
        var recoveredNames = 0
        /// The recovered lines with an entity on solid reference geometry, and those all of
        /// whose entities are.
        var recoveredOnSolid = 0
        var recoveredWhollyOnSolid = 0
        /// The dashed circles and arcs recovered from short solid strokes, how many of them
        /// are whole circles, their strokes, and those with an entity on solid reference
        /// geometry.
        var recoveredArcs = 0
        var recoveredCircles = 0
        var recoveredArcStrokes = 0
        var recoveredArcsOnSolid = 0
        var recoveredArcsWhollyOnSolid = 0
        /// The dashed ellipses recovered from short solid strokes, their strokes, and those
        /// with an entity on solid reference geometry.
        var recoveredEllipses = 0
        var recoveredEllipseStrokes = 0
        var recoveredEllipsesOnSolid = 0
        /// The runs of dashes that were given a line type and no shape, their strokes, and
        /// those with an entity on solid reference geometry.
        var shapelessRuns = 0
        var shapelessStrokes = 0
        var shapelessOnSolid = 0
        /// For each pair of dashed line types of one shape, the PDF's period over the
        /// reference's on the paper (its pattern times `$LTSCALE` times the placement's scale).
        var periodRatios: [Double] = []
        /// The pairs of names met, `<PDF's> on <reference's>`.
        var names: [String: Int] = [:]

        var agree: Int { bothSolid + bothDashed }
        var disagree: Int { solidOnDashed + dashedOnSolid }

        mutating func add(_ other: LineTypePairTally) {
            files += other.files
            entities += other.entities
            matched += other.matched
            matchedLength += other.matchedLength
            bothSolid += other.bothSolid
            bothDashed += other.bothDashed
            sameShape += other.sameShape
            solidOnDashed += other.solidOnDashed
            solidOnDashedLength += other.solidOnDashedLength
            solidOnDashedInRuns += other.solidOnDashedInRuns
            filesSolidOnDashed += other.filesSolidOnDashed
            dashedOnSolid += other.dashedOnSolid
            dashedOnSolidLength += other.dashedOnSolidLength
            ambiguous += other.ambiguous
            unmatched += other.unmatched
            unknownReference += other.unknownReference
            partial += other.partial
            referencesWithoutPatterns += other.referencesWithoutPatterns
            runsOnSolid += other.runsOnSolid
            recoveredLines += other.recoveredLines
            recoveredStrokes += other.recoveredStrokes
            recoveredNames += other.recoveredNames
            recoveredOnSolid += other.recoveredOnSolid
            recoveredWhollyOnSolid += other.recoveredWhollyOnSolid
            recoveredArcs += other.recoveredArcs
            recoveredCircles += other.recoveredCircles
            recoveredArcStrokes += other.recoveredArcStrokes
            recoveredArcsOnSolid += other.recoveredArcsOnSolid
            recoveredArcsWhollyOnSolid += other.recoveredArcsWhollyOnSolid
            recoveredEllipses += other.recoveredEllipses
            recoveredEllipseStrokes += other.recoveredEllipseStrokes
            recoveredEllipsesOnSolid += other.recoveredEllipsesOnSolid
            shapelessRuns += other.shapelessRuns
            shapelessStrokes += other.shapelessStrokes
            shapelessOnSolid += other.shapelessOnSolid
            periodRatios += other.periodRatios
            names.merge(other.names, uniquingKeysWith: +)
        }

        var line: String {
            "entities \(entities)\tmatched \(matched)\tagree \(agree)"
                + " (solid \(bothSolid), dashed \(bothDashed), same shape \(sameShape))"
                + "\tdisagree \(disagree)"
                + String(
                    format: " (solid on dashed %d, %.0f mm, %.2f%% of matched length, %d in runs;"
                        + " dashed on solid %d, %.0f mm)", solidOnDashed, solidOnDashedLength,
                    100 * solidOnDashedLength / max(matchedLength, 1e-9), solidOnDashedInRuns,
                    dashedOnSolid, dashedOnSolidLength)
                + "\tambiguous \(ambiguous)\treference line type unknown \(unknownReference)"
                + "\tpartial \(partial)\tunmatched \(unmatched)"
                + "\treferences without a pattern \(referencesWithoutPatterns)"
                + "\tin runs on solid \(runsOnSolid)"
                + "\tdashed lines recovered \(recoveredLines) from \(recoveredStrokes) strokes,"
                + " \(recoveredNames) line types, \(recoveredOnSolid) with an entity on solid"
                + " reference geometry (\(recoveredWhollyOnSolid) wholly)" + curved + oval
                + shapeless
                + ratios
        }

        /// The circles and arcs recovered from dashes, where there are any.
        private var curved: String {
            guard recoveredArcs > 0 else { return "" }
            return "\tdashed circles and arcs recovered \(recoveredArcs)"
                + " (\(recoveredCircles) circles) from \(recoveredArcStrokes) strokes,"
                + " \(recoveredArcsOnSolid) with an entity on solid reference geometry"
                + " (\(recoveredArcsWhollyOnSolid) wholly)"
        }

        /// The ellipses recovered from dashes, where there are any.
        private var oval: String {
            guard recoveredEllipses > 0 else { return "" }
            return "\tdashed ellipses recovered \(recoveredEllipses) from"
                + " \(recoveredEllipseStrokes) strokes, \(recoveredEllipsesOnSolid) with an"
                + " entity on solid reference geometry"
        }

        /// The runs of dashes with a line type and no shape, where there are any.
        private var shapeless: String {
            guard shapelessRuns > 0 else { return "" }
            return "\tdashes with no shape \(shapelessRuns) runs from"
                + " \(shapelessStrokes) strokes, \(shapelessOnSolid) with an"
                + " entity on solid reference geometry"
        }

        /// The middle and the range of ``periodRatios``, where there are any.
        private var ratios: String {
            let sorted = periodRatios.sorted()
            guard let low = sorted.first, let high = sorted.last else { return "" }
            return String(
                format: "\tperiod over the reference's: median %.3f (%.3f to %.3f)",
                sorted[sorted.count / 2], low, high)
        }
    }

    /// One pair: the page's typed read against `reference`, placed by `placement`.
    func lineTypePair(
        _ page: PDF.Page, reference: DXF.Drawing, placement: PDF.Placement, tolerance: Double,
        examples: Int, options: PDF.ArcFitting = PDF.ArcFitting()
    ) -> (tally: LineTypePairTally, examples: [String]) {
        let fitted = page.fittedDrawing(options)
        let drawing = fitted.drawing
        let comparison = PDF.compareLineTypes(
            drawing, with: reference, placedBy: placement, within: tolerance)
        let runs = DashRuns(drawing)
        var tally = LineTypePairTally()
        tally.files = 1
        tally.recoveredLines = fitted.dashedLines.count
        tally.recoveredStrokes = fitted.dashedLines.reduce(0) { $0 + $1.strokes.count }
        tally.recoveredNames = Set(fitted.dashedLines.map(\.lineType)).count
        tally.entities =
            comparison.matches.count + comparison.ambiguous + comparison.unknownReference
            + comparison.partial + comparison.unmatched
        tally.unknownReference = comparison.unknownReference
        tally.partial = comparison.partial
        tally.referencesWithoutPatterns =
            reference.lineTypes.contains { !$0.isContinuous } ? 0 : 1
        tally.matched = comparison.matches.count
        tally.ambiguous = comparison.ambiguous
        tally.unmatched = comparison.unmatched
        // The reference's patterns on the paper: the record's lengths times the header's global
        // line type scale, then placed.
        let lineTypeScale = reference.headerVariables["$LTSCALE"]?.value(40)?.real ?? 1
        let onPaper = lineTypeScale * placement.scale
        var shown: [String: Int] = [:]
        var lines: [String] = []
        for match in comparison.matches {
            tally.matchedLength += match.length
            tally.names["\(match.lineType) on \(match.referenceLineType)", default: 0] += 1
            let kind: String
            switch (match.isDashed, match.referenceIsDashed) {
            case (false, false):
                tally.bothSolid += 1
                if runs.entities.contains(match.entity) { tally.runsOnSolid += 1 }
                kind = "both solid"
            case (true, true):
                tally.bothDashed += 1
                if match.samePatternShape {
                    tally.sameShape += 1
                    let period = match.pattern.reduce(0) { $0 + abs($1) }
                    let other = match.referencePattern.reduce(0) { $0 + abs($1) } * onPaper
                    if other > 0 { tally.periodRatios.append(period / other) }
                }
                kind = match.samePatternShape ? "both dashed" : "both dashed, another shape"
            case (false, true):
                tally.solidOnDashed += 1
                tally.solidOnDashedLength += match.length
                if runs.entities.contains(match.entity) { tally.solidOnDashedInRuns += 1 }
                kind = "solid on dashed"
            case (true, false):
                tally.dashedOnSolid += 1
                tally.dashedOnSolidLength += match.length
                kind = "dashed on solid"
            }
            guard shown[kind, default: 0] < examples else { continue }
            shown[kind, default: 0] += 1
            let entity = drawing.entities[match.entity]
            let other = reference.entities[match.reference]
            lines.append(
                "    \(kind): \(entity.typeName) \(drawing.identity(ofEntityAt: match.entity).id)"
                    + String(format: " %.2f mm", match.length) + " \(match.lineType)"
                    + " on reference \(other.typeName) \(match.reference)"
                    + " layer \(PDF.describe(layerOf: other)) \(match.referenceLineType)"
                    + " [\(match.referencePattern.map { String(format: "%g", $0) }.joined(separator: " "))]"
                    + (runs.entities.contains(match.entity) ? " (in a run of solid dashes)" : ""))
        }
        tally.filesSolidOnDashed = tally.solidOnDashed > 0 ? 1 : 0
        // Each recovered line with a stroke on solid reference geometry, in full: these are
        // what the recovery may have taken wrongly, and each is to be looked at.
        var outcome: [Int: String] = [:]
        for match in comparison.matches {
            switch (match.isDashed, match.referenceIsDashed) {
            case (true, false): outcome[match.entity] = "on solid"
            case (true, true): outcome[match.entity] = "on dashed"
            default: break
            }
        }
        for index in comparison.ambiguousEntities { outcome[index] = "ambiguous" }
        for index in comparison.partialEntities { outcome[index] = "partial" }
        for index in comparison.unmatchedEntities { outcome[index] = "unmatched" }
        func kinds(of entities: Range<Int>) -> (found: String, onSolid: Int)? {
            var kinds: [String: Int] = [:]
            for index in entities { kinds[outcome[index] ?? "none", default: 0] += 1 }
            guard let onSolid = kinds["on solid"] else { return nil }
            return (
                kinds.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }
                    .joined(separator: ", "), onSolid
            )
        }
        func lengths(_ dashes: [Double]) -> String {
            dashes.prefix(8).map { String(format: "%.3f", $0) }.joined(separator: " ")
                + (dashes.count > 8 ? " ..." : "")
        }
        for line in fitted.dashedLines {
            guard let (found, onSolid) = kinds(of: line.entities) else { continue }
            tally.recoveredOnSolid += 1
            if onSolid == line.entities.count { tally.recoveredWhollyOnSolid += 1 }
            lines.append(
                "    recovered on solid: \(line.strokes[0].id) \(line.strokes.count) strokes"
                    + String(
                        format: " from (%.2f, %.2f) to (%.2f, %.2f)", line.start.x, line.start.y,
                        line.end.x, line.end.y)
                    + " dashes [\(lengths(line.dashes))]"
                    + String(format: " gap %.3f", line.gap) + " \(line.lineType): \(found)")
        }
        tally.recoveredArcs = fitted.dashedArcs.count
        tally.recoveredCircles = fitted.dashedArcs.filter { $0.shape == .circle }.count
        tally.recoveredArcStrokes = fitted.dashedArcs.reduce(0) { $0 + $1.strokes.count }
        for arc in fitted.dashedArcs {
            guard let (found, onSolid) = kinds(of: arc.entities) else { continue }
            tally.recoveredArcsOnSolid += 1
            if onSolid == arc.entities.count { tally.recoveredArcsWhollyOnSolid += 1 }
            lines.append(
                "    recovered \(arc.shape.rawValue) on solid: \(arc.strokes[0].id)"
                    + " \(arc.strokes.count) strokes"
                    + String(
                        format: " centre (%.2f, %.2f) radius %.3f sweep %.1f", arc.center.x,
                        arc.center.y, arc.radius, arc.sweepDeg)
                    + " dashes [\(lengths(arc.dashes))]"
                    + String(format: " gap %.3f", arc.gap) + " \(arc.lineType): \(found)")
        }
        tally.recoveredEllipses = fitted.dashedEllipses.count
        tally.recoveredEllipseStrokes = fitted.dashedEllipses.reduce(0) { $0 + $1.strokes.count }
        for ellipse in fitted.dashedEllipses {
            guard let (found, _) = kinds(of: ellipse.entities) else { continue }
            tally.recoveredEllipsesOnSolid += 1
            lines.append(
                "    recovered ellipse on solid: \(ellipse.strokes[0].id)"
                    + " \(ellipse.strokes.count) strokes"
                    + String(
                        format: " centre (%.2f, %.2f) axes %.3f %.3f", ellipse.center.x,
                        ellipse.center.y, ellipse.semiMajor, ellipse.semiMinor)
                    + String(format: " gap %.3f", ellipse.gap) + " \(ellipse.lineType): \(found)")
        }
        tally.shapelessRuns = fitted.dashedStrokes.count
        tally.shapelessStrokes = fitted.dashedStrokes.reduce(0) { $0 + $1.strokes.count }
        for run in fitted.dashedStrokes {
            guard let (found, _) = kinds(of: run.entities) else { continue }
            tally.shapelessOnSolid += 1
            lines.append(
                "    dashes with no shape on solid: \(run.strokes[0].id)"
                    + " \(run.strokes.count) strokes"
                    + String(format: " gap %.3f", run.gap) + " \(run.lineType): \(found)")
        }
        return (tally, lines)
    }

    func lineTypePairsCommand(_ raw: [String], excluded: Set<String>) {
        let (options, parsed) = arcOptions(raw)
        var rest = parsed
        let detail = rest.contains("--detail")
        rest.removeAll { $0 == "--detail" }
        func take(_ flag: String) -> Double? {
            guard let at = rest.firstIndex(of: flag) else { return nil }
            guard at + 1 < rest.count, let value = Double(rest[at + 1]), value.isFinite,
                value >= 0
            else {
                print("\(flag) needs a number that is not negative")
                exit(2)
            }
            rest.removeSubrange(at...(at + 1))
            return value
        }
        let tolerance = take("--bound") ?? 0.2
        let examples = Int(min(take("--examples") ?? 3, 1_000_000))
        guard let path = rest.first, rest.count == 1 else {
            print(
                "usage: pdfprobe line-type-pairs [--detail] [--examples <n>] [--bound <mm>]"
                    + " [--dashes off|marked|merged] <folder>"
            )
            exit(2)
        }
        let folder = URL(fileURLWithPath: path)
        var byProducer: [String: LineTypePairTally] = [:]
        func report(
            _ name: String, _ producer: String,
            _ pair: (tally: LineTypePairTally, examples: [String])
        ) {
            print("\(name)\t\(producer)\t\(pair.tally.line)")
            if detail { for example in pair.examples { print(example) } }
            byProducer[producer, default: LineTypePairTally()].add(pair.tally)
        }

        // Real pairs: `<name>.pdf` beside its DXF or JWW, placed by the comparison's fit.
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var cache = PlacementCache()
        for file in files.sorted() where file.lowercased().hasSuffix(".pdf") {
            guard let paired = pairedReference(folder, String(file.dropLast(4))),
                let document = try? PDF.read(
                    contentsOf: folder.appendingPathComponent(file), maximumPages: 1),
                let page = document.pages.first,
                var reference = try? referenceDrawing(at: paired)
            else { continue }
            if !excluded.isEmpty {
                // Line types are kept in step with the entities by hand: setting the entities
                // clears them.
                let kept = reference.entities.indices.filter {
                    !excluded.contains(PDF.describe(layerOf: reference.entities[$0]))
                }
                let lineTypes = kept.map { reference.lineTypeName(ofEntityAt: $0) }
                reference.entities = kept.map { reference.entities[$0] }
                reference.entityLineTypes = lineTypes
            }
            let key = PlacementCache.key(
                folder: folder, file: file, paired: paired, excluded: excluded)
            guard let placement = cache.placement(key, page: page, reference: reference) else {
                continue
            }
            report(
                file, producerName(document),
                lineTypePair(
                    page, reference: reference, placement: placement, tolerance: tolerance,
                    examples: examples, options: options))
        }
        cache.save()

        // Synthetic pairs: a `manifest.json` beside `drawing.pdf` and `drawing.dxf`, placed by
        // the transform the manifest states.
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        var manifests: [URL] = []
        while let next = walker?.nextObject() as? URL {
            if next.lastPathComponent == "manifest.json" { manifests.append(next) }
        }
        for url in manifests.sorted(by: { $0.path < $1.path }) {
            let pair = url.deletingLastPathComponent()
            guard let manifest = try? PairManifest.read(contentsOf: url),
                let reference = try? DXF.read(
                    contentsOf: pair.appendingPathComponent("drawing.dxf"),
                    options: DXF.ReadOptions(expandBlocks: true)),
                let document = try? PDF.read(
                    contentsOf: pair.appendingPathComponent("drawing.pdf"), maximumPages: 1),
                let page = document.pages.first, page.rotation == 0
            else { continue }
            let points = 25.4 / 72
            let placement = PDF.Placement(
                scale: manifest.producer.pointsPerMillimetre * points, rotationDeg: 0,
                translationX: -page.cropBox.minX * points,
                translationY: -page.cropBox.minY * points)
            report(
                manifest.pair, manifest.producer.id,
                lineTypePair(
                    page, reference: reference, placement: placement, tolerance: tolerance,
                    examples: examples, options: options))
        }

        print("\nper producer")
        var total = LineTypePairTally()
        for (producer, tally) in byProducer.sorted(by: { $0.key < $1.key }) {
            total.add(tally)
            print(
                "  \(producer): pairs \(tally.files), with solid on dashed"
                    + " \(tally.filesSolidOnDashed)\t\(tally.line)")
            for (names, count) in tally.names.sorted(by: { ($0.value, $1.key) > ($1.value, $0.key) }
            )
            .prefix(8) {
                print("      \(names)\t\(count)")
            }
        }
        print(
            "all: pairs \(total.files), with solid on dashed \(total.filesSolidOnDashed)"
                + "\t\(total.line)")
    }
#endif
