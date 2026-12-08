import AVFoundation
import Foundation
import RokuonCore
import os

private nonisolated let logger = Logger.rokuon("ConverterFeature")

/// Converts a file with Core Audio. The source is read and the new file written in chunks, so a two-hour file is never
/// in memory at once, and all of it happens off the main actor.
///
/// **The name is claimed first.** Before any audio is written the destination is created empty with `O_CREAT | O_EXCL`,
/// which fails if anything is there, a file or a link. Two writers cannot both get one free name, and a file that
/// somebody already has is never touched. `AVAudioFile` would replace it without asking, so the check must come first.
/// From the moment the claim succeeds the file is this call's own. That is the only case in which it is deleted again,
/// when the call fails or is cancelled; a claim that fails deletes nothing.
public nonisolated struct AudioFileConversionEngine: ConversionEngine {
    public init() {}

    /// Awaited from the main actor this would run on the main actor, because a `nonisolated async` function runs on its
    /// caller's actor. The work is therefore in `run`, which is `@concurrent`.
    public func convert(
        _ source: URL,
        to format: ConversionFormat,
        destination: URL,
        progress: @escaping @Sendable (Double) -> Void,
    ) async throws {
        try await Self.run(source, to: format, destination: destination, progress: progress)
    }

    // MARK: Running

    @concurrent
    private static func run(
        _ source: URL,
        to format: ConversionFormat,
        destination: URL,
        progress: @escaping @Sendable (Double) -> Void,
    ) async throws {
        try Task.checkCancellation()
        let sourceName = source.lastPathComponent

        let info = try loadInfo(of: source)
        let plan = ConversionPlan.make(for: format, source: info)
        guard canWrite(format, channelCount: plan.channelCount) else {
            throw ConversionError.unsupportedLayout(sourceName)
        }

        let recipe = OutputRecipe(format: format, plan: plan)
        let input = try openSource(source, as: recipe.clientFormat)
        let settings = try recipe.settings(forSourceFormat: input.processingFormat, sourceName: sourceName)

        try claim(destination)
        do {
            try copy(
                input,
                to: destination,
                settings: settings,
                clientFormat: recipe.clientFormat,
                sourceName: sourceName,
                progress: progress,
            )
        } catch {
            removeOutput(at: destination)
            throw error
        }
    }

    /// Whether `format` can be written with this many channels. Only WAV and AIFF take more than two: their files keep
    /// the source's channel layout as it is. The others would write the channels in an order the file does not say, or
    /// a file that cannot be opened again, so they are refused before anything is created.
    private static func canWrite(_ format: ConversionFormat, channelCount: Int) -> Bool {
        switch format {
        case .wav, .aiff: channelCount >= 1
        case .m4aAAC, .appleLossless, .flac: (1...2).contains(channelCount)
        }
    }

    private static func loadInfo(of source: URL) throws -> AudioFileInfo {
        let info: AudioFileInfo
        do {
            info = try AudioFileInfo.load(from: source)
        } catch {
            throw ConversionError.unreadableSource(source.lastPathComponent)
        }
        guard info.sampleRate > 0, info.channelCount > 0 else {
            throw ConversionError.unreadableSource(source.lastPathComponent)
        }
        return info
    }

    /// Opens the source so that it is read in the same sample type the output is written in. Nothing is converted on the
    /// way unless the two sample rates differ.
    private static func openSource(_ source: URL, as clientFormat: AVAudioCommonFormat) throws -> AVAudioFile {
        do {
            return try AVAudioFile(forReading: source, commonFormat: clientFormat, interleaved: false)
        } catch {
            logger.error("Couldn't open \(source.lastPathComponent): \(String(describing: error), privacy: .public)")
            throw ConversionError.unreadableSource(source.lastPathComponent)
        }
    }

    // MARK: Claiming and removing the output

    /// Creates the destination, empty, and fails if there is anything at that name already.
    private static func claim(_ destination: URL) throws {
        let name = destination.lastPathComponent
        let descriptor = destination.withUnsafeFileSystemRepresentation { path -> Int32 in
            guard let path else { return -1 }
            return open(path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
        }
        guard descriptor >= 0 else {
            logger.error("Couldn't create \(name): errno \(errno, privacy: .public)")
            throw ConversionError.writeFailed(name)
        }
        close(descriptor)
    }

    /// Removes the file this call claimed. Only called after a successful `claim`.
    private static func removeOutput(at destination: URL) {
        do {
            try FileManager.default.removeItem(at: destination)
        } catch {
            logger.error(
                "Couldn't remove \(destination.lastPathComponent): \(String(describing: error), privacy: .public)"
            )
        }
    }

    // MARK: Copying

    private static func copy(
        _ input: AVAudioFile,
        to destination: URL,
        settings: [String: Any],
        clientFormat: AVAudioCommonFormat,
        sourceName: String,
        progress: @Sendable (Double) -> Void,
    ) throws {
        let destinationName = destination.lastPathComponent
        let output: AVAudioFile
        do {
            output = try AVAudioFile(
                forWriting: destination,
                settings: settings,
                commonFormat: clientFormat,
                interleaved: false,
            )
        } catch {
            logger.error("Couldn't write \(destinationName): \(String(describing: error), privacy: .public)")
            throw ConversionError.writeFailed(destinationName)
        }

        let chunks = try ChunkReader(input: input, output: output, sourceName: sourceName)
        let totalFrames = input.length
        var reportedPercent = 0
        while true {
            try Task.checkCancellation()
            guard let chunk = try chunks.next() else { break }
            do {
                try output.write(from: chunk)
            } catch {
                logger.error("Couldn't write \(destinationName): \(String(describing: error), privacy: .public)")
                throw ConversionError.writeFailed(destinationName)
            }
            // Short of the end, so the total is more than zero. A report is a job for whoever listens, and a long file has
            // thousands of chunks, so it is made when the whole percent goes up, at most 99 times. The last report, 1, is
            // made once the file is finished.
            if input.framePosition < totalFrames {
                let fraction = Double(input.framePosition) / Double(totalFrames)
                if Int(fraction * 100) > reportedPercent {
                    reportedPercent = Int(fraction * 100)
                    progress(fraction)
                }
            }
        }

        try Task.checkCancellation()
        output.close()
        try checkItReads(destination, sourceHadAudio: totalFrames > 0, sourceName: sourceName)
        progress(1)
    }

    /// Opens the finished file again. A writer that says nothing can still leave a file that does not work: Apple's FLAC
    /// writer leaves only a header, which no reader opens, when the source is very short. Where the limit lies is the
    /// platform's business and may differ elsewhere, so it is not assumed: every output is opened, and one that does not
    /// open, or holds no audio although the source did, is a failed conversion. It is removed by the caller, as any
    /// other failure is.
    private static func checkItReads(_ destination: URL, sourceHadAudio: Bool, sourceName: String) throws {
        let written: AVAudioFile
        do {
            written = try AVAudioFile(forReading: destination)
        } catch {
            logger.error(
                "\(destination.lastPathComponent) cannot be read back: \(String(describing: error), privacy: .public)"
            )
            throw ConversionError.conversionFailed(sourceName)
        }
        guard written.length > 0 || !sourceHadAudio else {
            logger.error("\(destination.lastPathComponent) holds no audio although \(sourceName) does")
            throw ConversionError.conversionFailed(sourceName)
        }
    }
}
