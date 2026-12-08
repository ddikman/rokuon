import Foundation
import Observation
import RokuonCore
import os

private nonisolated let logger = Logger.rokuon("ConverterFeature")

/// The conversion queue and what the status strip shows about it.
///
/// Files are converted one at a time, in the order they were asked for. A request made while a batch is running joins
/// its queue, so the strip counts "2 of 5" over everything that is waiting. When the queue is empty the strip shows
/// what came of it, until the person dismisses it or asks for more.
///
/// The main actor stays free: each file's destination is worked out, and the engine runs, off it. Progress reports come
/// back from whichever thread the engine uses, and are applied only if they belong to the file that is being converted
/// at that moment.
@Observable
public final class ConverterModel {
    // MARK: What the status says

    /// Where a running batch stands.
    public nonisolated struct Progress: Equatable, Sendable {
        /// The file being converted, counting from 1.
        public let index: Int
        /// How many files the batch has so far. It grows when a request joins the queue.
        public let total: Int
        /// The name of the file being converted, as it is in the list.
        public let fileName: String
        /// Overall progress from 0 to 1: the files finished, plus the share of the current one, over the total.
        public let fraction: Double

        public init(index: Int, total: Int, fileName: String, fraction: Double) {
            self.index = index
            self.total = total
            self.fileName = fileName
            self.fraction = fraction
        }
    }

    /// A file that could not be converted, and why, in words for the person.
    public nonisolated struct Failure: Equatable, Sendable, Identifiable {
        public let source: URL
        public let reason: String
        public var id: URL { source }

        public init(source: URL, reason: String) {
            self.source = source
            self.reason = reason
        }
    }

    /// What a batch came to.
    public nonisolated struct Summary: Equatable, Sendable {
        /// The new files, in the order they were made. After a cancel these are the ones that were finished.
        public let converted: [URL]
        public let failures: [Failure]
        public let wasCancelled: Bool
        /// Whether a file went to the fallback folder because its own folder cannot be written to.
        public let usedFallbackFolder: Bool

        public init(converted: [URL], failures: [Failure], wasCancelled: Bool, usedFallbackFolder: Bool) {
            self.converted = converted
            self.failures = failures
            self.wasCancelled = wasCancelled
            self.usedFallbackFolder = usedFallbackFolder
        }

        /// "Converted 5 files", "Converted 3 of 5 files", "Couldn't convert 2 files" or "Conversion cancelled".
        public var headline: String {
            if wasCancelled { return "Conversion cancelled" }
            if failures.isEmpty { return "Converted \(Self.files(converted.count))" }
            if converted.isEmpty { return "Couldn't convert \(Self.files(failures.count))" }
            return "Converted \(converted.count) of \(converted.count + failures.count) files"
        }

        /// A second line, when there is something more to say.
        public var note: String? {
            usedFallbackFolder ? "Saved to Music/Rokuon/Converted because the original folder is read-only." : nil
        }

        private static func files(_ count: Int) -> String {
            count == 1 ? "1 file" : "\(count) files"
        }
    }

    public nonisolated enum Status: Equatable, Sendable {
        case idle
        case running(Progress)
        case finished(Summary)
    }

    public private(set) var status: Status

    public var isRunning: Bool {
        if case .running = status { true } else { false }
    }

    // MARK: Inside

    private nonisolated struct Request: Sendable {
        let source: URL
        let format: ConversionFormat
    }

    /// Everything that has been asked for since the queue last went quiet, and what has come of it so far.
    private struct Batch {
        var requests: [Request]
        /// The file being converted, counting from 0.
        var current = 0
        /// How far the current file has got, from 0 to 1.
        var currentFraction = 0.0
        var converted: [URL] = []
        var failures: [Failure] = []
        var usedFallbackFolder = false
    }

    @ObservationIgnored private let engine: any ConversionEngine
    @ObservationIgnored private let fallbackDirectory: @Sendable () throws -> URL
    @ObservationIgnored private var batch: Batch?
    @ObservationIgnored private var runner: Task<Void, Never>?
    /// Set from Cancel until the cancelled batch is over, so that requests in between wait for a new batch.
    @ObservationIgnored private var isCancelling = false
    /// What was asked for in that time. It starts a new batch once the cancelled one is over, unless Cancel is used again
    /// first, which drops it.
    @ObservationIgnored private var requestsMadeWhileCancelling: [Request] = []
    /// Every file that is converted gets a number nobody else has had. A progress report carries the number of the file
    /// it belongs to, and is only applied while that file is the current one.
    @ObservationIgnored private var lastJobNumber = 0
    @ObservationIgnored private var currentJobNumber: Int?

    // MARK: Making one

    public convenience init(engine: any ConversionEngine, fallbackDirectory: @escaping @Sendable () throws -> URL) {
        self.init(engine: engine, fallbackDirectory: fallbackDirectory, status: .idle)
    }

    /// For previews: a model that already shows `status` and has nothing behind it.
    init(engine: any ConversionEngine, fallbackDirectory: @escaping @Sendable () throws -> URL, status: Status) {
        self.engine = engine
        self.fallbackDirectory = fallbackDirectory
        self.status = status
    }

    /// The real thing: converts with Core Audio, and puts a file in `~/Music/Rokuon/Converted` when the folder it came
    /// from cannot be written to. That folder is made only when it is needed.
    public static func live() -> ConverterModel {
        ConverterModel(
            engine: AudioFileConversionEngine(),
            fallbackDirectory: { try RokuonDirectories.converted() },
        )
    }

    // MARK: Asking

