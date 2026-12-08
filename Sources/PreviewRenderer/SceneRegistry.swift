/// Every scene there is, gathered from the per-module lists in `Scenes+<Module>.swift`.
enum SceneRegistry {
    static var all: [PreviewScene] {
        DesignSystemScenes.all
            + LibraryScenes.all
            + PlayerScenes.all
            + RecorderScenes.all
            + ConverterScenes.all
            + AppScenes.all
    }
}
