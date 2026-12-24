// LineTypeCensus.swift
// pdfprobe
//
// `pdfprobe line-types`: the line types of each PDF's drawing, by producer, and how much of what
// is stroked solid looks like dashes drawn stroke by stroke.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF

    /// What the census counts in one file, or in the files of one producer.
    struct LineTypeTally {
        var files = 0
        /// The files with an entity of a dashed line type, and those with a run of solid dashes.
        var filesDashed = 0
        var filesWithRuns = 0
        var entities = 0
        var dashedEntities = 0
        /// The stroked length, the part with a dashed line type and the part in runs of solid
        /// dashes, in millimetres on the paper.
        var length = 0.0
        var dashedLength = 0.0
        var runs = 0
        var runLength = 0.0
        /// The entities of each dashed line type.
        var names: [String: Int] = [:]
        /// The dashed strokes with a length within a millionth of a micrometre of a half
        /// micrometre, which the rounding of a name could take either way.
        var onAHalf = 0
        /// The dash arrays of those strokes, in page units.
        var halves: Set<String> = []

        mutating func add(_ other: LineTypeTally) {
            files += other.files
            filesDashed += other.filesDashed
            filesWithRuns += other.filesWithRuns
            entities += other.entities
            dashedEntities += other.dashedEntities
            length += other.length
            dashedLength += other.dashedLength
            runs += other.runs
            runLength += other.runLength
            names.merge(other.names, uniquingKeysWith: +)
            onAHalf += other.onAHalf
            halves.formUnion(other.halves)
        }

        var line: String {
            "entities \(entities)\tdashed \(dashedEntities)"
                + String(
                    format: "\tlength %.0f mm\tdashed %.0f mm (%.2f%%)", length, dashedLength,
                    100 * dashedLength / max(length, 1e-9))
                + "\tsolid dash runs \(runs)"
                + String(
                    format: " (%.0f mm, %.2f%%)", runLength, 100 * runLength / max(length, 1e-9))
        }
    }

    /// The tally of one PDF: every page's `drawing()`, the unrecovered read, so that a line is
    /// still the line the writer drew.
    func lineTypeTally(_ url: URL) -> (producer: String, tally: LineTypeTally)? {
        guard let document = try? PDF.read(contentsOf: url) else { return nil }
        var tally = LineTypeTally()
        tally.files = 1
        for page in document.pages {
            let drawing = page.drawing()
            let lengths = PDF.strokeLengths(of: drawing)
            for (index, length) in lengths.enumerated() where length > 0 && length.isFinite {
                tally.entities += 1
                tally.length += length
                let name = drawing.effectiveLineType(ofEntityAt: index)
                if name != PDF.continuousLineType {
                    tally.dashedEntities += 1
                    tally.dashedLength += length
                    tally.names[name, default: 0] += 1
                }
            }
            for path in page.paths where path.paint != .fill && !path.dash.isEmpty {
                let onHalf = path.dash.contains { length in
                    let steps = length * 25.4 / 72 * 1000
                    return steps.isFinite && abs(steps - steps.rounded(.down) - 0.5) < 1e-6
                }
                if onHalf {
                    tally.onAHalf += 1
                    tally.halves.insert(path.dash.map { String($0) }.joined(separator: " "))
                }
            }
            let runs = DashRuns(drawing)
            tally.runs += runs.count
            tally.runLength += runs.length
        }
        tally.filesDashed = tally.dashedEntities > 0 ? 1 : 0
        tally.filesWithRuns = tally.runs > 0 ? 1 : 0
        return (producerName(document), tally)
    }

    func lineTypesCommand(_ raw: [String]) {
        var byProducer: [String: LineTypeTally] = [:]
        var total = LineTypeTally()
        for url in pdfs(in: raw) {
            guard let (producer, tally) = lineTypeTally(url) else {
                print("\(url.lastPathComponent)\tcannot open")
                continue
            }
            let names = tally.names.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(6)
                .map { "\($0.key) \($0.value)" }.joined(separator: ", ")
            print("\(url.lastPathComponent)\t\(producer)\t\(tally.line)\t\(names)")
            for dash in tally.halves.sorted() {
                print("    a length on a half micrometre: [\(dash)]")
            }
            byProducer[producer, default: LineTypeTally()].add(tally)
            total.add(tally)
        }
        print("\nper producer")
        for (producer, tally) in byProducer.sorted(by: { $0.key < $1.key }) {
            print(
                "  \(producer): files \(tally.files), with a dashed line type \(tally.filesDashed),"
                    + " with solid dash runs \(tally.filesWithRuns)\t\(tally.line)")
        }
        print(
            "all: files \(total.files), with a dashed line type \(total.filesDashed),"
                + " with solid dash runs \(total.filesWithRuns)\t\(total.line)")
        let names = total.names.sorted { ($0.value, $1.key) > ($1.value, $0.key) }
        print("dashed line types: \(names.count)")
        print("dashed strokes with a length on a half micrometre: \(total.onAHalf)")
        for (name, count) in names { print("  \(name)\t\(count)") }
    }
#endif
