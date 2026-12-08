import Foundation
import RokuonTestSupport
import Testing

@testable import ConverterFeature

@Suite(.timeLimit(.minutes(1)))
struct ConverterPreviewTests {
    private nonisolated static let running = ConverterModel.Progress(
        index: 2,
        total: 5,
        fileName: "name.wav",
        fraction: 0.4,
    )

    private nonisolated static let finished = ConverterModel.Summary(
        converted: [URL(fileURLWithPath: "/Music/name.wav")],
        failures: [],
        wasCancelled: false,
        usedFallbackFolder: false,
    )

    @Test(arguments: [
        ConverterModel.Status.idle,
        .running(running),
        .finished(finished),
    ])
    func aPreviewShowsTheStatusItIsGiven(status: ConverterModel.Status) {
        #expect(ConverterModel.preview(status).status == status)
    }

    @Test func aFinishedPreviewCanBeDismissed() {
        let model = ConverterModel.preview(.finished(Self.finished))

        model.dismiss()

        #expect(model.status == .idle)
    }

    /// Nothing is behind a preview of a running conversion, so Cancel has nothing to stop and the strip stays as drawn.
    @Test func aRunningPreviewStaysAsDrawn() {
        let model = ConverterModel.preview(.running(Self.running))

        model.cancel()
        model.dismiss()

        #expect(model.status == .running(Self.running))
        #expect(model.isRunning)
    }

    /// A preview never writes anything: whatever it is asked to convert is held, and the real files are left alone.
    @Test func aPreviewHoldsWhatItIsAskedToConvert() {
        #expect(ConverterModel.previewEngine().holdsUntilReleased)
    }

    @Test func aPreviewAskedToConvertRunsUntilCancelledAndWritesNothing() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = directory.url.appendingPathComponent("a.mp3")
        try Data("placeholder".utf8).write(to: source)
        let model = ConverterModel.preview(.idle)

        model.convert([source], to: .wav)
        #expect(model.status == .running(ConverterModel.Progress(index: 1, total: 1, fileName: "a.mp3", fraction: 0)))
        model.cancel()
        await model.waitUntilIdle()

        guard case .finished(let summary) = model.status else {
            Issue.record("The conversion should have ended.")
            return
        }
        #expect(summary.wasCancelled)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.url.path) == ["a.mp3"])
    }
}
