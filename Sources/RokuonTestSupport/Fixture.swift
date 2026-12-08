import Foundation

/// A committed fixture is missing from the test support bundle.
public enum FixtureError: Error, Equatable {
    case missing(String)
}

/// The lossy files macOS can decode but not encode, so `ToneFile` cannot make them. Each is one second of a 440 Hz
/// sine, committed in `Resources/` (ffmpeg made them once; it is not a build or test dependency):
///
///     ffmpeg -f lavfi -i "sine=frequency=440:duration=1" -ac 1 -ar 44100 -c:a libmp3lame -b:a 64k tone.mp3
///     ffmpeg -f lavfi -i "sine=frequency=440:duration=1" -ac 2 -ar 44100 -c:a vorbis -strict -2 tone.ogg
///     ffmpeg -f lavfi -i "sine=frequency=440:duration=1" -ac 1 -ar 48000 -c:a libopus -b:a 32k tone.opus
///
/// Each getter throws `FixtureError.missing(name)` when the file is absent, so call sites write `try Fixture.mp3`.
public enum Fixture {
    /// MP3, mono, 44.1 kHz.
    public static var mp3: URL {
        get throws { try resource("tone", extension: "mp3") }
    }

    /// Ogg Vorbis, stereo, 44.1 kHz.
    public static var oggVorbis: URL {
        get throws { try resource("tone", extension: "ogg") }
    }

    /// Opus in an Ogg container, mono, 48 kHz.
    public static var opus: URL {
        get throws { try resource("tone", extension: "opus") }
    }

    private static func resource(_ name: String, extension fileExtension: String) throws -> URL {
        guard let url = Bundle.module.url(forResource: name, withExtension: fileExtension, subdirectory: "Resources")
        else {
            throw FixtureError.missing("\(name).\(fileExtension)")
        }
        return url
    }
}
