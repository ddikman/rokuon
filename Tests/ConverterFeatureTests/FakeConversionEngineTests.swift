import ConverterFeature
import Foundation
import RokuonTestSupport
import Testing

/// The fake stands in for the engine in the model's tests, in previews and in the app's own tests, so what it promises
/// is tested too: the placeholder file, the failing sources, holding a conversion, and ending with `CancellationError`.
@Suite(.timeLimit(.minutes(1)))
struct FakeConversionEngineTests {
    private func makeSource(named name: String = "a.mp3", in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data("placeholder".utf8).write(to: url)
        return url
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    @Test func aSuccessfulConversionWritesAPlaceholderAndReportsOne() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let destination = directory.url.appendingPathComponent("a.flac")
        let engine = FakeConversionEngine()
        let log = ProgressLog()

        try await engine.convert(source, to: .flac, destination: destination, progress: { log.record($0) })

        #expect(exists(destination))
        #expect(try Data(contentsOf: destination).isEmpty == false)
        #expect(engine.requests.map(\.source) == [source])
        #expect(engine.requests.map(\.format) == [.flac])
        #expect(engine.requests.map(\.destination) == [destination])
        #expect(log.values.last == 1.0)
        #expect(log.values == log.values.sorted())
    }

    @Test func aFailingSourceThrowsAndWritesNothing() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let destination = directory.url.appendingPathComponent("a.wav")
        let engine = FakeConversionEngine()
        engine.failingSources = [source]

        await #expect(throws: ConversionError.unreadableSource("a.mp3")) {
            try await engine.convert(source, to: .wav, destination: destination, progress: { _ in })
        }

        #expect(!exists(destination))
        #expect(engine.requests.count == 1)
    }

    /// The fake keeps the engine's promise: a file that is already there stays as it is.
    @Test func neverOverwrites() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let destination = directory.url.appendingPathComponent("a.wav")
        let precious = Data("somebody's own file".utf8)
        try precious.write(to: destination)
        let engine = FakeConversionEngine()

        await #expect(throws: ConversionError.writeFailed("a.wav")) {
            try await engine.convert(source, to: .wav, destination: destination, progress: { _ in })
        }

        #expect(try Data(contentsOf: destination) == precious)
    }

    @Test func aHeldConversionWaitsUntilItIsReleased() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let destination = directory.url.appendingPathComponent("a.wav")
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true

        let conversion = Task {
            try await engine.convert(source, to: .wav, destination: destination, progress: { _ in })
        }
        await engine.waitForRequests(1)

        #expect(engine.requests.count == 1)
        #expect(!exists(destination))

        engine.release()
        try await conversion.value

        #expect(exists(destination))
    }

    @Test func releaseLetsTheOldestWaitingConversionGo() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let firstDestination = directory.url.appendingPathComponent("first.wav")
        let secondDestination = directory.url.appendingPathComponent("second.wav")
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true

        let first = Task {
            try await engine.convert(source, to: .wav, destination: firstDestination, progress: { _ in })
        }
        await engine.waitForRequests(1)
        let second = Task {
            try await engine.convert(source, to: .wav, destination: secondDestination, progress: { _ in })
        }
        await engine.waitForRequests(2)

        engine.release()
        try await first.value
        #expect(exists(firstDestination))
        #expect(!exists(secondDestination))

        engine.release()
        try await second.value
        #expect(exists(secondDestination))
    }

    /// A conversion that is held still ends when its task is cancelled, and writes nothing.
    @Test func aHeldConversionEndsWithCancellationWhenItsTaskIsCancelled() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let destination = directory.url.appendingPathComponent("a.wav")
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true

        let conversion = Task {
            try await engine.convert(source, to: .wav, destination: destination, progress: { _ in })
        }
        await engine.waitForRequests(1)
        conversion.cancel()

        await #expect(throws: CancellationError.self) {
            try await conversion.value
        }
        #expect(!exists(destination))
        #expect(engine.requests.count == 1)
    }

    /// A call that starts already cancelled is refused before it is counted, as the real engine refuses it before it
    /// claims a name.
    @Test func aConversionThatStartsCancelledIsNotRecorded() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let destination = directory.url.appendingPathComponent("a.wav")
        let engine = FakeConversionEngine()

        // The task runs on the main actor, which is busy until the test awaits, so it is cancelled before it starts.
        let conversion = Task {
            try await engine.convert(source, to: .wav, destination: destination, progress: { _ in })
        }
        conversion.cancel()

        await #expect(throws: CancellationError.self) {
            try await conversion.value
        }
        #expect(engine.requests.isEmpty)
        #expect(!exists(destination))
    }

    @Test func waitForRequestsReturnsAtOnceWhenTheyHaveAlreadyArrived() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let engine = FakeConversionEngine()
        try await engine.convert(
            source,
            to: .wav,
            destination: directory.url.appendingPathComponent("a.wav"),
            progress: { _ in },
        )

        await engine.waitForRequests(1)
        await engine.waitForRequests(0)

        #expect(engine.requests.count == 1)
    }

    /// Switching the hold off lets what is waiting go, and nothing after it is held.
    @Test func turningTheHoldOffLetsWaitingConversionsGo() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let source = try makeSource(in: directory.url)
        let heldDestination = directory.url.appendingPathComponent("held.wav")
        let laterDestination = directory.url.appendingPathComponent("later.wav")
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true

        let held = Task {
            try await engine.convert(source, to: .wav, destination: heldDestination, progress: { _ in })
        }
        await engine.waitForRequests(1)
        engine.holdsUntilReleased = false
        try await held.value

        try await engine.convert(source, to: .wav, destination: laterDestination, progress: { _ in })

        #expect(exists(heldDestination))
        #expect(exists(laterDestination))
        #expect(!engine.holdsUntilReleased)
    }
}
