# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Read first

- `okf/index.md`: the repo's OKF bundle (components, references, experiments, policies). Read the
  page the task needs, when it needs it. `okf/components/index.md` is the long-form description of
  the public surface and each internal stage; `okf/experiments/option-1-spike.md` holds the corpus
  results and the open gaps.
- The cross-repo plan that sequences this work is `okf/plans/drawings-toolbox.md` in the
  `ecosystem` repo (Phase 4, vector PDF).

## What this package is

A reader for **vector PDF drawings** into `DXF.Drawing`, the SwiftDXF model that DXF, DWG and JWW
are read into, so that OCCTSwiftIO's `DrawingLoader` can read a PDF like any other drawing. It is a
spike today (Option 1 of the research: Apple's frameworks only); see
`okf/experiments/option-1-spike.md`.

## Licence rules (these are not optional)

- This package is LGPL-2.1, as OCCTSwiftIO is. Only permissive or LGPL code may be linked: Apple's
  frameworks, MIT, BSD, Apache-2.0, zlib. Today the library links SwiftDXF (MIT) and Apple's
  frameworks, and `pdfprobe` also links SwiftJWW (MIT).
- **Never link or copy Poppler, Xpdf (GPL) or MuPDF (AGPL).** Their command-line tools
  (`pdftotext`, `pdffonts`, `pdftocairo`) may be run during development to check results; nothing
  may depend on them.
- su-pdfimporter (MIT) may be read as a reference design. Credit any code that follows it.
- The PDFs in the corpus are third-party drawings. They stay out of the repository and are read
  from the folder `PDF_CORPUS` names; tests that need them skip where it is unset.

## Build and test

```bash
swift build
swift test
swift test --skip CorpusTests                 # only the hand-built PDFs, as CI runs them
swift test --filter InterpreterTests          # one suite
swift test --filter TextTests/invisible       # one test: <Suite>/<function name>
swift test list                               # identifiers, to build a --filter from
swift run pdfprobe <file-or-folder>...
xcodebuild build -scheme OCCTSwiftPDF-Package -destination 'generic/platform=iOS'    # also visionOS
swift-format lint --strict --recursive Sources Tests
swiftlint lint --strict
```

`--filter` matches the Swift function name (`invisible()`), not the `@Test("...")` display string.
With `PDF_CORPUS` set to the corpus folder (the maintainer has one) the `CorpusTests` run as
ordinary tests and fail like any other; they skip where their files are absent. `pdfprobe` has more
subcommands (`compare`, `pairs`, `debug-text`, `arcs`, `arc-pairs`, `arc-misses`, `curve-study`,
`curve-census`, `ellipse-study`, `ellipse-census`, `smooth-census`, `digest`, `ocr`, `dimensions`,
`dimension-pairs`, `typed`, `line-types`, `line-type-pairs`, `raster`); see the README. `typed` scores `fittedDrawing()` against synthetic PDF
and DXF pairs, with the scoring in the `TypedScoring` target (SwiftDXF only).

## Architecture

`okf/components/index.md` describes the public surface, each stage of the read path and the spike
tooling. A change to how the reader works is written there, not here.

One rule to hold while editing: `Process` is macOS only, so a use of it sits behind `#if os(macOS)`.

## Testing notes

- `Tests/.../MiniPDF.swift` writes a PDF by hand from a content stream, resources and extra objects,
  so a test controls every operator. Use it for new interpreter and text tests rather than a corpus
  file.
- The test target builds for macOS only: the corpus tests call the macOS-only
  `PDF.readReference`, and `TextTests` uses PDFKit directly. CI builds the library for the
  other platforms; it does not run tests there.
- `CorpusTests` read real drawings from `PDF_CORPUS` and gate each test with
  `.enabled(if: CorpusTests.exists(...))`. One test also reads a DXF kept outside the corpus
  (`~/Documents/Modelling/2DFiles/2120_from_2120j.dxf`).
- Do not time a wait for blocks on Dispatch's global queue from the moment they were queued. In a
  full parallel run the other tests keep every thread of Swift's pool busy, and Dispatch starts no
  thread for the global queue until they let go, which took over a minute on a loaded machine
  (issue 81). `FontServiceTests` waits through `Tests/.../BlockProgress.swift`, which gives up only
  when no block has started or ended for 30 s in a process that is itself idle, or after ten
  minutes (the rule is `StallWatch`).
- Do not show that a search is linear with `.timeLimit`: it is the time on the clock, and a test
  that takes 6.5 s alone took more than a minute in a full parallel run on a loaded machine (issue 85).
  Measure with `Tests/.../CostGrowth.swift`: `CostGrowth.measure` runs the work on a small input
  and on one sixteen times the size, takes the processor time of the calling thread for each, and
  `isLinear` asks that the cost grows as less than the size to the power 1.5. Keep
  `.timeLimit(CostGrowth.backstop)` on such a test, against a hang only. A square part of the
  cost fails the test only where it is four times the linear part at the large size, so choose
  the sizes by putting the fault the test names into the search and seeing the test fail: a cheap
  copy for each stroke beside a costly step needed 128,000 strokes for the ellipse search.
- Do not pair PDFKit text by `characterBounds(at:)`: it indexes PDFKit's own character list, not
  `PDFPage.string`, so it returns neighbouring characters. `TextPairing` goes through
  `selection(for:)` instead.

## Conventions

- Swift 6 language mode. Swift Testing (`@Suite` / `@Test` / `#expect`). Never
  `#expect(x != nil); #expect(x!.y)`: use `if let x { #expect(x.y) }`.
- swift-format `--strict`: a doc comment's summary line ends with a period and is followed by a
  blank `///` line. CI lints `Sources` and `Tests` with it; SwiftLint runs only
  `orphaned_doc_comment` and excludes `Tests`. `Scripts/comment-ratio-check.sh` only reports.
- New code is one type, or one tight family, per file (`okf/policies/code-structure.md`).
- No em-dashes and no "honest" or "you're right" in prose (`okf/policies/writing-style.md`).
- Docs ship with the change (`okf/policies/docs-current.md`): a change to the public surface also
  updates `okf/components/index.md` and the README, and a change to what the reader achieves
  updates the experiment page.
- Analytic, not pixels: correctness is shown against the paired DXF or JWW of the same drawing,
  by coordinates, never by comparing pictures.
- CI runs on GitHub's hosted `macos-15` runners, which are free for this public repo. `tests.yml`
  also builds the package for iOS and visionOS.
