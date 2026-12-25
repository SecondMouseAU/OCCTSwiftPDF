// TypedReport+Recall.swift
// pdfprobe
//
// Recall: what became of each length of truth, by producer and by solid.

#if os(macOS)
    import Foundation
    import TypedScoring

    extension TypedReport {
        /// Truth kind, its length, the shares recovered as itself, as its family and missed, and
        /// what the rest arrived as.
        func recallRow(_ kind: TruthKind, _ score: PairScore) -> String {
            let total = score.truthLength(kind)
            let family = score.share(kind) { outcome in
                switch outcome {
                case .recovered(let found): kind.acceptsFamily(of: found)
                case .joined: true
                case .missed: false
                }
            }
            // A joined conic is counted as the same kind above, and named here to say how much.
            let others = (score.recall[kind] ?? [:]).filter { entry in
                if case .recovered(let found) = entry.key {
                    !kind.accepts(found)
                } else {
                    entry.key != .missed
                }
            }.sorted {
                ($0.value, Self.name($1.key)) > ($1.value, Self.name($0.key))
            }.filter { $0.value >= total * 0.001 }
            let named = others.map { "\(Self.name($0.key)) \(pct($0.value, of: total))" }
            return "  \(pad(kind.rawValue, 15)) \(left(String(format: "%.0f", total), 9))"
                + " \(left(pct(score.sameShare(kind), of: 1), 7))"
                + " \(left(pct(family, of: 1), 7))"
                + " \(left(pct(score.missedShare(kind), of: 1), 7))  "
                + named.joined(separator: ", ")
        }

        func printRecall() {
            Swift.print("\n== Recall by producer and truth kind (fittedDrawing, stated bounds)")
            Swift.print(
                "  truth kind      truth mm    same  family  missed  "
                    + "arrived as another kind (joined counts as same)")
            for (name, score, _) in byProducer {
                Swift.print(name)
                for kind in TruthKind.allCases where score.truthLength(kind) > 0 {
                    Swift.print(recallRow(kind, score))
                }
            }
            Swift.print("all producers")
            let all = Self.sum(byProducer.map(\.score))
            for kind in TruthKind.allCases where all.truthLength(kind) > 0 {
                Swift.print(recallRow(kind, all))
            }
        }

        /// The same for `drawing()`: whether the geometry is in the PDF at all, and as what.
        func printUnrecovered() {
            Swift.print("\n== drawing(), unrecovered: share of truth length with nothing on it")
            Swift.print(
                "  producer        "
                    + TruthKind.allCases.map { left($0.rawValue, 15) }.joined())
            for (name, _, pairs) in byProducer {
                let score = Self.sum(pairs.map(\.unrecovered))
                Swift.print(
                    "  \(pad(name, 15)) "
                        + TruthKind.allCases.map { kind in
                            left(
                                score.truthLength(kind) > 0
                                    ? pct(score.missedShare(kind), of: 1) : "-", 15)
                        }.joined())
            }
        }

        /// By solid, the producers that draw curves as curves apart from those that draw chords.
        func printSolids() {
            Swift.print("\n== Recall as the same kind, by solid (share of truth length; missed)")
            let solids = Set(scored.map(\.solid)).sorted()
            let groups: [(String, (TypedPairResult) -> Bool)] = [
                ("Bezier producers", { !$0.producer.hasPrefix("occtswift") }),
                ("chord producers (occtswift)", { $0.producer.hasPrefix("occtswift") }),
            ]
            for (title, test) in groups {
                Swift.print("\(title)")
                Swift.print(
                    "  \(pad("solid", 50))"
                        + TruthKind.allCases.map { left($0.rawValue, 16) }.joined())
                for solid in solids {
                    let score = Self.sum(
                        scored.filter { $0.solid == solid && test($0) }.map { $0.scores[0] })
                    Swift.print(
                        "  \(pad(solid, 50))"
                            + TruthKind.allCases.map { kind in
                                guard score.truthLength(kind) > 0 else { return left("-", 16) }
                                return left(
                                    "\(pct(score.sameShare(kind), of: 1))"
                                        + "/\(pct(score.missedShare(kind), of: 1))", 16)
                            }.joined())
                }
            }
        }
    }
#endif
