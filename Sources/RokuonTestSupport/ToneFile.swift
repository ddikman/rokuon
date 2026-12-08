import AVFoundation
import Foundation

/// Writes short sine-wave files in every format Rokuon reads or converts, so tests need no committed audio beyond
/// the lossy files in `Fixture`. Writing a file is silent: nothing here plays sound.
public enum ToneFile {
    public enum Kind: Sendable, CaseIterable {
        case wav16, wav24, aiff16, m4aAAC, appleLossless16, appleLossless24, flac16, flac24
    }

    private static let frequency = 440.0
    private static let level = -12.0  // dBFS
    private static let chunkFrames = 16_384

    /// Writes a 440 Hz sine at -12 dBFS, the same on every channel, and returns the file's URL: `<name>.<extension>`
    /// in `directory`, with the extension the kind needs (`wav`, `aiff`, `m4a` or `flac`). A file already there is
    /// replaced. The file is complete when this returns.
    public static func make(
        _ kind: Kind = .wav16,
        duration: TimeInterval = 1.0,
        sampleRate: Double = 44_100,
        channels: Int = 1,
        named name: String = "tone",
        in directory: URL,
    ) throws -> URL {
        let url = directory.appendingPathComponent("\(name).\(kind.fileExtension)")
        let file = try AVAudioFile(
            forWriting: url,
            settings: kind.settings(sampleRate: sampleRate, channels: channels),
            commonFormat: kind.clientFormat,
            interleaved: false,
        )
        let capacity = AVAudioFrameCount(chunkFrames)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity) else {
            throw ToneFileError.bufferUnavailable
        }

        // Written in chunks, so a long tone never needs all of its samples in memory at once.
        let totalFrames = Int((duration * sampleRate).rounded())
        var firstFrame = 0
        while firstFrame < totalFrames {
            let count = min(chunkFrames, totalFrames - firstFrame)
            buffer.frameLength = AVAudioFrameCount(count)
            try fillWithSine(buffer, firstFrame: firstFrame, sampleRate: sampleRate)
            try file.write(from: buffer)
            firstFrame += count
        }
        file.close()
        return url
    }

    private static func fillWithSine(_ buffer: AVAudioPCMBuffer, firstFrame: Int, sampleRate: Double) throws {
        let frames = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        let amplitude = pow(10, level / 20)
        let radiansPerFrame = 2 * Double.pi * frequency / sampleRate

        func sample(_ frame: Int) -> Double {
            amplitude * sin(radiansPerFrame * Double(firstFrame + frame))
        }

        if let data = buffer.int16ChannelData {
            for frame in 0..<frames {
                let value = Int16((sample(frame) * Double(Int16.max)).rounded())
                for channel in 0..<channels {
                    data[channel][frame] = value
                }
            }
        } else if let data = buffer.floatChannelData {
            for frame in 0..<frames {
                let value = Float(sample(frame))
                for channel in 0..<channels {
                    data[channel][frame] = value
                }
            }
        } else {
            throw ToneFileError.bufferUnavailable
        }
    }
}

private enum ToneFileError: Error {
    case bufferUnavailable
}

extension ToneFile.Kind {
    fileprivate var fileExtension: String {
        switch self {
        case .wav16, .wav24: "wav"
        case .aiff16: "aiff"
        case .m4aAAC, .appleLossless16, .appleLossless24: "m4a"
        case .flac16, .flac24: "flac"
        }
    }

    /// The format the sine is generated in. The FLAC encoder takes its bit depth from it, not from the settings, so
    /// 16-bit FLAC needs 16-bit integers; 24-bit FLAC gets 24 bits from floats.
    fileprivate var clientFormat: AVAudioCommonFormat {
        switch self {
        case .wav16, .aiff16, .appleLossless16, .flac16: .pcmFormatInt16
        case .wav24, .m4aAAC, .appleLossless24, .flac24: .pcmFormatFloat32
        }
    }

    fileprivate func settings(sampleRate: Double, channels: Int) -> [String: Any] {
        let kindSettings: [String: Any]
        switch self {
        case .wav16: kindSettings = Self.pcmSettings(bitDepth: 16, bigEndian: false)
        case .wav24: kindSettings = Self.pcmSettings(bitDepth: 24, bigEndian: false)
        case .aiff16: kindSettings = Self.pcmSettings(bitDepth: 16, bigEndian: true)
        case .m4aAAC: kindSettings = [AVFormatIDKey: kAudioFormatMPEG4AAC]
        case .appleLossless16: kindSettings = [AVFormatIDKey: kAudioFormatAppleLossless, AVEncoderBitDepthHintKey: 16]
        case .appleLossless24: kindSettings = [AVFormatIDKey: kAudioFormatAppleLossless, AVEncoderBitDepthHintKey: 24]
        case .flac16, .flac24: kindSettings = [AVFormatIDKey: kAudioFormatFLAC]
        }
        let shared: [String: Any] = [AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: channels]
        return shared.merging(kindSettings) { _, kindValue in kindValue }
    }

    private static func pcmSettings(bitDepth: Int, bigEndian: Bool) -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: bitDepth,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: bigEndian,
            AVLinearPCMIsNonInterleaved: false,
        ]
    }
}
