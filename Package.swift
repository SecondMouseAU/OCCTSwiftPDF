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
        // The drawing model a PDF is read into, as DXF, DWG and JWW are. 0.6.1 up to 0.7.0, capped
        // at the minor as OCCTSwiftIO caps it: a SwiftDXF minor can add `DXF.Entity` cases (0.6.0
        // added .tolerance, .solid, .wipeout and .face3D), which stops an exhaustive `switch`
        // compiling on a fresh resolve, and the `default` arms here would pass over one without
        // saying. A new minor is adopted on purpose, and the cap raised then. `from: "0.4.0"` took
        // every 0.y unreviewed.
        .package(
            url: "https://github.com/SecondMouseAU/SwiftDXF.git", .upToNextMinor(from: "0.6.1")),
        // pdfprobe only: a JWW of the same drawing as the reference where its DXF is missing.
        // `from: "2.0.0"`, not `"1.4.0"` (which stays below 2.0.0): OCCTSwiftIO 2.x requires
        // SwiftJWW 2.0.0, so a package using both could not resolve. 2.0.0 is a major release for
        // two source breaks, neither of which touches pdfprobe's calls (`JWW.read`, the `elements`
        // it filters, `DXFWriter.output` and `DXFWriter.Options`): `JWW.RecoveredDimension
        // .elementIndices` is get-only, and `DXFWriter.Report.init` no longer takes
        // `recoveredDimensionElements:`.
        .package(url: "https://github.com/SecondMouseAU/SwiftJWW.git", from: "2.0.0"),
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
