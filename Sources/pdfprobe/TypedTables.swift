// TypedTables.swift
// pdfprobe
//
// The rows behind `pdfprobe typed`'s tables, as tab-separated files: one for each truth entity and
// outcome, one for each recovered circle, arc and ellipse, and one for each conic's errors.

#if os(macOS)
    import Foundation
    import TypedScoring

    enum TypedTables {
        static func write(_ results: [TypedPairResult], to folder: URL) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var truth = ["pair\tproducer\thandle\tview\tlayer\tkind\tlength\toutcome\tcovered"]
            var fits = [
                "pair\tproducer\tentity\tkind\tsupport\tlength\tradius\tsweep\tx\ty\tarcPairsUnmatched"
            ]
            var conics = [
                "pair\tproducer\tentity\tkind\ttruthKind\tcentre\tmajor\tminor\taxisDeg"
            ]
            for result in results {
                guard let score = result.scores.first else { continue }
                for error in score.conics {
                    conics.append(
                        "\(result.pair)\t\(result.producer)\t\(error.entity)\t\(error.kind.rawValue)"
                            + "\t\(error.truthKind.rawValue)\t\(error.center)\t\(error.major)"
                            + "\t\(error.minor)\t\(error.rotationDeg ?? -1)")
                }
                for record in score.records {
                    for (outcome, length) in record.outcomes.sorted(by: {
                        ($0.value, TypedReport.name($1.key)) > ($1.value, TypedReport.name($0.key))
                    }) {
                        truth.append(
                            "\(result.pair)\t\(result.producer)\t\(record.handle)\t\(record.view)"
                                + "\t\(record.layer)\t\(record.kind.rawValue)\t\(record.length)"
                                + "\t\(TypedReport.name(outcome))\t\(length)")
                    }
                }
                for fit in score.fits {
                    fits.append(
                        "\(result.pair)\t\(result.producer)\t\(fit.entity)\t\(fit.kind.rawValue)"
                            + "\t\(TypedReport.name(fit.support))\t\(fit.length)\t\(fit.radius)"
                            + "\t\(fit.sweepDeg)\t\(fit.center.x)\t\(fit.center.y)"
                            + "\t\(result.unmatchedArcs.contains(fit.entity))")
                }
            }
            try truth.joined(separator: "\n").write(
                to: folder.appendingPathComponent("truth.tsv"), atomically: true, encoding: .utf8)
            try fits.joined(separator: "\n").write(
                to: folder.appendingPathComponent("fits.tsv"), atomically: true, encoding: .utf8)
            try conics.joined(separator: "\n").write(
                to: folder.appendingPathComponent("conics.tsv"), atomically: true, encoding: .utf8)
        }
    }
#endif
