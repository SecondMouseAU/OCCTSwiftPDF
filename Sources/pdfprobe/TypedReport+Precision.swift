// TypedReport+Precision.swift
// pdfprobe
//
// Precision, the parameters of matched conics, how far splines stray, corners and entity counts.

#if os(macOS)
    import Foundation
    import TypedScoring

    extension TypedReport {
        func printPrecision() {
            Swift.print(
                "\n== Precision by producer and recovered kind (length on furniture is not scored)")
            Swift.print(
                "  recovered       scored mm   right  other kind  nothing(view)  nothing(outside)"
                    + "  furniture mm  on truth of another kind")
            for (name, score, _) in byProducer {
                Swift.print(name)
                for kind in CurveKind.allCases where score.precision[kind] != nil {
                    Swift.print(precisionRow(kind, score))
                }
            }
        }

        private func precisionRow(_ kind: CurveKind, _ score: PairScore) -> String {
            let landings = score.precision[kind] ?? [:]
            let total = score.scoredLength(kind)
            let wrong = landings.filter { if case .wrong = $0.key { true } else { false } }
            let named = wrong.sorted {
                ($0.value, Self.name($1.key)) > ($1.value, Self.name($0.key))
            }.filter { $0.value >= total * 0.001 }
                .map { "\(Self.name($0.key)) \(pct($0.value, of: total))" }
            return "  \(pad(kind.rawValue, 15)) \(left(String(format: "%.0f", total), 9))"
                + " \(left(pct(landings[.right] ?? 0, of: total), 7))"
                + " \(left(pct(wrong.values.sumInOrder(), of: total), 11))"
                + " \(left(pct(landings[.nothingInView] ?? 0, of: total), 14))"
                + " \(left(pct(landings[.nothingOutside] ?? 0, of: total), 17))"
                + " \(left(String(format: "%.0f", landings[.furniture] ?? 0), 13))  "
                + named.joined(separator: ", ")
        }

        func printParameters() {
            Swift.print(
                "\n== Parameters of recovered conics against the truth they lie on "
                    + "(mm, degrees; p50 / p95 / max)")
            for (name, score, _) in byProducer {
                Swift.print(name)
                for kind in [CurveKind.circle, .arc, .ellipse, .ellipseArc] {
                    let errors = score.conics.filter { $0.kind == kind }
                    guard !errors.isEmpty else { continue }
                    func spread(_ values: [Double]) -> String {
                        values.isEmpty
                            ? "-"
                            : "\(mm(quantile(values, 0.5)))/\(mm(quantile(values, 0.95)))/"
                                + mm(values.max() ?? 0)
                    }
                    var line =
                        "  \(pad(kind.rawValue, 12)) n \(left(String(errors.count), 5))"
                        + "  centre \(spread(errors.map(\.center)))"
                        + "  radius/major \(spread(errors.map(\.major)))"
                    if kind.family == .elliptic {
                        line += "  minor \(spread(errors.map(\.minor)))"
                        line += "  axis deg \(spread(errors.compactMap(\.rotationDeg)))"
                    }
                    Swift.print(line)
                }
            }
        }

        func printSplinesAndCorners() {
            Swift.print(
                "\n== Splines: farthest point from the other drawing (mm; p50 / p95 / max)")
            for (name, score, pairs) in byProducer {
                let tolerance = pairs.first?.tolerance ?? 0
                let onSpline = score.splines.filter(\.onSpline).map(\.maxDistance)
                let strays = score.splines.filter { $0.maxDistance > tolerance }
                let truth = score.truthSplines.map(\.maxDistance)
                Swift.print(
                    "  \(pad(name, 15)) recovered splines on truth splines n \(onSpline.count): "
                        + "\(mm(quantile(onSpline, 0.5)))/\(mm(quantile(onSpline, 0.95)))/"
                        + "\(mm(onSpline.max() ?? 0)); recovered splines and beziers on the views "
                        + "straying over the tolerance \(strays.count) of \(score.splines.count), "
                        + String(format: "%.0f mm long; ", strays.reduce(0) { $0 + $1.length })
                        + "truth splines n \(truth.count): "
                        + "\(mm(quantile(truth, 0.5)))/\(mm(quantile(truth, 0.95)))/"
                        + "\(mm(truth.max() ?? 0)), over the tolerance "
                        + "\(truth.filter { $0 > tolerance }.count)")
            }
            Swift.print("\n== Corners of the truth with no recovered curve within the tolerance")
            for (name, score, _) in byProducer {
                Swift.print(
                    "  \(pad(name, 15)) corners \(score.corners), not passed through "
                        + "\(score.cornerMisses.count)"
                        + (score.cornerMisses.isEmpty
                            ? ""
                            : "; distance p50 \(mm(quantile(score.cornerMisses, 0.5))), max "
                                + mm(score.cornerMisses.max() ?? 0)))
            }
        }

        func printCounts() {
            Swift.print(
                "\n== Entities on the views: truth (by truth kind) and recovered (by recovered kind)"
            )
            for (name, score, _) in byProducer {
                let truth = TruthKind.allCases.compactMap { kind in
                    score.truthCount[kind].map { "\(kind.rawValue) \($0)" }
                }
                let found = CurveKind.allCases.compactMap { kind in
                    score.recoveredCount[kind].map { "\(kind.rawValue) \($0)" }
                }
                Swift.print(
                    "  \(pad(name, 15)) truth: \(truth.joined(separator: ", "))\n"
                        + "  \(pad("", 15)) found: \(found.joined(separator: ", "))")
            }
        }
    }
#endif
