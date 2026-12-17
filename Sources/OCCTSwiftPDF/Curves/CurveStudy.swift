// CurveStudy.swift
// OCCTSwiftPDF
//
// Spike tooling: how far a circle can be told from a curve that is not one, at the noise the
// writers' coordinate grids give. Arcs of ellipses of known shape are drawn the way a writer draws
// them (Bezier curves, or short chords), their points are rounded to a grid, and the fit and the
// test of `CircleTest` are run over many placements.

import Foundation

extension PDF {
    public enum CurveStudy {
        /// A small deterministic generator, so a study repeats.
        struct Generator: RandomNumberGenerator {
            var state: UInt64
            mutating func next() -> UInt64 {
                state &+= 0x9E37_79B9_7F4A_7C15
                var z = state
                z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
                z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
                return z ^ (z >> 31)
            }
        }

        /// How the arc is drawn.
        public enum Drawn: String, Sendable, CaseIterable {
            /// Cubic Bezier curves, none sweeping more than 90 degrees of the ellipse's parameter.
            case curves
            /// Straight chords, one for each 6 degrees of the parameter.
            case chords
        }

        /// One cell of the study: many placements of one shape, drawn one way, on one grid.
        public struct Cell: Sendable {
            public var drawn: Drawn
            /// The coordinate grid, in millimetres (0 for none).
            public var grid: Double
            /// The semi-major axis, in millimetres.
            public var radius: Double
            /// The minor axis over the major.
            public var aspect: Double
            /// The sweep of the ellipse's parameter, in degrees.
            public var sweepDeg: Double
            public var trials: Int
            /// The trials the fit and the test ran on.
            public var tested: Int
            /// The median fraction the curvature varies by, as the test reads it.
            public var medianVariation: Double
            public var medianChiSquare: Double
            /// The fraction whose cubic and quartic terms are not significant at the 1 per cent
            /// point (chi square under 9.21).
            public var insignificant: Double
            /// The fraction the variation test takes for a circle: not significant, or the
            /// variation under 5 per cent.
            public var accepted: Double
            /// The median standard error of the radius over the radius.
            public var medianRadiusSigma: Double
            public var medianControlPoints: Double
            public var medianSplineError: Double
            /// The fraction the existing recovery (`ArcRecovery`, floors lowered to 10 degrees)
            /// takes whole for one arc.
            public var legacyAccepted: Double
            /// The median largest distance of a point from the circle, over the trials the test
            /// accepted, in millimetres.
            public var medianAcceptedDeviation: Double
            /// The median of the fitted radius's error over the test's sigma, in absolute value.
            ///
            /// The sigma is from all the points sampled. A sigma that is right gives about 0.67
            /// here and 1.64 at the 90th percentile. Read for a circle (aspect 1) only.
            public var medianRadiusZ: Double
            public var p90RadiusZ: Double
            /// The same over the sigma the vertices alone give, which is what an arc's
            /// ``PDF/ArcFit/radiusSigma`` counts.
            public var medianVertexRadiusZ: Double
            public var p90VertexRadiusZ: Double
        }

        /// The study over the shapes and grids given.
        public static func run(
            drawn: [Drawn] = Drawn.allCases, grids: [Double] = [0, 0.0212, 0.0353],
            radii: [Double] = [5, 20, 80], aspects: [Double] = [1, 0.95, 0.9, 0.8, 0.6],
            sweepsDeg: [Double] = [20, 30, 45, 90, 180, 300], trials: Int = 48, seed: UInt64 = 7
        ) -> [Cell] {
            var cells: [Cell] = []
            var generator = Generator(state: seed)
            for way in drawn {
                for grid in grids {
                    for radius in radii {
                        for aspect in aspects {
                            for sweep in sweepsDeg {
                                cells.append(
                                    cell(
                                        way, grid: grid, radius: radius, aspect: aspect,
                                        sweepDeg: sweep, trials: trials, using: &generator))
                            }
                        }
                    }
                }
            }
            return cells
        }

        private static func median(_ values: [Double]) -> Double { percentile(values, 0.5) }

        private static func percentile(_ values: [Double], _ p: Double) -> Double {
            guard !values.isEmpty else { return .nan }
            let sorted = values.sorted()
            return sorted[min(sorted.count - 1, Int(p * Double(sorted.count)))]
        }

