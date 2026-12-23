// EllipseStudy.swift
// OCCTSwiftPDF
//
// Spike tooling: how often the test of `EllipseTest` takes an ellipse for one, and how often it
// takes a circle or a stretch that is not an ellipse for one, at the noise the writers' coordinate
// grids give. Arcs of ellipses of known shape (aspect 1 is a circle) are drawn the way a writer
// draws them, rounded to a grid, and the test is run over many placements.

import Foundation

extension PDF {
    public enum EllipseStudy {
        /// One cell of the study: many placements of one shape, drawn one way, on one grid.
        public struct Cell: Sendable {
            public var drawn: CurveStudy.Drawn
            /// The coordinate grid, in millimetres (0 for none).
            public var grid: Double
            /// The semi-major axis, in millimetres.
            public var radius: Double
            /// The minor axis over the major.
            public var aspect: Double
            /// The sweep of the ellipse's parameter, in degrees.
            public var sweepDeg: Double
            /// The exponent of the superellipse the shape is: 2 for an ellipse, over 2 a shape that
            /// is rounder at the corners than an ellipse and is none (drawn as chords only).
            public var exponent: Double
            public var trials: Int
            /// The fraction the test takes for an ellipse or elliptical arc.
            public var ellipse: Double
            /// The fraction the tolerances of arc recovery (the default options) take whole for
            /// one circle or arc, which then is no ellipse.
            public var legacy: Double
            /// The median of the fitted ratio over the true one, over the trials taken.
            public var medianRatio: Double
            /// The median of the fitted semi-major over the true one, over the trials taken.
            public var medianMajor: Double
            /// The median distance of the fitted centre from the true one over the semi-major.
            public var medianCentre: Double
        }

        /// The study over the shapes and grids given.
        public static func run(
            drawn: [CurveStudy.Drawn] = CurveStudy.Drawn.allCases,
            grids: [Double] = [0, 0.0212, 0.0353], radii: [Double] = [5, 20, 80],
            aspects: [Double] = [1, 0.99, 0.97, 0.95, 0.9, 0.8, 0.6, 0.4],
            sweepsDeg: [Double] = [45, 90, 180, 300, 360], exponents: [Double] = [2],
            trials: Int = 48, seed: UInt64 = 11, options: ArcFitting = ArcFitting()
        ) -> [Cell] {
            var cells: [Cell] = []
            var generator = CurveStudy.Generator(state: seed)
            for way in drawn {
                for grid in grids {
                    for radius in radii {
                        for aspect in aspects {
                            for sweep in sweepsDeg {
                                for exponent in exponents {
                                    cells.append(
                                        cell(
                                            way, grid: grid, radius: radius, aspect: aspect,
                                            sweepDeg: sweep, exponent: exponent, trials: trials,
                                            options: options, using: &generator))
                                }
                            }
                        }
                    }
                }
            }
            return cells
        }

        private static func median(_ values: [Double]) -> Double {
            guard !values.isEmpty else { return .nan }
            return values.sorted()[values.count / 2]
        }

        private static func cell(
            _ way: CurveStudy.Drawn, grid: Double, radius: Double, aspect: Double,
            sweepDeg: Double, exponent: Double, trials: Int, options: ArcFitting,
            using generator: inout CurveStudy.Generator
        ) -> Cell {
            let sigma = grid > 0 ? grid / 12.0.squareRoot() : CoordinateNoise.floor
            var taken = 0
            var legacy = 0
            var ratios: [Double] = []
            var majors: [Double] = []
            var centres: [Double] = []
            for trial in 0..<trials {
                let start = Double(trial % 12) * 15 * .pi / 180
                let offset = SIMD2<Double>(
                    Double.random(in: 0..<1000, using: &generator),
                    Double.random(in: 0..<1000, using: &generator))
                let elements =
                    exponent == 2
                    ? CurveStudy.drawing(
                        way, radius: radius, aspect: aspect, start: start,
                        sweep: sweepDeg * .pi / 180, offset: offset, grid: grid)
                    : superellipse(
                        radius: radius, aspect: aspect, exponent: exponent, start: start,
                        sweep: sweepDeg * .pi / 180, offset: offset, grid: grid)
                let recovered = ArcRecovery.recover(elements, options, grid: grid)
                if recovered.count == 1, recovered[0].range.count == elements.count {
                    legacy += 1
                }
                let points =
                    way == .curves
                    ? CurveClassifier.samples(elements).points
                    : [elements[0].start] + elements.map(\.end)
                guard
                    let found = EllipseTest.run(
                        points: points, curves: way == .curves, sigma: sigma, options)
                else { continue }
                taken += 1
                ratios.append(found.ellipse.ratio / aspect)
                majors.append(found.ellipse.major / radius)
                let d = found.ellipse.centre - offset
                centres.append((d.x * d.x + d.y * d.y).squareRoot() / radius)
            }
            return Cell(
                drawn: way, grid: grid, radius: radius, aspect: aspect, sweepDeg: sweepDeg,
                exponent: exponent, trials: trials, ellipse: Double(taken) / Double(trials),
                legacy: Double(legacy) / Double(trials), medianRatio: median(ratios),
                medianMajor: median(majors), medianCentre: median(centres))
        }

        /// Chords, one for each 6 degrees of the angle, of the superellipse
        /// `|x/a|^n + |y/b|^n = 1`, rounded to the grid.
        private static func superellipse(
            radius a: Double, aspect: Double, exponent n: Double, start: Double, sweep: Double,
            offset: SIMD2<Double>, grid: Double
        ) -> [ArcElement] {
            let b = a * aspect
            func stored(_ p: SIMD2<Double>) -> SIMD2<Double> {
                guard grid > 0 else { return p }
                return SIMD2((p.x / grid).rounded() * grid, (p.y / grid).rounded() * grid)
            }
            func point(_ t: Double) -> SIMD2<Double> {
                let c = cos(t)
                let s = sin(t)
                let x = (c < 0 ? -1.0 : 1.0) * pow(abs(c), 2 / n)
                let y = (s < 0 ? -1.0 : 1.0) * pow(abs(s), 2 / n)
                return offset + SIMD2(a * x, b * y)
            }
            let count = max(Int((sweep * 180 / .pi / 6).rounded(.up)), 2)
            let vertices = (0...count).map {
                stored(point(start + sweep * Double($0) / Double(count)))
            }
            return (0..<count).map { .line(vertices[$0], vertices[$0 + 1]) }
        }
    }
}
