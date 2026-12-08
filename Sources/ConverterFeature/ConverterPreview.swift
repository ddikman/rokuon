import Foundation

extension ConverterModel {
    /// A model that shows `status` and converts nothing real, for the preview renderer and the app's preview factory.
    ///
    /// It is backed by the fake engine, which here holds every conversion it is given: asking this model to convert
    /// something shows it running and writes nothing, and Cancel still ends it. No real folder is ever touched.
    public static func preview(_ status: Status) -> ConverterModel {
        ConverterModel(
            engine: previewEngine(),
            fallbackDirectory: { throw CocoaError(.fileWriteNoPermission) },
            status: status,
        )
    }

    /// The engine behind a preview: the fake, holding every conversion, so that nothing is ever written.
    private static func previewEngine() -> FakeConversionEngine {
        let engine = FakeConversionEngine()
        engine.holdsUntilReleased = true
        return engine
    }
}