    /// Queues `sources`, converted to `format`, behind whatever is already waiting. Nothing happens for an empty list.
    public func convert(_ sources: [URL], to format: ConversionFormat) {
        guard !sources.isEmpty else { return }
        let requests = sources.map { Request(source: $0, format: format) }
        if isCancelling {
            requestsMadeWhileCancelling.append(contentsOf: requests)
        } else if batch != nil {
            batch?.requests.append(contentsOf: requests)
            publishProgress()
        } else {
            start(requests)
        }
    }

    /// Stops the file that is being converted, which removes what it had written, and drops the files behind it. Files
    /// that were finished stay.
    ///
    /// A second Cancel, while the first is still winding up, also drops whatever was asked for since. Left alone, those
    /// requests would start a new batch, and an app that cancels and waits as it quits would wait for it.
    public func cancel() {
        guard let runner else { return }
        requestsMadeWhileCancelling = []
        guard !isCancelling else { return }
        isCancelling = true
        runner.cancel()
    }

    /// Clears the summary. Nothing happens while a conversion is running.
    public func dismiss() {
        if case .finished = status {
            status = .idle
        }
    }

    /// Returns once nothing is running: the queue is empty, or it was cancelled and has wound up. The app calls this
    /// after `cancel()` when it quits, so that no half-written file is left behind.
    public func waitUntilIdle() async {
        while let runner {
            await runner.value
        }
    }

    // MARK: Running the queue

    private func start(_ requests: [Request]) {
        batch = Batch(requests: requests)
        publishProgress()
        runner = Task { await run() }
    }

    private func run() async {
        while !Task.isCancelled, let (request, jobNumber) = beginNextFile() {
            await convertFile(request, jobNumber: jobNumber)
        }
        finish(wasCancelled: Task.isCancelled)
    }

    /// The file whose turn it is, with the number its progress reports will carry, or `nil` when the queue is empty.
    private func beginNextFile() -> (request: Request, jobNumber: Int)? {
        guard let batch, batch.current < batch.requests.count else { return nil }
        lastJobNumber += 1
        currentJobNumber = lastJobNumber
        self.batch?.currentFraction = 0
        publishProgress()
        return (batch.requests[batch.current], lastJobNumber)
    }

    private func convertFile(_ request: Request, jobNumber: Int) async {
        do {
            let destination = try await Self.destination(for: request, fallbackDirectory: fallbackDirectory)
            try Task.checkCancellation()
            try await engine.convert(
                request.source,
                to: request.format,
                destination: destination.url,
                progress: { [weak self] fraction in
                    // Any thread. Hop to the main actor; whether the report still counts is decided there.
                    Task { @MainActor in self?.receive(fraction, forJob: jobNumber) }
                },
            )
            batch?.converted.append(destination.url)
            if destination.usedFallback {
                batch?.usedFallbackFolder = true
            }
        } catch is CancellationError where Task.isCancelled {
            // Cancelled: no failure and nothing on disk. The loop in `run` sees the cancellation and stops.
        } catch {
            if !(error is ConversionError) {
                logger.error(
                    "Couldn't convert \(request.source.lastPathComponent): \(String(describing: error), privacy: .public)"
                )
            }
            let reason = Self.reason(for: error, source: request.source)
            batch?.failures.append(Failure(source: request.source, reason: reason))
        }
        currentJobNumber = nil
        batch?.current += 1
        batch?.currentFraction = 0
    }

    /// Works out where the file goes, off the main actor: it looks at folders, and may have to make one.
    @concurrent
    private static func destination(
        for request: Request,
        fallbackDirectory: @Sendable () throws -> URL,
    ) async throws -> ConversionDestination.Resolved {
        try ConversionDestination.resolve(
            source: request.source,
            format: request.format,
            fallbackDirectory: fallbackDirectory,
        )
    }

    /// What the person reads for a file that failed. An error that is not one of the engine's own is told the same way
    /// as a failed conversion, so the sentence is only written once.
    private static func reason(for error: Error, source: URL) -> String {
        let error = (error as? ConversionError) ?? .conversionFailed(source.lastPathComponent)
        return error.localizedDescription
    }

    /// Applies a progress report if it belongs to the file that is being converted. A late one, from a file that is done
    /// or from an earlier batch, finds another number current, or none, and is dropped. The share of one file never goes
    /// down, whatever order the reports are handed over in.
    private func receive(_ fraction: Double, forJob jobNumber: Int) {
        guard jobNumber == currentJobNumber, let current = batch?.currentFraction else { return }
        let share = min(max(fraction, 0), 1)
        guard share > current else { return }
        batch?.currentFraction = share
        publishProgress()
    }

    private func publishProgress() {
        guard let batch, batch.current < batch.requests.count else { return }
        let total = batch.requests.count
        status = .running(
            Progress(
                index: batch.current + 1,
                total: total,
                fileName: batch.requests[batch.current].source.lastPathComponent,
                fraction: (Double(batch.current) + batch.currentFraction) / Double(total),
            )
        )
    }

    /// Ends the batch with its summary, and starts the next one if requests were made while this one was cancelled.
    private func finish(wasCancelled: Bool) {
        if let batch {
            status = .finished(
                Summary(
                    converted: batch.converted,
                    failures: batch.failures,
                    wasCancelled: wasCancelled,
                    usedFallbackFolder: batch.usedFallbackFolder,
                )
            )
        }
        batch = nil
        runner = nil
        currentJobNumber = nil
        isCancelling = false
        if !requestsMadeWhileCancelling.isEmpty {
            let requests = requestsMadeWhileCancelling
            requestsMadeWhileCancelling = []
            start(requests)
        }
    }
}
