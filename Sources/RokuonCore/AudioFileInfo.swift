import AVFoundation
import Foundation
import os

private let logger = Logger.rokuon("RokuonCore")

/// What the list, the player's header and the converter need to know about an audio file, read from the file itself.
public struct AudioFileInfo: Sendable, Equatable {
    public let duration: TimeInterval
    public let sampleRate: Double
    public let channelCount: Int
    /// `WAV`, `AIFF`, `CAF`, `MP3`, `AAC`, `Apple Lossless`, `FLAC`, `Ogg Vorbis` or `Opus`; for anything else, the
    /// file's extension in capitals.
    public let formatName: String
    /// The source bit depth of a lossless file, `nil` for a lossy one.
    public let bitDepth: Int?

    public init(duration: TimeInterval, sampleRate: Double, channelCount: Int, formatName: String, bitDepth: Int?) {
        self.duration = duration
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.formatName = formatName
        self.bitDepth = bitDepth
    }

    /// Whether the file keeps the source exactly, which is when it has a source bit depth.
    public var isLossless: Bool {
        bitDepth != nil
    }

    /// One line for the player's header: `MP3 · 44.1 kHz · Stereo`.
    public var summary: String {
        "\(formatName) · \(Self.kilohertz(sampleRate)) kHz · \(Self.channelName(channelCount))"
    }

    /// Opens the file and reads its format and length. Blocking, and slow for a long file whose format does not state
    /// its length, so call it off the main actor.
    ///
    /// Opening is also the check that macOS can decode the file: anything it cannot open throws
    /// `AudioFileError.unreadable`.
    public static func load(from url: URL) throws -> AudioFileInfo {
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            logger.error("Couldn't open \(url.lastPathComponent): \(String(describing: error), privacy: .public)")
            throw AudioFileError.unreadable(url.lastPathComponent)
        }

        let format = file.fileFormat
        let description = format.streamDescription.pointee
        return AudioFileInfo(
            duration: Double(file.length) / format.sampleRate,
            sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount),
            formatName: formatName(of: description, fileExtension: url.pathExtension),
            bitDepth: bitDepth(of: description),
        )
    }

    // MARK: Reading the format

    /// Core Audio's code for Vorbis (`vorb`). The SDK's headers have no constant for it.
    private static let vorbisFormatID: AudioFormatID = 0x766F_7262

    /// The depth reported for a lossless file that does not say.
    private static let fallbackBitDepth = 16

    /// The codec names the file. Linear PCM is only samples, so there the container's name is used.
    private static func formatName(of description: AudioStreamBasicDescription, fileExtension: String) -> String {
        switch description.mFormatID {
        case kAudioFormatLinearPCM:
            switch fileExtension.lowercased() {
            case "wav", "wave": "WAV"
            case "aif", "aiff", "aifc": "AIFF"
            case "caf": "CAF"
            default: fileExtension.uppercased()
            }
        case kAudioFormatMPEGLayer3: "MP3"
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2: "AAC"
        case kAudioFormatAppleLossless: "Apple Lossless"
        case kAudioFormatFLAC: "FLAC"
        case kAudioFormatOpus: "Opus"
        case vorbisFormatID: "Ogg Vorbis"
        default: fileExtension.uppercased()
        }
    }

    /// Linear PCM says its bits per channel. Apple Lossless and FLAC keep no sample size of their own, only the depth
    /// of the source, in the format flags. Every other format is lossy.
    private static func bitDepth(of description: AudioStreamBasicDescription) -> Int? {
        switch description.mFormatID {
        case kAudioFormatLinearPCM:
            description.mBitsPerChannel > 0 ? Int(description.mBitsPerChannel) : fallbackBitDepth
        case kAudioFormatAppleLossless, kAudioFormatFLAC:
            switch description.mFormatFlags {
            case kAppleLosslessFormatFlag_16BitSourceData: 16
            case kAppleLosslessFormatFlag_20BitSourceData: 20
            case kAppleLosslessFormatFlag_24BitSourceData: 24
            case kAppleLosslessFormatFlag_32BitSourceData: 32
            default: fallbackBitDepth
            }
        default:
            nil
        }
    }

    // MARK: Words

    /// 44.1, 48, 22.05: at most two decimals, none when they would be zero, and always a decimal point, whatever the
    /// user's region is set to.
    private static func kilohertz(_ sampleRate: Double) -> String {
        let style = FloatingPointFormatStyle<Double>.number
            .precision(.fractionLength(0...2))
            .locale(Locale(identifier: "en_US_POSIX"))
        return (sampleRate / 1000).formatted(style)
    }

    private static func channelName(_ channelCount: Int) -> String {
        switch channelCount {
        case 1: "Mono"
        case 2: "Stereo"
        default: "\(channelCount) ch"
        }
    }
}

/// An audio file could not be used. The message is what the person sees.
public enum AudioFileError: LocalizedError, Equatable, Sendable {
    /// macOS could not open the file. The name is the file's name, without its folder.
    case unreadable(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): "Couldn't open \(name)."
        }
    }
}
