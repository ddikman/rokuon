import Foundation

/// The file format a recording is saved in. The raw value is what the app remembers between launches.
public nonisolated enum RecordingFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    /// 16-bit linear PCM at the microphone's own sample rate and channel count. The default.
    case wav
    /// AAC-LC at 128 kbps mono or 192 kbps stereo, with the sample rate capped at 48 kHz.
    case m4a

    public var id: String { rawValue }

    /// The name shown in the recording options menu.
    public var displayName: String {
        switch self {
        case .wav: "WAV"
        case .m4a: "M4A"
        }
    }

    /// The file name extension, without the dot.
    public var fileExtension: String {
        switch self {
        case .wav: "wav"
        case .m4a: "m4a"
        }
    }
}
