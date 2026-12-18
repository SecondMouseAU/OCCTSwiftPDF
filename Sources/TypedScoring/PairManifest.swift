// PairManifest.swift
// TypedScoring
//
// The parts of a synthetic pair's manifest.json the comparison reads. The geometry comes from the
// DXF; the manifest says which view each entity is in, which splines are circles and how the PDF
// lies over the sheet.

import Foundation

/// A synthetic pair's `manifest.json` (schema `synthetic-pair/1`).
public struct PairManifest: Decodable, Sendable {
    public struct Producer: Decodable, Sendable {
        public var id: String
        public var version: String?
        /// PDF points to a millimetre of the sheet: `sheet_mm = pdf_pt / pointsPerMillimetre`.
        public var pointsPerMillimetre: Double
    }

    public struct View: Decodable, Sendable {
        public var name: String
        /// The lower left and upper right corners of the view on the sheet.
        public var bounds: [[Double]]
    }

    public struct Entity: Decodable, Sendable {
        public var handle: String
        public var layer: String
        public var view: String
        public var circleRadius: Double?
        public var circleCenter: [Double]?
        public var circleDeviation: Double?

        public init(
            handle: String, layer: String, view: String, circleRadius: Double? = nil,
            circleCenter: [Double]? = nil, circleDeviation: Double? = nil
        ) {
            self.handle = handle
            self.layer = layer
            self.view = view
            self.circleRadius = circleRadius
            self.circleCenter = circleCenter
            self.circleDeviation = circleDeviation
        }
    }

    /// `<solid>/<sheet>/<producer>`.
    public var pair: String
    public var producer: Producer
    public var views: [View]
    public var entities: [Entity]

    public init(pair: String, producer: Producer, views: [View], entities: [Entity]) {
        self.pair = pair
        self.producer = producer
        self.views = views
        self.entities = entities
    }

    public static func read(contentsOf url: URL) throws -> PairManifest {
        try JSONDecoder().decode(PairManifest.self, from: Data(contentsOf: url))
    }
}
