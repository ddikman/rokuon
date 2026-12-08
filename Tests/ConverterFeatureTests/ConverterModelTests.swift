import ConverterFeature
import Foundation
import RokuonTestSupport
import Testing
import os

// MARK: - Helpers

/// An engine that the test drives by hand. Each `convert` call hands its progress closure to the test and waits until
/// the test lets it finish, which is what a report that arrives late needs: the fake is too well behaved for that.
private nonisolated final class ScriptedEngine: ConversionEngine, @unchecked Sendable {
    private struct Call {
        let progress: @Sendable (Double) -> Void
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct Arrival {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct State {
        var calls: [Call] = []
        var arrivals: [Arrival] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func convert(
        _ source: URL,
        to format: ConversionFormat,
        destination: URL,
        progress: @escaping @Sendable (Double) -> Void,
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let arrived = state.withLock { state -> [CheckedContinuation<Void, Never>] in
                state.calls.append(Call(progress: progress, continuation: continuation))
                let count = state.calls.count
                let ready = state.arrivals.filter { $0.count <= count }
                state.arrivals.removeAll { $0.count <= count }
                return ready.map(\.continuation)
            }
            for waiter in arrived {
                waiter.resume()
            }
        }
    }

    /// Returns once the engine has been called `count` times.
    func waitForCalls(_ count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let alreadyThere = state.withLock { state -> Bool in
                if state.calls.count >= count { return true }
                state.arrivals.append(Arrival(count: count, continuation: continuation))
                return false
            }
            if alreadyThere {
                continuation.resume()
            }
        }
    }

    /// The progress closure the model gave to call number `index`, counting from zero.
    func progress(ofCall index: Int) -> @Sendable (Double) -> Void {
        state.withLock { $0.calls[index].progress }
    }

    /// Lets call number `index` return, or throw `error`.
    func finish(_ index: Int, throwing error: (any Error)? = nil) {
        let continuation = state.withLock { $0.calls[index].continuation }
        if let error {
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
    }
}

/// An error that no engine would throw on purpose.
private struct Surprise: Error {}

/// Delivers a progress report the way the real engine does, from another thread, and returns once the model has acted
/// on it. The model hops to the main actor to do that, so the test waits for a second job that goes through the main
/// actor after the hop: jobs are run in the order they were queued, and the hop was queued first. Waiting for the
/// thread that made the report is not enough; in a run of the whole suite the test sometimes got there first.
private func deliver(_ fraction: Double, through progress: @escaping @Sendable (Double) -> Void) async {
    await Task.detached { progress(fraction) }.value
    await Task.detached { await MainActor.run {} }.value
}

/// Placeholder sources: the fake engine never reads them.
private func makeSources(_ names: [String], in directory: URL) throws -> [URL] {
    try names.map { name in
        let url = directory.appendingPathComponent(name)
        try Data("placeholder".utf8).write(to: url)
        return url
    }
}

private func finishedSummary(of model: ConverterModel) -> ConverterModel.Summary? {
    if case .finished(let summary) = model.status { summary } else { nil }
}

private typealias Progress = ConverterModel.Progress

// MARK: - The model

@Suite(.timeLimit(.minutes(1)))
struct ConverterModelTests {
    // MARK: Converting

    @Test func convertsEachSourceInOrder() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.ogg", "c.m4a"], in: directory.url)
        let engine = FakeConversionEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .flac)
        await model.waitUntilIdle()

        let destinations = ["a.flac", "b.flac", "c.flac"].map { directory.url.appendingPathComponent($0) }
        #expect(engine.requests.map(\.source) == sources)
        #expect(engine.requests.map(\.format) == [.flac, .flac, .flac])
        #expect(engine.requests.map(\.destination) == destinations)
        let summary = try #require(finishedSummary(of: model), "The conversion should have finished.")
        #expect(summary.converted == destinations)
        #expect(summary.converted.count == 3)
        #expect(summary.failures.isEmpty)
        #expect(!summary.wasCancelled)
        #expect(!summary.usedFallbackFolder)
        #expect(summary.headline == "Converted 3 files")
        #expect(summary.note == nil)
        for destination in destinations {
            #expect(FileManager.default.fileExists(atPath: destination.path))
        }
    }

    @Test func oneSourceIsOneFile() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let model = ConverterModel(engine: FakeConversionEngine(), fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await model.waitUntilIdle()

        #expect(finishedSummary(of: model)?.headline == "Converted 1 file")
    }

    @Test func startingShowsRunningAtOnce() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let model = ConverterModel(engine: FakeConversionEngine(), fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)

        #expect(model.status == .running(Progress(index: 1, total: 1, fileName: "a.mp3", fraction: 0)))
        #expect(model.isRunning)
        await model.waitUntilIdle()
        #expect(!model.isRunning)
    }

    @Test func partialFailureIsSummarised() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3", "c.mp3", "d.mp3", "e.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.failingSources = [sources[1], sources[3]]
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.headline == "Converted 3 of 5 files")
        #expect(summary.converted.count == 3)
        #expect(summary.failures.map(\.source) == [sources[1], sources[3]])
        #expect(summary.failures.map(\.reason) == ["Couldn't open b.mp3.", "Couldn't open d.mp3."])
        #expect(summary.failures.map(\.id) == [sources[1], sources[3]])
        #expect(!summary.wasCancelled)
    }

    @Test func totalFailureIsSummarised() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.failingSources = Set(sources)
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await model.waitUntilIdle()
        let both = try #require(finishedSummary(of: model))
        #expect(both.headline == "Couldn't convert 2 files")
        #expect(both.converted.isEmpty)
        #expect(both.failures.count == 2)

        model.convert([sources[0]], to: .wav)
        await model.waitUntilIdle()
        #expect(finishedSummary(of: model)?.headline == "Couldn't convert 1 file")
    }

    /// The first file fails and the second does not: a failure does not stop the queue.
    @Test func aFailureDoesNotStopTheQueue() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.failingSources = [sources[0]]
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.converted == [directory.url.appendingPathComponent("b.wav")])
        #expect(summary.headline == "Converted 1 of 2 files")
        #expect(engine.requests.count == 2)
    }

    /// An error that is not one of the engine's own still gets a plain reason with the file's name.
    @Test func anUnexpectedErrorGetsAPlainReason() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let engine = ScriptedEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForCalls(1)
        engine.finish(0, throwing: Surprise())
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.failures.map(\.reason) == ["Couldn't convert a.mp3."])
        #expect(summary.headline == "Couldn't convert 1 file")
    }

    /// Names are taken when a file's turn comes, not when the request is made, so a name that an earlier file of the
    /// same request has just taken is already gone. The same source twice gives two files.
    @Test func eachFileTakesItsNameWhenItsTurnComes() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert([sources[0], sources[0]], to: .wav)
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(
            summary.converted == [
                directory.url.appendingPathComponent("a.wav"),
                directory.url.appendingPathComponent("a 2.wav"),
            ]
        )
        #expect(summary.failures.isEmpty)
    }

    // MARK: Progress and the queue

    @Test func progressWhileRunning() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForRequests(1)
        #expect(model.status == .running(Progress(index: 1, total: 2, fileName: "a.mp3", fraction: 0)))
        #expect(model.isRunning)

        engine.release()
        await engine.waitForRequests(2)
        #expect(model.status == .running(Progress(index: 2, total: 2, fileName: "b.mp3", fraction: 0.5)))

        engine.release()
        await model.waitUntilIdle()
        let summary = try #require(finishedSummary(of: model))
        #expect(summary.converted.count == 2)
        #expect(!model.isRunning)
    }

    @Test func secondRequestJoinsTheQueue() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3", "c.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert([sources[0], sources[1]], to: .wav)
        await engine.waitForRequests(1)
        model.convert([sources[2]], to: .flac)

        #expect(model.status == .running(Progress(index: 1, total: 3, fileName: "a.mp3", fraction: 0)))

        engine.release()
        await engine.waitForRequests(2)
        engine.release()
        await engine.waitForRequests(3)
        #expect(model.status == .running(Progress(index: 3, total: 3, fileName: "c.mp3", fraction: 2.0 / 3.0)))
        engine.release()
        await model.waitUntilIdle()

        #expect(engine.requests.map(\.source) == sources)
        #expect(engine.requests.map(\.format) == [.wav, .wav, .flac])
        let summary = try #require(finishedSummary(of: model))
        #expect(summary.headline == "Converted 3 files")
        #expect(summary.converted.last == directory.url.appendingPathComponent("c.flac"))
    }

    /// The report of a file counts for a share of the whole: with the first of two finished, the second at one half is
    /// three quarters through.
    @Test func overallProgressCountsFinishedFilesAndTheCurrentOne() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = ScriptedEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForCalls(1)
        await deliver(0.5, through: engine.progress(ofCall: 0))
        #expect(model.status == .running(Progress(index: 1, total: 2, fileName: "a.mp3", fraction: 0.25)))

        engine.finish(0)
        await engine.waitForCalls(2)
        await deliver(0.5, through: engine.progress(ofCall: 1))
        #expect(model.status == .running(Progress(index: 2, total: 2, fileName: "b.mp3", fraction: 0.75)))

        engine.finish(1)
        await model.waitUntilIdle()
    }

    /// Reports of one file can be handed over out of order; the bar still never goes back.
    @Test func progressOfOneFileNeverGoesBack() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let engine = ScriptedEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForCalls(1)
        await deliver(0.8, through: engine.progress(ofCall: 0))
        await deliver(0.3, through: engine.progress(ofCall: 0))

        #expect(model.status == .running(Progress(index: 1, total: 1, fileName: "a.mp3", fraction: 0.8)))

        engine.finish(0)
        await model.waitUntilIdle()
    }

    /// A report from a file that has finished arrives while the next one runs. It belongs to the old file, so it is
    /// dropped: the status keeps showing the new file at its own position.
    @Test func aLateReportFromAFinishedFileIsDropped() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = ScriptedEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForCalls(1)
        let firstFilesProgress = engine.progress(ofCall: 0)
        engine.finish(0)
        await engine.waitForCalls(2)
        let before = model.status
        #expect(before == .running(Progress(index: 2, total: 2, fileName: "b.mp3", fraction: 0.5)))

        await deliver(0.9, through: firstFilesProgress)

        #expect(model.status == before)

        engine.finish(1)
        await model.waitUntilIdle()
    }

    /// Numbers are not reused: a report from a file of an earlier batch, landing while the next batch runs, is dropped
    /// too, although the new batch is running its own first file.
    @Test func aLateReportFromAnEarlierBatchIsDropped() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = ScriptedEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert([sources[0]], to: .wav)
        await engine.waitForCalls(1)
        let earlierProgress = engine.progress(ofCall: 0)
        engine.finish(0)
        await model.waitUntilIdle()

        model.convert([sources[1]], to: .wav)
        await engine.waitForCalls(2)
        let before = model.status
        #expect(before == .running(Progress(index: 1, total: 1, fileName: "b.mp3", fraction: 0)))

        await deliver(0.9, through: earlierProgress)

        #expect(model.status == before)

        engine.finish(1)
        await model.waitUntilIdle()
    }

    /// Reports that land after the summary must not bring the running status back.
    @Test func aLateReportAfterTheSummaryDoesNotBringRunningBack() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = ScriptedEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForCalls(1)
        engine.finish(0)
        await engine.waitForCalls(2)
        engine.finish(1)
        await model.waitUntilIdle()
        let summary = model.status
        #expect(finishedSummary(of: model)?.headline == "Converted 2 files")

        await deliver(0.5, through: engine.progress(ofCall: 0))
        await deliver(0.99, through: engine.progress(ofCall: 1))

        #expect(model.status == summary)
        #expect(!model.isRunning)
    }

    /// The same after a cancel: the file that was cancelled may still report before it notices.
    @Test func aLateReportAfterACancelDoesNotBringRunningBack() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = ScriptedEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForCalls(1)
        model.cancel()
        engine.finish(0, throwing: CancellationError())
        await model.waitUntilIdle()
        let summary = model.status
        #expect(finishedSummary(of: model)?.wasCancelled == true)

        await deliver(0.7, through: engine.progress(ofCall: 0))

        #expect(model.status == summary)
    }

    // MARK: Cancelling

    @Test func cancelStopsTheQueue() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3", "c.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        model.cancel()
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.wasCancelled)
        #expect(summary.headline == "Conversion cancelled")
        #expect(summary.converted.isEmpty)
        #expect(engine.requests.count <= 1)
    }

    /// Cancelled while the first file is in the engine: that file is not a failure, nothing is left of it, and the files
    /// behind it never reach the engine.
    @Test func cancellingAFileInTheEngineLeavesNoFailure() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3", "c.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForRequests(1)
        model.cancel()
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.wasCancelled)
        #expect(summary.headline == "Conversion cancelled")
        #expect(summary.failures.isEmpty)
        #expect(summary.converted.isEmpty)
        #expect(engine.requests.count == 1)
        #expect(!FileManager.default.fileExists(atPath: directory.url.appendingPathComponent("a.wav").path))
    }

    /// What was finished before the cancel stays, is listed, and the headline is still the cancelled one.
    @Test func finishedFilesStayAfterACancel() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3", "c.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForRequests(1)
        engine.release()
        await engine.waitForRequests(2)
        model.cancel()
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.wasCancelled)
        #expect(summary.headline == "Conversion cancelled")
        #expect(summary.converted == [directory.url.appendingPathComponent("a.wav")])
        #expect(FileManager.default.fileExists(atPath: directory.url.appendingPathComponent("a.wav").path))
        #expect(!FileManager.default.fileExists(atPath: directory.url.appendingPathComponent("b.wav").path))
        #expect(engine.requests.count == 2)
    }

    @Test func cancelWhenNothingRunsDoesNothing() async throws {
        let model = ConverterModel(engine: FakeConversionEngine(), fallbackDirectory: { URL(fileURLWithPath: "/") })

        model.cancel()

        #expect(model.status == .idle)
    }

    /// A request made after Cancel, while the cancelled file is still being wound up, is not lost and does not join the
    /// cancelled queue: it starts a new one as soon as the old one is over.
    @Test func aRequestDuringACancelStartsANewBatch() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert([sources[0]], to: .wav)
        await engine.waitForRequests(1)
        model.cancel()
        model.convert([sources[1]], to: .aiff)
        engine.holdsUntilReleased = false
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(!summary.wasCancelled)
        #expect(summary.converted == [directory.url.appendingPathComponent("b.aiff")])
        #expect(summary.headline == "Converted 1 file")
        #expect(engine.requests.map(\.source) == sources)
    }

    /// A second Cancel, made while the first is still winding up, drops what was asked for in between as well. Without
    /// that, a quit, which cancels and then waits, would wait for a whole new batch that was queued during the wind-up.
    /// Once the held file has been cancelled the engine lets everything through, so a request that was not dropped
    /// shows up as a call. A Cancel with nothing queued, or when nothing is left to cancel, is harmless.
    @Test func cancelWhileCancellingDropsLaterRequests() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert([sources[0]], to: .wav)
        await engine.waitForRequests(1)
        model.cancel()
        model.convert([sources[1]], to: .aiff)
        model.cancel()
        engine.holdsUntilReleased = false
        model.cancel()
        await model.waitUntilIdle()
        model.cancel()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.wasCancelled)
        #expect(summary.headline == "Conversion cancelled")
        #expect(summary.converted.isEmpty)
        #expect(engine.requests.map(\.source) == [sources[0]])
        #expect(!model.isRunning)
        #expect(!FileManager.default.fileExists(atPath: directory.url.appendingPathComponent("b.aiff").path))
    }

    // MARK: The fallback folder

    @Test func fallbackFolderIsReported() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let fallback = directory.url.appendingPathComponent("fallback", isDirectory: true)
        try FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: false)
        let locked = try ReadOnlyFolder(named: "locked", in: directory.url)
        defer { locked.restore() }
        let engine = FakeConversionEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { fallback })

        model.convert([locked.file("a.mp3")], to: .wav)
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.usedFallbackFolder)
        #expect(summary.note == "Saved to Music/Rokuon/Converted because the original folder is read-only.")
        #expect(summary.converted == [fallback.appendingPathComponent("a.wav")])
        #expect(summary.headline == "Converted 1 file")
    }

    /// A folder that can be written to never touches the fallback, and the summary has no note.
    @Test func noNoteWhenTheFolderCanBeWrittenTo() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let model = ConverterModel(
            engine: FakeConversionEngine(),
            fallbackDirectory: {
                Issue.record("The fallback folder was asked for although the source's folder can be written to.")
                throw CocoaError(.fileWriteNoPermission)
            },
        )

        model.convert(sources, to: .wav)
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(!summary.usedFallbackFolder)
        #expect(summary.note == nil)
    }

    /// When even the fallback folder cannot be had, that file fails with the usual reason and never reaches the engine.
    @Test func aFileWithNoFolderToGoToFails() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let locked = try ReadOnlyFolder(named: "locked", in: directory.url)
        defer { locked.restore() }
        let engine = FakeConversionEngine()
        let model = ConverterModel(
            engine: engine,
            fallbackDirectory: { throw CocoaError(.fileWriteNoPermission) },
        )

        model.convert([locked.file("a.mp3")], to: .wav)
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.headline == "Couldn't convert 1 file")
        #expect(summary.failures.map(\.reason) == ["Couldn't write a.wav. Check that the disk has space."])
        #expect(!summary.usedFallbackFolder)
        #expect(engine.requests.isEmpty)
    }

    // MARK: Idle, finished and dismissed

    @Test func emptyRequestIsIgnored() async throws {
        let engine = FakeConversionEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { URL(fileURLWithPath: "/") })

        model.convert([], to: .wav)
        await model.waitUntilIdle()

        #expect(model.status == .idle)
        #expect(!model.isRunning)
        #expect(engine.requests.isEmpty)
    }

    @Test func dismissReturnsToIdle() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let model = ConverterModel(engine: FakeConversionEngine(), fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await model.waitUntilIdle()
        #expect(finishedSummary(of: model) != nil)

        model.dismiss()

        #expect(model.status == .idle)
    }

    @Test func dismissWhileRunningDoesNothing() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert(sources, to: .wav)
        await engine.waitForRequests(1)
        let running = model.status

        model.dismiss()

        #expect(model.status == running)
        #expect(model.isRunning)
        engine.release()
        await model.waitUntilIdle()
        #expect(finishedSummary(of: model) != nil)
    }

    @Test func aNewRequestReplacesTheSummary() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3", "b.mp3"], in: directory.url)
        let engine = FakeConversionEngine()
        let model = ConverterModel(engine: engine, fallbackDirectory: { directory.url })

        model.convert([sources[0]], to: .wav)
        await model.waitUntilIdle()
        #expect(finishedSummary(of: model)?.converted.count == 1)

        model.convert([sources[1]], to: .wav)
        #expect(model.status == .running(Progress(index: 1, total: 1, fileName: "b.mp3", fraction: 0)))
        await model.waitUntilIdle()

        let summary = try #require(finishedSummary(of: model))
        #expect(summary.converted == [directory.url.appendingPathComponent("b.wav")])
    }

    @Test func waitUntilIdleReturnsImmediatelyWhenIdle() async throws {
        let model = ConverterModel(engine: FakeConversionEngine(), fallbackDirectory: { URL(fileURLWithPath: "/") })

        await model.waitUntilIdle()

        #expect(model.status == .idle)
    }

    /// A finished summary is not a running conversion: nothing is waited for.
    @Test func waitUntilIdleReturnsImmediatelyWhenFinished() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let sources = try makeSources(["a.mp3"], in: directory.url)
        let model = ConverterModel(engine: FakeConversionEngine(), fallbackDirectory: { directory.url })
        model.convert(sources, to: .wav)
        await model.waitUntilIdle()
        let summary = model.status

        await model.waitUntilIdle()

        #expect(model.status == summary)
    }
}

