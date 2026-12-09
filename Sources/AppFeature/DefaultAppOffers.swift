import Foundation
import Observation
import RokuonCore
import os

private nonisolated let logger = Logger.rokuon("AppFeature")

/// The offers to make Rokuon the default app for a format, and the answers they were given. There is one offer per audio
/// format, one shows at a time, and each is answered once for good.
///
/// The files Finder opens come in through `consider(_:)`. A format becomes an offer when it is new to the person, which
/// is to say it has not been answered and is not waiting, and Rokuon does not open it by default already. The window
/// shows `current`, and its two buttons are `switchDefault()` and `leaveAsIs()`. Either answer is kept for the format,
/// in the preferences, and the format is never offered again. An offer that is still showing when the app quits was not
/// answered, so it is made again the next time Finder opens that format.
///
/// Changing the default is the registry's work, and it can take as long as the person does to answer macOS's
/// confirmation. Each request therefore runs in a task of its own that nothing else waits for: a confirmation that is
/// left unanswered never holds up the request for another format.
@Observable
public final class DefaultAppOffers {
    /// The preferences key the answers are kept under.
    private enum Key {
        /// The type identifiers of the formats that have been answered, as a list of strings.
        static let answeredTypes = "defaultApp.answeredTypes"
    }

    /// The offers that wait to be shown, in the order the files opened. The first is `current`, and a format is in it at
    /// most once.
    public private(set) var waiting: [DefaultAppOffer] = []

    /// The offer the window shows: the one that has waited longest, or `nil` when there is none.
    public var current: DefaultAppOffer? {
        waiting.first
    }

    @ObservationIgnored private let registry: any DefaultAppRegistry
    /// Where the answers are kept. `nil` remembers nothing, which is what a preview wants.
    @ObservationIgnored private let defaults: UserDefaults?
    /// The type identifiers of the formats that have been answered: read once when the model is made, and written back
    /// on each answer.
    @ObservationIgnored private var answered: Set<String>
    /// The tasks that ask macOS, one for each time `switchDefault()` was used. They run side by side, and are kept only
    /// so that a test can wait for them.
    @ObservationIgnored private var requests: [Task<Void, Never>] = []

    /// - Parameters:
    ///   - registry: What knows which app opens a format, and changes it: `FakeDefaultAppRegistry` in tests and previews.
    ///   - defaults: Where the answers are kept. `nil` remembers nothing, which is what a preview wants.
    public init(registry: any DefaultAppRegistry, defaults: UserDefaults?) {
        self.registry = registry
        self.defaults = defaults
        answered = Set(defaults?.stringArray(forKey: Key.answeredTypes) ?? [])
    }

    /// The offers over macOS and the person's own preferences. Switching the default changes the person's real
    /// settings, so nothing in a test or a preview calls this: only `AppModel.live()` does.
    public static func live() -> DefaultAppOffers {
        let registry = WorkspaceDefaultAppRegistry(
            appURL: Bundle.main.bundleURL,
            bundleIdentifier: Bundle.main.bundleIdentifier,
        )
        return DefaultAppOffers(registry: registry, defaults: .standard)
    }

    /// A model that holds `offers` and changes nothing outside itself, for previews: its registry is a fake and it keeps
    /// no preferences, so answering an offer leaves nothing behind.
    public static func preview(_ offers: [DefaultAppOffer]) -> DefaultAppOffers {
        let model = DefaultAppOffers(registry: FakeDefaultAppRegistry(), defaults: nil)
        model.waiting = offers
        return model
    }

    // MARK: Offering

    /// Looks at the formats of the files that opened, in order, and queues an offer for each format that qualifies. A
    /// format that has been answered, that already waits, or that Rokuon already opens by default gets none. Files of
    /// one format give one offer, however their extensions are written: `SONG.MP3` and `song.mp3` are one format, and
    /// so are `.aif` and `.aiff`.
    public func consider(_ urls: [URL]) async {
        for url in urls {
            guard let offer = DefaultAppOffer(fileAt: url), isNew(offer) else { continue }
            let opensByDefaultAlready = await registry.isDefault(for: offer.type)
            // Another call may have queued or answered the format while this one waited for the registry.
            guard !opensByDefaultAlready, isNew(offer) else { continue }
            waiting.append(offer)
        }
    }

    /// Whether the format has neither been answered nor been queued.
    private func isNew(_ offer: DefaultAppOffer) -> Bool {
        !answered.contains(offer.id) && !waiting.contains { $0.id == offer.id }
    }

    // MARK: Answering

    /// Keeps the answer, takes the offer that shows away, and asks macOS to make this copy of Rokuon the default app for
    /// its format. macOS may ask the person to confirm, and the request goes on until they have, which may be never;
    /// the next offer does not wait for it. The person sees nothing afterwards. The log says when the request returned,
    /// which does not prove that macOS made the change, and when it failed; a request that is still waiting says
    /// nothing. Does nothing when no offer shows.
    public func switchDefault() {
        guard let offer = current else { return }
        answer(offer)
        let type = offer.type
        let request = Task { [registry] in
            do {
                try await registry.makeDefault(for: type)
                logger.info("Default app request returned for \(type.identifier, privacy: .public)")
            } catch {
                logger.error(
                    "Couldn't make Rokuon the default app for \(type.identifier, privacy: .public): \(error.logSummary, privacy: .public)"
                )
            }
        }
        requests.append(request)
    }

    /// Keeps the answer and takes the offer that shows away. Nothing else happens: macOS is not asked. Does nothing when
    /// no offer shows.
    public func leaveAsIs() {
        guard let offer = current else { return }
        answer(offer)
    }

    /// Keeps the format as answered, and takes its offer away so that the next one shows.
    private func answer(_ offer: DefaultAppOffer) {
        answered.insert(offer.id)
        defaults?.set(answered.sorted(), forKey: Key.answeredTypes)
        waiting.removeAll { $0.id == offer.id }
    }

    // MARK: Work the model starts itself

    /// Returns once every request to macOS that `switchDefault()` started has ended, however it ended. Nothing in the app
    /// waits for them; tests do, to look at what the fake registry was asked.
    func waitForRequests() async {
        var awaited = 0
        while awaited < requests.count {
            await requests[awaited].value
            awaited += 1
        }
    }
}
