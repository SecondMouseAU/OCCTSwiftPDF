// SmoothCensus.swift
// pdfprobe
//
// `pdfprobe smooth-census`: each run of chords that `fittedDrawing()` made one spline, with what
// the paired reference draws along it: a circle or arc, a spline, or lines and polylines, and
// whether the reference's segments along it turn by a corner (a vertex that turns by over 25
// degrees and over three times the median turn of the three vertices either side) inside the run.
// A spline over such a corner is false smoothing.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF

    /// The reference's polylines on the paper, each as its vertices.
    func placedReferencePolylines(
        _ reference: DXF.Drawing, _ placement: PDF.Placement
    ) -> [[(x: Double, y: Double)]] {
        let c = cos(placement.rotationDeg * .pi / 180) * placement.scale
        let s = sin(placement.rotationDeg * .pi / 180) * placement.scale
        var out: [[(x: Double, y: Double)]] = []
        for entity in reference.entities {
            guard case .polyline(let vertices, _, _, _) = entity else { continue }
            out.append(
                vertices.map {
                    (
                        c * $0.point.x - s * $0.point.y + placement.translationX,
                        s * $0.point.x + c * $0.point.y + placement.translationY
                    )
                })
        }
        return out
    }

    func smoothCensus(_ folder: URL, excluded: Set<String>, options: PDF.ArcFitting) {
        var cache = PlacementCache()
        defer { cache.save() }
        print(
            "file\tproducer\tchords\tcontrolPoints\tmaxError\tlength\tonCircle\tonLine\tonSpline"
                + "\tcornersOver25\treferenceSegments")
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files.sorted() where file.lowercased().hasSuffix(".pdf") {
            let stem = String(file.dropLast(4))
            guard let paired = pairedReference(folder, stem),
                let document = try? PDF.read(
                    contentsOf: folder.appendingPathComponent(file), maximumPages: 1),
                let page = document.pages.first,
                var reference = try? referenceDrawing(at: paired)
            else { continue }
            if !excluded.isEmpty {
                reference.entities.removeAll { excluded.contains(PDF.describe(layerOf: $0)) }
            }
            let key = PlacementCache.key(
                folder: folder, file: file, paired: paired, excluded: excluded)
            guard let placement = cache.placement(key, page: page, reference: reference) else {
                continue
            }
            let result = page.fittedDrawing(options)
            let smoothed = result.chains.filter { $0.input == .lines }
            if smoothed.isEmpty { continue }
            let curves = placedReferenceCurves(reference, placement)
            let polylines = placedReferencePolylines(reference, placement)
            for chain in smoothed {
                guard case .spline(let spline) = result.drawing.entities[chain.entityIndex]
                else { continue }
                let samples = spline.flattened(tolerance: 0.01)
                var onCircle = 0
                var onLine = 0
                var onSpline = 0
                var length = 0.0
                for (a, b) in zip(samples, samples.dropFirst()) {
                    length += hypot(b.x - a.x, b.y - a.y)
                }
                let count = 48
                for step in 0..<count {
                    let target = length * (Double(step) + 0.5) / Double(count)
                    var walked = 0.0
                    var q = (x: samples[0].x, y: samples[0].y)
                    for (a, b) in zip(samples, samples.dropFirst()) {
                        let d = hypot(b.x - a.x, b.y - a.y)
                        if walked + d >= target, d > 0 {
                            let t = (target - walked) / d
                            q = (a.x + t * (b.x - a.x), a.y + t * (b.y - a.y))
                            break
                        }
                        walked += d
                    }
                    if curves.circles.contains(where: {
                        abs(hypot(q.x - $0.x, q.y - $0.y) - $0.r) < 0.08
                    }) {
                        onCircle += 1
                    }
                    if curves.segments.contains(where: { $0.distance(to: q) < 0.08 }) {
                        onLine += 1
                    }
                    if curves.polygons.contains(where: { $0.distance(to: q) < 0.08 }) {
                        onSpline += 1
                    }
                }
                // Corners: the reference's segments that lie along the run (both ends within
                // 0.06 mm of it), joined end to end where they share a point, are walked; a
                // corner is a vertex that turns by over 25 degrees and by over three times the
                // median turn of the three vertices either side (a coarse polygon of a curve turns
                // by the same at each vertex and has none).
                let along = Array(zip(samples, samples.dropFirst())).map {
                    PlacedSegment(a: (x: $0.x, y: $0.y), b: (x: $1.x, y: $1.y))
                }
                func nearRun(_ p: (x: Double, y: Double)) -> Bool {
                    along.contains { $0.distance(to: p) < 0.06 }
                }
                let lying = curves.segments.filter { nearRun($0.a) && nearRun($0.b) }
                var byPoint: [String: [Int]] = [:]
                func key(_ p: (x: Double, y: Double)) -> String {
                    "\(Int((p.x * 200).rounded()))/\(Int((p.y * 200).rounded()))"
                }
                for (index, segment) in lying.enumerated() {
                    byPoint[key(segment.a), default: []].append(index)
                    byPoint[key(segment.b), default: []].append(index)
                }
                var corners = 0
                var used = Set<Int>()
                for start in lying.indices where !used.contains(start) {
                    // Walk both ways from `start` to collect a chain of points.
                    var chain: [(x: Double, y: Double)] = [lying[start].a, lying[start].b]
                    used.insert(start)
                    for direction in 0..<2 {
                        while true {
                            let tip = direction == 0 ? chain[chain.count - 1] : chain[0]
                            guard
                                let next = byPoint[key(tip)]?.first(where: { !used.contains($0) })
                            else { break }
                            used.insert(next)
                            let segment = lying[next]
                            let far = key(segment.a) == key(tip) ? segment.b : segment.a
                            if direction == 0 {
                                chain.append(far)
                            } else {
                                chain.insert(far, at: 0)
                            }
                        }
                    }
                    guard chain.count >= 9 else { continue }
                    func turn(at index: Int) -> Double {
                        let before = atan2(
                            chain[index].y - chain[index - 1].y, chain[index].x - chain[index - 1].x
                        )
                        let after = atan2(
                            chain[index + 1].y - chain[index].y, chain[index + 1].x - chain[index].x
                        )
                        var angle = abs(after - before)
                        if angle > .pi { angle = 2 * .pi - angle }
                        return angle
                    }
                    for index in 4..<(chain.count - 4) {
                        let here = turn(at: index)
                        guard here > 25 * .pi / 180 else { continue }
                        let around = ((index - 3)...(index + 3)).filter { $0 != index }.map(turn)
                            .sorted()
                        if here > 3 * around[around.count / 2] { corners += 1 }
                    }
                }
                let vertices = lying.count
                print(
                    "\(file)\t\(producerName(document))\t\(chain.curves)\t\(chain.controlPoints)"
                        + String(
                            format: "\t%.4f\t%.2f\t%.2f\t%.2f\t%.2f", chain.maxError, length,
                            Double(onCircle) / Double(count), Double(onLine) / Double(count),
                            Double(onSpline) / Double(count)) + "\t\(corners)\t\(vertices)")
            }
        }
    }
#endif
