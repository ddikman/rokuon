import ConverterFeature
import SwiftUI

/// The scenes of `ConverterFeature`: the status strip while a conversion runs, when it is done, and when some files
/// failed. Menus and popovers are drawn by the system and cannot be rendered offscreen, so the "Convert To" menu and
/// the details of the failures have no scene.
enum ConverterScenes {
    static var all: [PreviewScene] {
        [
            scene("converter-running", status: .running(running)),
            scene("converter-finished", status: .finished(finished)),
            scene("converter-failures", status: .finished(failures)),
        ]
    }

    private static func scene(_ name: String, status: ConverterModel.Status) -> PreviewScene {
        PreviewScene(
            name: name,
            size: CGSize(width: 400, height: 120),
            view: {
                // At the bottom of the canvas, where the strip sits in the window, above the footer.
                AnyView(
                    ConversionStatusBar(model: .preview(status), onReveal: { _ in })
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                )
            },
        )
    }

    private static let running = ConverterModel.Progress(
        index: 2,
        total: 5,
        fileName: "stole-money.wav",
        fraction: 0.4,
    )

    private static let finished = ConverterModel.Summary(
        converted: urls(["take 1.flac", "take 2.flac", "take 3.flac", "take 4.flac", "take 5.flac"]),
        failures: [],
        wasCancelled: false,
        usedFallbackFolder: false,
    )

    private static let failures = ConverterModel.Summary(
        converted: urls(["take 1.flac", "take 3.flac", "take 5.flac"]),
        failures: [
            ConverterModel.Failure(
                source: URL(fileURLWithPath: "/Music/take 2.mp3"),
                reason: "Couldn't open take 2.mp3.",
            ),
            ConverterModel.Failure(
                source: URL(fileURLWithPath: "/Music/take 4.ogg"),
                reason: "Couldn't open take 4.ogg.",
            ),
        ],
        wasCancelled: false,
        usedFallbackFolder: false,
    )

    private static func urls(_ names: [String]) -> [URL] {
        names.map { URL(fileURLWithPath: "/Music/\($0)") }
    }
}