// MARK: - The summary

struct ConverterSummaryTests {
    private func urls(_ count: Int) -> [URL] {
        (0..<count).map { URL(fileURLWithPath: "/music/file\($0).wav") }
    }

    private func failures(_ count: Int) -> [ConverterModel.Failure] {
        (0..<count).map { ConverterModel.Failure(source: URL(fileURLWithPath: "/music/bad\($0).mp3"), reason: "No.") }
    }

    @Test(
        arguments: [
            (1, 0, false, "Converted 1 file"),
            (5, 0, false, "Converted 5 files"),
            (3, 2, false, "Converted 3 of 5 files"),
            (1, 1, false, "Converted 1 of 2 files"),
            (0, 1, false, "Couldn't convert 1 file"),
            (0, 2, false, "Couldn't convert 2 files"),
            (2, 0, true, "Conversion cancelled"),
            (0, 0, true, "Conversion cancelled"),
            (1, 2, true, "Conversion cancelled"),
            (0, 3, true, "Conversion cancelled"),
        ]
    )
    func headline(convertedCount: Int, failureCount: Int, wasCancelled: Bool, expected: String) {
        let summary = ConverterModel.Summary(
            converted: urls(convertedCount),
            failures: failures(failureCount),
            wasCancelled: wasCancelled,
            usedFallbackFolder: false,
        )

        #expect(summary.headline == expected)
    }

    @Test func theNoteNamesTheFallbackFolderOnlyWhenItWasUsed() {
        let used = ConverterModel.Summary(
            converted: urls(1),
            failures: [],
            wasCancelled: false,
            usedFallbackFolder: true,
        )
        let notUsed = ConverterModel.Summary(
            converted: urls(1),
            failures: [],
            wasCancelled: false,
            usedFallbackFolder: false,
        )

        #expect(used.note == "Saved to Music/Rokuon/Converted because the original folder is read-only.")
        #expect(notUsed.note == nil)
    }

    @Test func aFailureIsIdentifiedByItsSource() {
        let source = URL(fileURLWithPath: "/music/bad.mp3")

        let failure = ConverterModel.Failure(source: source, reason: "Couldn't open bad.mp3.")

        #expect(failure.id == source)
        #expect(failure.source == source)
        #expect(failure.reason == "Couldn't open bad.mp3.")
    }

    @Test func progressKeepsWhatItIsGiven() {
        let progress = ConverterModel.Progress(index: 2, total: 5, fileName: "name.wav", fraction: 0.4)

        #expect(progress.index == 2)
        #expect(progress.total == 5)
        #expect(progress.fileName == "name.wav")
        #expect(progress.fraction == 0.4)
    }
}
