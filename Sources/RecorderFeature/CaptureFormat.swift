import AVFoundation

/// The sample rate and channel count a recording is written at, as far as the microphone says what it offers.
nonisolated struct CaptureFormat: Equatable, Sendable {
    /// The rate used when the microphone does not say: the one the built-in microphones run at.
    static let fallbackSampleRate = 48_000.0

    let sampleRate: Double
    let channels: Int

    /// - Parameters:
    ///   - sampleRate: The microphone's own rate. One that is missing or is not a rate gets the fallback. Any other
    ///     rate is kept, however odd or fast: `CaptureSettings` moves it to one AAC has when the format is M4A.
    ///   - channels: The microphone's own channel count, from one to two. A recording is mono or stereo: more
    ///     channels need a channel layout in the settings, which they do not carry, and AVFoundation cannot describe
    ///     such a format from them.
    init(sampleRate: Double?, channels: Int?) {
        if let sampleRate, sampleRate.isFinite, sampleRate > 0 {
            self.sampleRate = sampleRate
        } else {
            self.sampleRate = Self.fallbackSampleRate
        }
        self.channels = min(max(channels ?? 1, 1), 2)
    }

    /// From the format an input port reports, when it reports one.
    init(port: AVCaptureInput.Port?) {
        var sampleRate: Double?
        var channels: Int?
        if let description = port?.formatDescription,
            let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee
        {
            sampleRate = basic.mSampleRate
            channels = Int(basic.mChannelsPerFrame)
        }
        self.init(sampleRate: sampleRate, channels: channels)
    }
}
