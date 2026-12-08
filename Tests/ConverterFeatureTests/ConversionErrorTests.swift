import ConverterFeature
import Testing

struct ConversionErrorTests {
    /// What the person reads beside a file's name in the details of a failed conversion.
    @Test(
        arguments: [
            (ConversionError.unreadableSource("take 1.mp3"), "Couldn't open take 1.mp3."),
            (.unsupportedLayout("take 1.mp3"), "take 1.mp3 has more channels than this format supports."),
            (.writeFailed("take 1.wav"), "Couldn't write take 1.wav. Check that the disk has space."),
            (.conversionFailed("take 1.mp3"), "Couldn't convert take 1.mp3."),
        ]
    )
    func everyErrorNamesTheFileInPlainWords(error: ConversionError, message: String) {
        #expect(error.errorDescription == message)
    }
}
