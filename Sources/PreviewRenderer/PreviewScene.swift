import SwiftUI

/// One picture of the UI: a name, a size in points and a way to build the view.
///
/// The name is the file name (`<name>.png`) and what the command line filters on, so it stays unique, lower-case and
/// hyphenated, starting with the module: `design-system-gallery`, `library-empty`.
struct PreviewScene {
    let name: String
    let size: CGSize
    let view: () -> AnyView
}
