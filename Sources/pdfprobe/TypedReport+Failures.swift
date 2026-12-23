// TypedReport+Failures.swift
// pdfprobe
//
// What the recovered circles, arcs and ellipses lie on, how the headline figures move with the
// bounds, and the largest failures with a pair that shows each.

#if os(macOS)
    import Foundation
    import TypedScoring

    extension TypedReport {
        func printFits() {
            Swift.print(
                "\n== What each recovered circle, arc and ellipse mostly lies on "
                    + "(arc-pairs: fits it counts unmatched)")
            for (name, _, pairs) in byProducer {
                struct Row {
                    var count = 0
                    var length = 0.0
                    var unmatched = 0
                    var radii: [Double] = []
                    var sweeps: [Double] = []
                }
                var rows: [String: Row] = [:]
                var unmatched = 0
                for pair in pairs {
                    unmatched += pair.unmatchedArcs.count
                    for fit in pair.scores[0].fits {
                        let key = "\(pad(fit.kind.rawValue, 12)) \(Self.name(fit.support))"
                        var row = rows[key] ?? Row()
                        row.count += 1
                        row.length += fit.length
                        if pair.unmatchedArcs.contains(fit.entity) { row.unmatched += 1 }
                        row.radii.append(fit.radius)
                        row.sweeps.append(fit.sweepDeg)
                        rows[key] = row
                    }
                }
                Swift.print("\(name)  (arc-pairs unmatched: \(unmatched))")
                let ordered = rows.sorted {
                    ($1.value.count, $0.key) < ($0.value.count, $1.key)
                }
                for (key, row) in ordered {
                    Swift.print(
                        "  \(pad(key, 36)) n \(left(String(row.count), 6))"
                            + "  mm \(left(String(format: "%.0f", row.length), 8))"
                            + "  arc-pairs unmatched \(left(String(row.unmatched), 5))"
                            + String(
                                format: "  median radius %.2f mm, sweep %.0f deg",
                                quantile(row.radii, 0.5), quantile(row.sweeps, 0.5)))
                }
            }
        }

        func printSensitivity() {
            let settings = TypedSetting.all
            guard scored.contains(where: { $0.scores.count == settings.count }) else { return }
            Swift.print(
                "\n== Sensitivity: same kind / missed (share of truth length) "
                    + "/ false (share of recovered)")
            Swift.print(
                "  \(pad("setting", 17))"
                    + byProducer.map { left($0.name, 21) }.joined())
            for (index, setting) in settings.enumerated() {
                let cells = byProducer.map { entry in
                    let score = Self.sum(entry.pairs.map { $0.scores[index] })
                    var same = 0.0
                    var missed = 0.0
                    var total = 0.0
                    for kind in TruthKind.allCases {
                        let length = score.truthLength(kind)
                        total += length
                        same += score.sameShare(kind) * length
                        missed += score.missedShare(kind) * length
                    }
                    let found = CurveKind.allCases.reduce(0) { $0 + score.scoredLength($1) }
                    let wrong = CurveKind.allCases.reduce(0) { $0 + score.falseLength($1) }
                    return left(
                        "\(pct(same, of: total))/\(pct(missed, of: total))/\(pct(wrong, of: found))",
                        21)
                }
                Swift.print("  \(pad(setting.label, 17))" + cells.joined())
            }
            Swift.print("  same kind by truth kind, all producers")
            Swift.print(
                "  \(pad("setting", 17))"
                    + TruthKind.allCases.map { left($0.rawValue, 16) }.joined())
            for (index, setting) in settings.enumerated() {
                let score = Self.sum(
                    scored.compactMap { $0.scores.count > index ? $0.scores[index] : nil })
                Swift.print(
                    "  \(pad(setting.label, 17))"
                        + TruthKind.allCases.map {
                            left(
                                pct(
                                    score.sameShare($0),
                                    of: score.truthLength($0) > 0 ? 1 : 0), 16)
                        }
                        .joined())
            }
        }

        /// The length of one kind of failure and the pair that has the most of it.
        private struct Failure {
            var total = 0.0
            var byProducer: [String: Double] = [:]
            var byPair: [String: Double] = [:]

            mutating func add(_ length: Double, _ result: TypedPairResult) {
                total += length
                byProducer[result.producer, default: 0] += length
                byPair[result.pair, default: 0] += length
            }

            var worst: (key: String, value: Double)? {
                byPair.max {
                    $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value
                }
            }
        }

        private func printFailureTable(_ failures: [String: Failure], limit: Int) {
            let ordered = failures.sorted {
                ($1.value.total, $0.key) < ($0.value.total, $1.key)
            }
            for (key, failure) in ordered.prefix(limit) {
                let split = failure.byProducer
                    .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
                    .map { "\($0.key) \(String(format: "%.0f", $0.value))" }
                let worst = failure.worst
                Swift.print(
                    "  \(pad(key, 42)) \(left(String(format: "%.0f", failure.total), 7)) mm  e.g. "
                        + "\(worst?.key ?? "-") (\(String(format: "%.0f", worst?.value ?? 0)) mm)\n"
                        + "  \(pad("", 42)) \(split.joined(separator: ", "))")
            }
        }

        func printFailures() {
            var recall: [String: Failure] = [:]
            var precision: [String: Failure] = [:]
            for result in scored {
                let score = result.scores[0]
                for (kind, outcomes) in score.recall {
                    for (outcome, length) in outcomes {
                        if kind.isRead(by: outcome) { continue }
                        recall[
                            "truth \(kind.rawValue) -> \(Self.name(outcome))", default: Failure()
                        ].add(length, result)
                    }
                }
                for (kind, landings) in score.precision {
                    for (landing, length) in landings
                    where landing != .right && landing != .furniture {
                        precision["\(kind.rawValue) \(Self.name(landing))", default: Failure()]
                            .add(length, result)
                    }
                }
            }
            Swift.print("\n== Largest recall failures (truth length, all producers)")
            printFailureTable(recall, limit: 25)
            Swift.print("\n== Largest false readings (recovered length, all producers)")
            printFailureTable(precision, limit: 25)
        }
    }
#endif
