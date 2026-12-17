import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Reading and rendering from as many threads as a pool has, with a font CoreGraphics rejects.
///
/// CoreGraphics then asks the system font service for a substitute, and a pool whose every thread
/// is in such a call, in a process the service has not yet answered, never gets its replies (see
/// ``FontServiceGate``). That is the state of a run that is only this suite, so
/// `swift test --filter FontServiceTests` is the run that shows a regression, and CI makes it as a
/// step of its own; in a full run an earlier test may already have had the service answer.
@Suite("Font service")
struct FontServiceTests {
    /// A PDF that shows "ABC" in an embedded TrueType font CoreGraphics rejects.
    static func rejectedFont() -> Data {
        let font = EmbeddedFontTests.font(EmbeddedFontTests.letters)
        return EmbeddedFontTests.pdf(codes: "000100020003", font: font, glyphs: nil).data()
    }

    /// Dispatch's global queue stops at 64 threads, so this many blocks fill it.
    static let blocks = 128

    /// How many of `blocks` blocks of `body` finish on the global queue within a minute.
    static func finished(_ body: @escaping @Sendable () -> Bool) -> Int {
        let group = DispatchGroup()
        let count = Counter()
        for _ in 0..<blocks {
            DispatchQueue.global().async(group: group) {
                if body() { count.add() }
            }
        }
        _ = group.wait(timeout: .now() + 60)
        return count.value
    }

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func add() {
            lock.lock()
            count += 1
            lock.unlock()
        }
        var value: Int {
            lock.lock()
            defer { lock.unlock() }
            return count
        }
    }

    @Test("a read from every thread of Dispatch's global queue finishes")
    func readsOnDispatchQueue() {
        let data = Self.rejectedFont()
        let read = Self.finished {
            (try? PDF.read(data: data).pages.first?.texts.first?.text) == "ABC"
        }
        #expect(read == Self.blocks)
    }

    @Test("a page drawn from every thread of Dispatch's global queue finishes")
    func rendersOnDispatchQueue() {
        let data = Self.rejectedFont()
        let drawn = Self.finished {
            guard let provider = CGDataProvider(data: data as CFData),
                let page = CGPDFDocument(provider)?.page(at: 1)
            else { return false }
            return ShapeTextRenderer.render(
                page, area: CGRect(x: 90, y: 90, width: 40, height: 20), scale: 2) != nil
        }
        #expect(drawn == Self.blocks)
    }

    // A hang here does not fail, because a time limit needs the pool that is stuck. CI's step for
    // this suite has a timeout, and a local run needs `timeout 60 swift test --filter ...`.
    @Test("a read from every thread of the Swift concurrency pool finishes")
    func readsOnTaskPool() async {
        let data = Self.rejectedFont()
        let tasks = 4 * ProcessInfo.processInfo.activeProcessorCount
        let read = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<tasks {
                group.addTask {
                    (try? PDF.read(data: data).pages.first?.texts.first?.text) == "ABC"
                }
            }
            var count = 0
            for await ok in group where ok { count += 1 }
            return count
        }
        #expect(read == tasks)
    }
}
