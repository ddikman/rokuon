// PreviewRenderer: a development tool, not part of the app. It renders the UI scenes to PNG files so a change can be
// looked at without a screen.
//
//     swift run PreviewRenderer <output-dir> [filter]
//
// Renders every scene whose name contains `filter` (all of them when it is left out) to `<output-dir>/<name>.png`,
// prints one line per file written, and exits non-zero if a scene fails or the filter matches nothing.
// Exit codes: 0 done, 1 a scene failed or nothing matched, 2 wrong usage.

import AppKit
import Foundation

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard (1...2).contains(arguments.count) else {
    printError("usage: PreviewRenderer <output-dir> [filter]")
    exit(2)
}

var outputDirectory = arguments[0]
while outputDirectory.count > 1 && outputDirectory.hasSuffix("/") {
    outputDirectory.removeLast()
}
let filter = arguments.count == 2 ? arguments[1] : ""

let allScenes = SceneRegistry.all
let duplicates = Dictionary(grouping: allScenes, by: \.name).filter { $0.value.count > 1 }.keys.sorted()
guard duplicates.isEmpty else {
    printError("two scenes are named \(duplicates.joined(separator: ", ")); every scene name must be unique")
    exit(1)
}

let scenes = allScenes.filter { filter.isEmpty || $0.name.contains(filter) }
guard !scenes.isEmpty else {
    printError("no scene name contains \"\(filter)\". Scenes: \(allScenes.map(\.name).joined(separator: ", "))")
    exit(1)
}

do {
    try FileManager.default.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)
} catch {
    printError("could not create \(outputDirectory): \(error.localizedDescription)")
    exit(1)
}

Renderer.prepare()

var failed = false
for scene in scenes {
    let path = "\(outputDirectory)/\(scene.name).png"
    do {
        try Renderer.png(of: scene).write(to: URL(fileURLWithPath: path))
        print(path)
    } catch {
        printError("failed: \(scene.name): \(error)")
        failed = true
    }
}
exit(failed ? 1 : 0)