        private static func cell(
            _ way: Drawn, grid: Double, radius: Double, aspect: Double, sweepDeg: Double,
            trials: Int, using generator: inout Generator
        ) -> Cell {
            // Noise of a coordinate rounded to the grid; an exact writer still has a little.
            let sigma = grid > 0 ? grid / 12.0.squareRoot() : 0.0005
            let tolerance = max(4 * sigma, 0.002)
            var variations: [Double] = []
            var chis: [Double] = []
            var radiusSigmas: [Double] = []
            var controls: [Double] = []
            var splineErrors: [Double] = []
            var insignificant = 0
            var accepted = 0
            var legacyHits = 0
            var deviations: [Double] = []
            var zs: [Double] = []
            var vertexZs: [Double] = []
            let legacy = PDF.ArcFitting(
                minimumSweepDeg: 10, minimumCurveSweepDeg: 10, minimumLineSegments: 4)
            for trial in 0..<trials {
                let start = Double(trial % 12) * 15 * .pi / 180
                let offset = SIMD2<Double>(
                    Double.random(in: 0..<1000, using: &generator),
                    Double.random(in: 0..<1000, using: &generator))
                let elements = drawing(
                    way, radius: radius, aspect: aspect, start: start,
                    sweep: sweepDeg * .pi / 180, offset: offset, grid: grid)
                var points: [SIMD2<Double>] = [elements[0].start]
                for element in elements { points += element.samples }
                let recovered = ArcRecovery.recover(elements, legacy)
                if recovered.count == 1, recovered[0].range.count == elements.count {
                    legacyHits += 1
                }
                guard let fit = BSplineFit.fit(points, tolerance: tolerance) else { continue }
                let lengths = fit.spline.arcLengths(at: fit.parameters)
                guard
                    let test = CircleTest.run(
                        points: fit.points, positions: lengths.lengths, length: lengths.total,
                        sigma: sigma)
                else { continue }
                variations.append(test.curvatureVariation)
                chis.append(test.chiSquare)
                radiusSigmas.append(test.radiusSigma / test.circle.radius)
                controls.append(Double(fit.spline.control.count))
                splineErrors.append(fit.maxError)
                if test.chiSquare < CircleTest.chiSquareLimit { insignificant += 1 }
                if test.isCircular {
                    accepted += 1
                    deviations.append(test.maxResidual)
                }
                zs.append(abs(test.circle.radius - radius) / test.radiusSigma)
                let vertices = DistinctPoints.of([elements[0].start] + elements.map(\.end)).points
                if let spread = RadiusUncertainty.of(test.circle, points: vertices, sigma: sigma) {
                    vertexZs.append(abs(test.circle.radius - radius) / spread.radius)
                }
            }
            let tested = Double(chis.count)
            return Cell(
                drawn: way, grid: grid, radius: radius, aspect: aspect, sweepDeg: sweepDeg,
                trials: trials, tested: chis.count, medianVariation: median(variations),
                medianChiSquare: median(chis),
                insignificant: tested > 0 ? Double(insignificant) / tested : .nan,
                accepted: tested > 0 ? Double(accepted) / tested : .nan,
                medianRadiusSigma: median(radiusSigmas), medianControlPoints: median(controls),
                medianSplineError: median(splineErrors),
                legacyAccepted: Double(legacyHits) / Double(trials),
                medianAcceptedDeviation: median(deviations), medianRadiusZ: median(zs),
                p90RadiusZ: percentile(zs, 0.9), medianVertexRadiusZ: median(vertexZs),
                p90VertexRadiusZ: percentile(vertexZs, 0.9))
        }

        /// What a writer puts in the file for an arc of the ellipse: chords, or Bezier curves,
        /// with their points rounded to the grid.
        static func drawing(
            _ way: Drawn, radius a: Double, aspect: Double, start: Double, sweep: Double,
            offset: SIMD2<Double>, grid: Double
        ) -> [ArcElement] {
            let b = a * aspect
            /// A point as the file holds it: rounded to the grid.
            func stored(_ p: SIMD2<Double>) -> SIMD2<Double> {
                guard grid > 0 else { return p }
                return SIMD2((p.x / grid).rounded() * grid, (p.y / grid).rounded() * grid)
            }
            func exact(_ t: Double) -> SIMD2<Double> { offset + SIMD2(a * cos(t), b * sin(t)) }
            func tangent(_ t: Double) -> SIMD2<Double> { SIMD2(-a * sin(t), b * cos(t)) }
            switch way {
            case .chords:
                let count = max(Int((sweep * 180 / .pi / 6).rounded(.up)), 2)
                let vertices = (0...count).map {
                    stored(exact(start + sweep * Double($0) / Double(count)))
                }
                return (0..<count).map { .line(vertices[$0], vertices[$0 + 1]) }
            case .curves:
                let pieces = max(Int((sweep * 180 / .pi / 90).rounded(.up)), 1)
                let step = sweep / Double(pieces)
                let handle = 4.0 / 3.0 * tan(step / 4)
                var out: [ArcElement] = []
                var previous = stored(exact(start))
                for piece in 0..<pieces {
                    let t0 = start + Double(piece) * step
                    let t1 = t0 + step
                    let p3 = stored(exact(t1))
                    let p1 = stored(exact(t0) + handle * tangent(t0))
                    let p2 = stored(exact(t1) - handle * tangent(t1))
                    out.append(.curve(previous, p1, p2, p3))
                    previous = p3
                }
                return out
            }
        }
    }
}
