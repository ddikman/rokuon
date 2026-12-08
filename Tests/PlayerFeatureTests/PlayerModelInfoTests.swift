import Foundation
import RokuonCore
import Synchronization
import Testing

@testable import PlayerFeature

/// The header read. The model starts it once `play(_:)` has returned and runs it off the main actor, so a test has to
/// be able to say when it begins, hold it, and wait for it to end. It waits on `PlayerModel.infoTask`, which is why
/// this suite imports the module with `@testable` and `PlayerModelTests` does not.
///
/// Nothing here sleeps or polls. A read that a test holds sits inside the loader until the test lets it go, and the
/// test knows it is there because the loader says so.
///
/// A held read is a semaphore wait that keeps one thread of the pool the tests run on until its test lets it go. The
/// suite runs one test at a time, as `AGENTS.md` asks of such tests, so it never parks more than one thread.
@Suite(.serialized)
struct PlayerModelInfoTests {
    private let engine = FakePlaybackEngine(duration: 10)
    private let ticker = ManualTicker()
    private let loader = ControlledLoader()
    private let model: PlayerModel
    private let a = URL(fileURLWithPath: "/music/a.wav")
    private let b = URL(fileURLWithPath: "/music/b.wav")

    init() {
        let loader = loader
        model = PlayerModel(engine: engine, ticker: ticker, loadInfo: { loader.read($0) })
    }

    // MARK: Arriving

    @Test(.timeLimit(.minutes(1)))
    func infoArrivesAfterPlayReturns() async {
        model.play(a)

        #expect(model.info == nil)

        await model.infoTask?.value

        #expect(model.info == ControlledLoader.info(for: a))
        #expect(loader.readsOnTheMainThread == [false], "The header must not be read on the main thread.")
    }

    @Test(.timeLimit(.minutes(1)))
    func aNewFileDoesNotShowTheLastFilesHeader() async {
        model.play(a)
        await model.infoTask?.value
        #expect(model.info == ControlledLoader.info(for: a))

        model.play(b)

        #expect(model.info == nil)

        await model.infoTask?.value

        #expect(model.info == ControlledLoader.info(for: b))
    }

    @Test(.timeLimit(.minutes(1)))
    func aFileWhoseHeaderCannotBeReadStillPlays() async {
        let model = PlayerModel(engine: engine, ticker: ticker, loadInfo: { _ in nil })

        let started = model.play(a)
        await model.infoTask?.value

        #expect(started)
        #expect(model.status == .playing)
        #expect(model.duration == 10)
        #expect(model.info == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFileThatCannotBePlayedLeavesNoHeaderBehind() async {
        model.play(a)
        await model.infoTask?.value
        #expect(model.info == ControlledLoader.info(for: a))
        engine.failingURLs = [b]

        let started = model.play(b)

        #expect(!started)
        #expect(model.info == nil)
        #expect(model.infoTask == nil)
    }

    // MARK: Late

    /// Skipping through a list starts a read for each file, and the files that were passed over have no use for theirs.
    /// A read that is replaced before it begins never opens its file.
    @Test(.timeLimit(.minutes(1)))
    func aFileSkippedBeforeItsReadBeganIsNeverRead() async throws {
        model.play(a)
        let readOfA = try #require(model.infoTask)

        model.play(b)
        await readOfA.value
        await model.infoTask?.value

        #expect(loader.urlsRead == [b])
        #expect(model.info == ControlledLoader.info(for: b))
    }

    @Test(.timeLimit(.minutes(1)))
    func lateInfoForAnotherFileIsDropped() async throws {
        loader.hold(a)
        model.play(a)
        await loader.waitForAHeldRead()
        let readOfA = try #require(model.infoTask)

        model.play(b)
        await model.infoTask?.value
        #expect(model.info == ControlledLoader.info(for: b))

        loader.release(a)
        await readOfA.value

        #expect(model.info == ControlledLoader.info(for: b))
    }

    @Test(.timeLimit(.minutes(1)))
    func lateInfoAfterStopIsDropped() async throws {
        loader.hold(a)
        model.play(a)
        await loader.waitForAHeldRead()
        let readOfA = try #require(model.infoTask)

        model.stop()
        loader.release(a)
        await readOfA.value

        #expect(model.info == nil)
        #expect(model.status == .idle)
    }

    @Test(.timeLimit(.minutes(1)))
    func lateInfoAfterAFailureIsDropped() async throws {
        loader.hold(a)
        model.play(a)
        await loader.waitForAHeldRead()
        let readOfA = try #require(model.infoTask)

        engine.simulateFailure()
        loader.release(a)
        await readOfA.value

        #expect(model.info == nil)
        #expect(model.status == .idle)
    }

    @Test(.timeLimit(.minutes(1)))
    func aHeaderThatArrivedIsForgottenOnStop() async {
        model.play(a)
        await model.infoTask?.value
        #expect(model.info == ControlledLoader.info(for: a))

        model.stop()

        #expect(model.info == nil)
    }

    // MARK: Previews

    @Test(.timeLimit(.minutes(1)))
    func infoSetByHandIsNotReplacedByARead() async throws {
        loader.hold(a)
        model.play(a)
        await loader.waitForAHeldRead()
        let readOfA = try #require(model.infoTask)
        let shown = ControlledLoader.info(for: b)

        model.showInfo(shown)
        loader.release(a)
        await readOfA.value

        #expect(model.info == shown)
    }
}

/// The `loadInfo` of these tests. It answers with a header that names the file it was asked about, notes whether it ran
/// on the main thread, and holds the read of a file the test has asked it to hold until the test lets that read go.
private nonisolated final class ControlledLoader: Sendable {
    /// The header the loader returns for `url`. It carries the file's name, so a test can tell whose header it has.
    static func info(for url: URL) -> AudioFileInfo {
        AudioFileInfo(
            duration: 10,
            sampleRate: 44_100,
            channelCount: 2,
            formatName: url.lastPathComponent,
            bitDepth: nil,
        )
    }

    private let gates = Mutex<[URL: DispatchSemaphore]>([:])
    private let threads = Mutex<[Bool]>([])
    private let urls = Mutex<[URL]>([])
    private let heldReads: AsyncStream<Void>
    private let announceHeldRead: AsyncStream<Void>.Continuation

    init() {
        (heldReads, announceHeldRead) = AsyncStream.makeStream(of: Void.self)
    }

    /// For each read so far, whether it ran on the main thread.
    var readsOnTheMainThread: [Bool] {
        threads.withLock { $0 }
    }

    /// The files that have been read, in the order the reads began.
    var urlsRead: [URL] {
        urls.withLock { $0 }
    }

    /// Makes the read of `url` wait inside the loader until `release(_:)`.
    func hold(_ url: URL) {
        gates.withLock { $0[url] = DispatchSemaphore(value: 0) }
    }

    /// Lets the read of `url` go on. It may be called before the read has begun, and the read then does not wait.
    func release(_ url: URL) {
        gates.withLock { $0[url] }?.signal()
    }

    /// Returns once a read that was asked to wait is inside the loader, waiting.
    func waitForAHeldRead() async {
        var reads = heldReads.makeAsyncIterator()
        await reads.next()
    }

    func read(_ url: URL) -> AudioFileInfo? {
        threads.withLock { $0.append(Thread.isMainThread) }
        urls.withLock { $0.append(url) }
        if let gate = gates.withLock({ $0[url] }) {
            announceHeldRead.yield()
            // A test lets the read go. The limit is only there so that a test that fails first does not leave this
            // thread waiting for good.
            _ = gate.wait(timeout: .now() + 10)
        }
        return Self.info(for: url)
    }
}
