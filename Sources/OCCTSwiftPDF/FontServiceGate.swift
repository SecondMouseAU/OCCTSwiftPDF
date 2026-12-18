// FontServiceGate.swift
// OCCTSwiftPDF
//
// One lock for the two places this package makes CoreGraphics load a PDF page's fonts.

import Foundation

/// Held while CoreGraphics loads the fonts of a PDF page, so that one such load is in flight in
/// the process at a time.
///
/// CoreGraphics loads a page's fonts when PDFKit lays the page out for a text selection
/// (``TextPairing``) and when a page is drawn (`ShapeTextRenderer`). For a font it cannot use as
/// embedded (a TrueType program it rejects, or a font the file does not embed at all) it asks the
/// system font service, `fontd`, for a substitute, through a synchronous XPC call. If every thread
/// of the pool a caller is running on is in such a call at once, in a process that has not yet
/// had `fontd` answer one, none of the replies arrives and the process sits at 0% CPU. Measured on
/// a 10-core Mac: the Swift concurrency pool (as wide as the machine has cores) stops with ten
/// tasks asking at once and not with nine, and the Dispatch global queue (64 threads) stops with
/// 64 blocks asking and not with 60. Nothing is wrong in `fontd` itself, which answers a new
/// process at the time. So any caller that reads or renders PDFs from enough tasks or queues at
/// once can meet it, not only this package's tests (where it stopped `swift test`). Seen on
/// macOS 27.3; the hosted macos-15 runner (15.8.3, 3 cores) did not stop with the lock removed.
///
/// A first lookup alone before the rest is not a fix (one made on a worker thread, with the others
/// held back until it returned, still stopped), so the lock is taken for every load. A read from
/// one thread at a time is not slowed, and reads from several threads run their interpreter and
/// text assembly side by side: only the PDFKit step and the page drawing queue up.
enum FontServiceGate {
    private static let lock = NSLock()

    /// Runs `body` with the lock held.
    static func exclusively<Result>(_ body: () throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
