// TypedReport.swift
// pdfprobe
//
// The tables of `pdfprobe typed`: the run and how far each producer's paths are from the truth.
// The rest of the tables are in the extensions beside this file.

#if os(macOS)
    import Foundation
    import TypedScoring

    struct TypedReport {
        var results: [TypedPairResult]
        var seconds: Double
        /// The pairs that were read, and their scores summed by producer at the stated bounds.
        let scored: [TypedPairResult]
        let byProducer: [(name: String, score: PairScore, pairs: [TypedPairResult])]

        static let producerOrder = [
            "occtswift-0.1", "occtswift-0.01", "coregraphics", "cairo", "inkscape", "libreoffice",
        ]

        init(results: [TypedPairResult], seconds: Double) {
            self.results = results
            self.seconds = seconds
            let read = results.filter { $0.error == nil && !$0.scores.isEmpty }
            scored = read
            let order = Self.producerOrder
            let grouped = Dictionary(grouping: read, by: \.producer)
            byProducer = grouped.keys.sorted {
                (order.firstIndex(of: $0) ?? order.count, $0)
                    < (order.firstIndex(of: $1) ?? order.count, $1)
            }.map { name in
                let pairs = grouped[name] ?? []
                return (name, Self.sum(pairs.map { $0.scores[0] }), pairs)
            }
        }

        static func sum(_ scores: [PairScore]) -> PairScore {
            var total = PairScore()
            for score in scores { total.add(score) }
            return total
        }

        static func name(_ outcome: RecallOutcome) -> String {
            switch outcome {
            case .recovered(let kind): kind.rawValue
            case .joined(let kind): "joined \(kind.rawValue)"
            case .missed: "missed"
            }
        }

        static func name(_ landing: Landing) -> String {
            switch landing {
            case .right: "right"
            case .wrong(let kind): "on \(kind.rawValue)"
            case .furniture: "furniture"
            case .nothingInView: "nothing in a view"
            case .nothingOutside: "nothing outside the views"
            }
        }

        static func name(_ support: Support) -> String {
            switch support {
            case .truth(let kind): "truth \(kind.rawValue)"
            case .furniture(let layer): "furniture \(layer)"
            case .nothing: "nothing"
            case .mixed: "mixed"
            }
        }

        func pad(_ text: String, _ width: Int) -> String {
            text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
        }

        func left(_ text: String, _ width: Int) -> String {
            text.count >= width ? text : String(repeating: " ", count: width - text.count) + text
        }

        func pct(_ part: Double, of total: Double) -> String {
            total > 0 ? String(format: "%.1f%%", 100 * part / total) : "-"
        }

        func mm(_ value: Double) -> String { value.isFinite ? String(format: "%.4f", value) : "-" }

        func quantile(_ values: [Double], _ share: Double) -> Double {
            let sorted = values.sorted()
            guard !sorted.isEmpty else { return .nan }
            return sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))]
        }

        func print() {
            printRun()
            printDeviations()
            printRecall()
            printUnrecovered()
            printPrecision()
            printParameters()
            printSplinesAndCorners()
            printCounts()
            printSolids()
            printFits()
            printSensitivity()
            printFailures()
        }

        func printRun() {
            let failed = results.filter { $0.error != nil }
            Swift.print(
                "pairs: \(results.count), scored \(scored.count), failed \(failed.count)")
            for result in failed { Swift.print("  \(result.pair): \(result.error ?? "")") }
            for (name, _, pairs) in byProducer {
                Swift.print("  \(pad(name, 15)) pairs \(left(String(pairs.count), 3))")
            }
            printTimes()
        }

        /// The times of the run, to standard error: they differ from one run to the next, and
        /// the report on standard output is to be the same bytes for the same input.
        func printTimes() {
            var lines = [
                String(format: "%.0f s wall", seconds)
                    + String(
                        format: ", %.0f s summed over pairs", results.reduce(0) { $0 + $1.seconds })
            ]
            for (name, _, pairs) in byProducer {
                let slow = pairs.max { $0.seconds < $1.seconds }
                lines.append(
                    "\(pad(name, 15)) slowest "
                        + String(format: "%.1f s ", slow?.seconds ?? 0) + (slow?.pair ?? ""))
            }
            let text = lines.map { "pdfprobe: \($0)\n" }.joined()
            FileHandle.standardError.write(Data(text.utf8))
        }

        func printDeviations() {
            Swift.print(
                "\n== PDF paths against the DXF (mm on the sheet; p50 / p99 / p99.9 / max, by length)"
            )
            Swift.print(
                "producer        tolerance | paths to truth               stray mm | "
                    + "view truth to paths          stray mm")
            for (name, _, pairs) in byProducer {
                var to = DeviationHistogram()
                var from = DeviationHistogram()
                for pair in pairs {
                    to.add(pair.toTruth)
                    from.add(pair.fromTruth)
                }
                func row(_ h: DeviationHistogram) -> String {
                    [h.percentile(0.5), h.percentile(0.99), h.percentile(0.999), h.maximum]
                        .map { left(String(format: "%.4f", $0), 7) }.joined(separator: " ")
                }
                Swift.print(
                    "\(pad(name, 15)) \(left(String(format: "%.3f", pairs.first?.tolerance ?? 0), 9))"
                        + " | \(row(to)) \(left(String(format: "%.1f", pairs.reduce(0) { $0 + $1.strayPaths }), 8))"
                        + " | \(row(from)) \(left(String(format: "%.1f", pairs.reduce(0) { $0 + $1.strayTruth }), 8))"
                )
            }
        }
    }
#endif
