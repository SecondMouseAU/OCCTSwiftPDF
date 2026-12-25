import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Reading and rendering from as many threads as a pool has, with a font CoreGraphics rejects.
///
/// CoreGraphics then asks the system font service for a substitute, and a pool whose every thread
/// is in such a call, in a process the service has not yet answered, never gets its replies (see
/// ``FontServiceGate``). That is the state of a run that is only this suite, so
/// `swift test --filter FontServiceTests` is the run that shows a regression; in a full run an
/// earlier test may already have had the service answer. The stall was seen on macOS 27.3. On the
/// hosted macos-15 runner these tests pass with the lock removed too, so there they guard against
/// a stall the lock itself could cause, not against the one it prevents.
@Suite("Font service")
struct FontServiceTests {
    /// A PDF that shows "ABC" in an embedded TrueType font CoreGraphics rejects.
    static func rejectedFont() -> Data {
        let font = EmbeddedFontTests.font(EmbeddedFontTests.letters)
        return EmbeddedFontTests.pdf(codes: "000100020003", font: font, glyphs: nil).data()
    }

    /// Dispatch's global queue stops at 64 threads, so this many blocks fill it.
    static let blocks = 128

    /// The wait gives up after half a minute with no block starting or ending in an idle process,
    /// and after ten minutes whatever the process is doing.
    static let rule = StallWatch(idleLimit: 30, ceiling: 600)

    /// Runs `body` in `blocks` blocks on the global queue and counts those that started and passed.
    ///
    /// The count is taken when every block has ended, or when the blocks have stalled: none has
    /// started or ended for the idle limit of `rule` and the process has done next to no work in
    /// that time (``StallWatch``). The stall this suite is for looks like that, a process at 0%
    /// CPU. A block that works and never ends is not that, and the ceiling of `rule` ends it.
    ///
    /// A limit on the whole wait is not that test. In a full parallel run the tests of the other
    /// suites keep every thread of Swift's pool busy, and while as many threads as the machine has
    /// cores are running at the blocks' quality of service, Dispatch starts no thread for the
    /// global queue. The blocks then wait unstarted for as long as those tests take: 42 to 70 s in
    /// three of four runs on a 10-core Mac with a load average near 50, against 0.2 s for the
    /// blocks themselves. A wait of 30 s from the time the blocks were queued failed in those
    /// runs with no block started and nothing wrong.
    ///
    /// The test waits suspended, and a raw thread waits for the blocks. A test that waited on a
    /// thread of Swift's pool would hold one of the few threads a small machine gives it, and
    /// Dispatch hands the blocks no thread while those are all in waits of their own (as on a
    /// three-core CI runner, where two such tests and a Vision test stalled the whole run for the
    /// length of the wait). A raw thread is not one of them, and it gives up on a stuck queue.
    static func run(_ body: @escaping @Sendable () -> Bool) async -> BlockProgress.Counts {
        let progress = BlockProgress()
        for _ in 0..<blocks {
            DispatchQueue.global().async {
                progress.started()
                progress.ended(passed: body())
            }
        }
        return await withCheckedContinuation { continuation in
            Thread.detachNewThread {
                continuation.resume(returning: progress.wait(for: blocks, rule: rule))
            }
        }
    }

    @Test("a read from every thread of Dispatch's global queue finishes")
    func readsOnDispatchQueue() async {
        let data = Self.rejectedFont()
        let counts = await Self.run {
            (try? PDF.read(data: data).pages.first?.texts.first?.text) == "ABC"
        }
        #expect(counts.passed == Self.blocks, "\(counts)")
    }

    @Test("a page drawn from every thread of Dispatch's global queue finishes")
    func rendersOnDispatchQueue() async {
        let data = Self.rejectedFont()
        let counts = await Self.run {
            guard let provider = CGDataProvider(data: data as CFData),
                let page = CGPDFDocument(provider)?.page(at: 1)
            else { return false }
            return ShapeTextRenderer.render(
                page, area: CGRect(x: 90, y: 90, width: 40, height: 20), scale: 2) != nil
        }
        #expect(counts.passed == Self.blocks, "\(counts)")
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
