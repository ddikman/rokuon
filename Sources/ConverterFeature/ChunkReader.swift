import AVFoundation
import Foundation
import RokuonCore
import os

private nonisolated let logger = Logger.rokuon("ConverterFeature")

/// Hands out a source's audio one chunk at a time, in the format the output file takes, so every chunk can be written
/// as it is. When the two sample rates differ the audio is resampled on the way.
///
/// Both buffers are made from the processing format of the file they are read into or written from, and Core Audio
/// raises an exception, which Swift cannot catch, when a buffer's format does not match. Making them this way is what
/// rules that out.
nonisolated final class ChunkReader {
    /// The frames read and written at a time.
    static let chunkFrames: AVAudioFrameCount = 32_768

    private let input: AVAudioFile
    private let sourceName: String
    private let readBuffer: AVAudioPCMBuffer
    private let resampling: Resampling?
    private var inputEnded = false
    private var finished = false

    /// What is needed when the sample rate changes: AAC tops out at 48 kHz, and its encoder takes only some rates.
    private struct Resampling {
        let converter: AVAudioConverter
        let buffer: AVAudioPCMBuffer
    }

    init(input: AVAudioFile, output: AVAudioFile, sourceName: String) throws {
        self.input = input
        self.sourceName = sourceName
        guard
            let readBuffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: Self.chunkFrames)
        else {
            throw ConversionError.unreadableSource(sourceName)
        }
        self.readBuffer = readBuffer

        let inputFormat = input.processingFormat
        let outputFormat = output.processingFormat
        if inputFormat == outputFormat {
            resampling = nil
            return
        }

        // Neither of these can be provoked with a real file: Core Audio makes a converter between every pair of formats
        // the engine writes. They are a conversion that failed, not a file with too many channels.
        guard let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
            throw ConversionError.conversionFailed(sourceName)
        }
        let ratio = outputFormat.sampleRate / inputFormat.sampleRate
        let capacity = AVAudioFrameCount((Double(Self.chunkFrames) * ratio).rounded(.up)) + 64
        guard let buffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else {
            throw ConversionError.conversionFailed(sourceName)
        }
        resampling = Resampling(converter: converter, buffer: buffer)
    }

    /// The next chunk, valid until the next call, or `nil` when the audio is used up.
    func next() throws -> AVAudioPCMBuffer? {
        guard let resampling else {
            return try readChunk() ? readBuffer : nil
        }
        guard !finished else { return nil }

        var readFailure: Error?
        var conversionError: NSError?
        let status = resampling.converter.convert(to: resampling.buffer, error: &conversionError) { _, inputStatus in
            guard !inputEnded else {
                inputStatus.pointee = .endOfStream
                return nil
            }
            do {
                if try readChunk() {
                    inputStatus.pointee = .haveData
                    return readBuffer
                }
            } catch {
                readFailure = error
            }
            inputEnded = true
            inputStatus.pointee = .endOfStream
            return nil
        }

        if let readFailure { throw readFailure }
        switch status {
        case .error:
            let detail = conversionError?.logSummary ?? "no error given"
            logger.error("Couldn't convert \(self.sourceName): \(detail, privacy: .public)")
            throw ConversionError.conversionFailed(sourceName)
        case .endOfStream:
            finished = true
        case .haveData, .inputRanDry:
            break
        @unknown default:
            break
        }
        return resampling.buffer.frameLength > 0 ? resampling.buffer : nil
    }

    /// Reads up to a chunk into `readBuffer`. `false` at the end of the file, which is never read past: the length the
    /// file declares is where the audio is taken to end. A read that throws makes the source unreadable, however much
    /// of it came through. A file that stops short of its declared length does exactly that: it reads up to where it
    /// stops and then throws, and the conversion fails rather than ending early with what there was.
    private func readChunk() throws -> Bool {
        let remaining = input.length - input.framePosition
        guard remaining > 0 else { return false }
        let count = AVAudioFrameCount(min(Int64(readBuffer.frameCapacity), remaining))
        do {
            try input.read(into: readBuffer, frameCount: count)
        } catch {
            logger.error("Couldn't read \(self.sourceName): \(error.logSummary, privacy: .public)")
            throw ConversionError.unreadableSource(sourceName)
        }
        return readBuffer.frameLength > 0
    }
}
