// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OCCTSwiftPDF",
    // The platforms OCCTSwiftIO builds for. CoreGraphics' PDF scanner, PDFKit and Vision (text
    // recognised from text drawn as shapes, only when asked) are on all of them; Vision is behind
    // `#if canImport(Vision)` so a toolchain without it still builds. The comparison's reference
    // reader runs `/usr/bin/unzip` and `pdfprobe` is a command-line tool, so both are macOS only.
    platforms: [.iOS(.v18), .macOS(.v15), .visionOS(.v1)],
    products: [
        .library(name: "OCCTSwiftPDF", targets: ["OCCTSwiftPDF"]),
        .executable(name: "pdfprobe", targets: ["pdfprobe"]),
    ],
    dependencies: [
        // The drawing model a PDF is read into, as DXF, DWG and JWW are. A `from:` requirement, not
        // capped at the minor, on purpose, as OCCTSwiftIO has it from v2.5.0. 0.7.1 is the floor
        // because from it a rebuilt linear dimension's definition points are out along its
        // extension lines, so every consumer gets the same points. OCCTSwiftIO requires 0.7.0,
        // which admits it. `from:` stops below 1.0.0, so it takes every later 0.y on a fresh
        // resolve, and the `default` arms of the three `switch`es over `DXF.Entity` (the comparison
        // code only) pass over a case a new minor adds without saying so.
        .package(url: "https://github.com/SecondMouseAU/SwiftDXF.git", from: "0.7.1"),
        // pdfprobe only: a JWW of the same drawing as the reference where its DXF is missing.
        // 2.2.0 is the floor because OCCTSwiftIO requires it. 2.0.0 was a major release for two
        // source breaks, neither of which touches pdfprobe's calls (`JWW.read`, the `elements` it
        // filters, `DXFWriter.output` and `DXFWriter.Options`): `JWW.RecoveredDimension
        // .elementIndices` is get-only, and `DXFWriter.Report.init` no longer takes
        // `recoveredDimensionElements:`.
        .package(url: "https://github.com/SecondMouseAU/SwiftJWW.git", from: "2.2.0"),
    ],
    targets: [
        .target(
            name: "OCCTSwiftPDF",
            dependencies: [.product(name: "SwiftDXF", package: "SwiftDXF")]),
        // The scoring behind `pdfprobe typed`: how well a recovered drawing matches the typed
        // geometry of the DXF the PDF was written from. Not a product, so it adds nothing to the
        // package's public surface; it is a target of its own so the tests can reach it.
        .target(
            name: "TypedScoring",
            dependencies: [.product(name: "SwiftDXF", package: "SwiftDXF")]),
        .executableTarget(
            name: "pdfprobe",
            dependencies: [
                "OCCTSwiftPDF", "TypedScoring", .product(name: "SwiftJWW", package: "SwiftJWW"),
            ]),
        .testTarget(name: "OCCTSwiftPDFTests", dependencies: ["OCCTSwiftPDF", "TypedScoring"]),
    ]
)
