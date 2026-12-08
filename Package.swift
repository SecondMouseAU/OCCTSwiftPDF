// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OCCTSwiftPDF",
    // The platforms OCCTSwiftIO builds for. CoreGraphics' PDF scanner is on all of them. PDFKit is
    // not used on tvOS (older SDKs lack it, and an app built with a newer one might not launch on a
    // tvOS without it), so the cross-check against it is behind `#if canImport(PDFKit) &&
    // !os(tvOS)` and a run keeps the package's own text there. The comparison's reference reader
    // runs `/usr/bin/unzip` and `pdfprobe` is a command-line tool, so both are macOS only.
    platforms: [.iOS(.v18), .macOS(.v15), .visionOS(.v1), .tvOS(.v18)],
    products: [
        .library(name: "OCCTSwiftPDF", targets: ["OCCTSwiftPDF"]),
        .executable(name: "pdfprobe", targets: ["pdfprobe"]),
    ],
    dependencies: [
        // The drawing model a PDF is read into, as DXF, DWG and JWW are. A `from:` requirement, not
        // capped at the minor, on purpose, as OCCTSwiftIO has it from v2.5.0. 0.7.0 is the floor
        // because IO requires it. `from:` stops below 1.0.0, so it takes every later 0.y on a fresh
        // resolve, and the `default` arms of the three `switch`es over `DXF.Entity` (the comparison
        // code only) pass over a case a new minor adds without saying so.
        .package(url: "https://github.com/SecondMouseAU/SwiftDXF.git", from: "0.7.0"),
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
        .executableTarget(
            name: "pdfprobe",
            dependencies: ["OCCTSwiftPDF", .product(name: "SwiftJWW", package: "SwiftJWW")]),
        .testTarget(name: "OCCTSwiftPDFTests", dependencies: ["OCCTSwiftPDF"]),
    ]
)
