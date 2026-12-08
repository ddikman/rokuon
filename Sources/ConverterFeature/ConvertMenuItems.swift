import SwiftUI

/// One menu item per output format, for the "Convert To" menu of the context menu and the File menu. It is menu content:
/// the caller puts it inside `Menu("Convert To") { ConvertMenuItems(sources: urls, model: model) }`.
///
/// Every item queues `sources` for conversion to its format. With nothing selected they are all disabled.
public struct ConvertMenuItems: View {
    private let sources: [URL]
    private let model: ConverterModel

    public init(sources: [URL], model: ConverterModel) {
        self.sources = sources
        self.model = model
    }

    public var body: some View {
        ForEach(ConversionFormat.allCases) { format in
            Button(format.displayName) {
                model.convert(sources, to: format)
            }
            .disabled(sources.isEmpty)
        }
    }
}
