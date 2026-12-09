import Foundation
import RokuonTestSupport
import Testing
import UniformTypeIdentifiers
import os

@testable import AppFeature

/// A `DefaultAppOffers` over a fake registry and a preferences suite of its own, which `makeOffers()` builds again over
/// the same two, as a later launch of the app would.
///
/// The suite is named by a path inside a temporary folder of the test's own, as `AppHarness` does, so that nothing is
/// written to `~/Library/Preferences`. `tearDown` answers whatever the fake still holds, so that a test that stops
/// early leaves no request waiting, and removes the suite and the folder: `defer { harness.tearDown() }`.
private final class OffersHarness {
    let registry: FakeDefaultAppRegistry
    let defaults: UserDefaults

    private let preferences: TemporaryDirectory
    private let suiteName: String

    /// - Parameter defaultTypes: The identifiers of the types whose default app is Rokuon already.
    init(defaultTypes: Set<String> = []) throws {
        registry = FakeDefaultAppRegistry(defaultTypes: defaultTypes)
        preferences = try TemporaryDirectory()
        suiteName = preferences.url.appendingPathComponent("preferences").path
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    /// A model over the same registry and preferences. Making a second one stands for quitting and starting the app.
    func makeOffers() -> DefaultAppOffers {
        DefaultAppOffers(registry: registry, defaults: defaults)
    }

    func tearDown() {
        registry.answerHeld()
        defaults.removePersistentDomain(forName: suiteName)
        preferences.remove()
    }
}

/// The offers and the answers: which formats are asked about, one at a time, and that an answer is the last word. None of
/// it reaches macOS, because every model here sits over the fake registry.
@Suite(.timeLimit(.minutes(1)))
struct DefaultAppOffersTests {
    private let mp3 = URL(fileURLWithPath: "/Music/a.mp3")
    private let wav = URL(fileURLWithPath: "/Music/a.wav")
    private let aif = URL(fileURLWithPath: "/Music/a.aif")
    private let aiff = URL(fileURLWithPath: "/Music/b.aiff")

    /// Where the answers are kept. A later version has to read what this one wrote, so the key is pinned here.
    private let answeredKey = "defaultApp.answeredTypes"

    // MARK: The format a file stands for

    @Test func aFileNamesItsFormatByItsExtensionInCapitals() {
        let offer = DefaultAppOffer(fileAt: URL(fileURLWithPath: "/x/Song.mp3"))

        #expect(offer?.formatName == "MP3")
        #expect(offer?.type == .mp3)
        #expect(offer?.title == "Open MP3 files in Rokuon by default?")
    }

    @Test func onlyADeclaredAudioTypeIsAnOffer() {
        #expect(DefaultAppOffer(fileAt: URL(fileURLWithPath: "/x/a.zzqq")) == nil, "a dynamic type")
        #expect(DefaultAppOffer(fileAt: URL(fileURLWithPath: "/x/a.txt")) == nil, "not audio")
        #expect(DefaultAppOffer(fileAt: URL(fileURLWithPath: "/x/noextension")) == nil, "no extension")
    }

    // MARK: Which formats are offered

    @Test func aNewAudioFormatIsOffered() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        let offers = harness.makeOffers()

        await offers.consider([mp3])

        #expect(offers.current?.formatName == "MP3")
    }

    @Test func aFormatRokuonAlreadyOpensIsNotOffered() async throws {
        let harness = try OffersHarness(defaultTypes: ["public.mp3"])
        defer { harness.tearDown() }
        let offers = harness.makeOffers()

        await offers.consider([mp3])

        #expect(offers.current == nil)
    }

    @Test func offersComeOneAtATimeInTheOrderTheFilesOpened() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        let offers = harness.makeOffers()

        await offers.consider([wav, mp3])

        #expect(offers.current?.formatName == "WAV")
        offers.leaveAsIs()
        #expect(offers.current?.formatName == "MP3")
        offers.leaveAsIs()
        #expect(offers.current == nil)
    }

    @Test func oneOfferPerFormatWhateverTheExtensionsCase() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        let offers = harness.makeOffers()

        await offers.consider([URL(fileURLWithPath: "/x/SONG.MP3"), URL(fileURLWithPath: "/x/song.mp3")])
        #expect(offers.waiting.map(\.formatName) == ["MP3"])

        await offers.consider([mp3])
        #expect(offers.waiting.count == 1, "the offer that waits is not made a second time")

        await offers.consider([aif, aiff])
        #expect(offers.waiting.map(\.formatName) == ["MP3", "AIF"], "two extensions of one type are one format")
    }

    // MARK: Two calls at once

    @Test func aFormatQueuedWhileAnotherCallWaitedForMacOSIsNotQueuedAgain() async {
        let registry = SlowLookupRegistry()
        let offers = DefaultAppOffers(registry: registry, defaults: nil)

        let first = Task { await offers.consider([mp3]) }
        await registry.waitForLookups(1)
        let second = Task { await offers.consider([mp3]) }
        await registry.waitForLookups(2)
        registry.answerNextLookup()
        registry.answerNextLookup()
        await first.value
        await second.value

        #expect(offers.waiting.map(\.formatName) == ["MP3"])
    }

    @Test func aFormatAnsweredWhileAnotherCallWaitedForMacOSIsNotOfferedAgain() async {
        let registry = SlowLookupRegistry()
        let offers = DefaultAppOffers(registry: registry, defaults: nil)

        // The second call starts only once the first one waits, so the lookup that has waited longest is the first call's.
        let first = Task { await offers.consider([mp3]) }
        await registry.waitForLookups(1)
        let second = Task { await offers.consider([mp3]) }
        await registry.waitForLookups(2)
        registry.answerNextLookup()
        await first.value
        #expect(offers.current?.formatName == "MP3")
        offers.leaveAsIs()
        registry.answerNextLookup()
        await second.value

        #expect(offers.current == nil, "the person has answered this format")
    }

    // MARK: Answering

    @Test func leaveAsIsRemembersTheAnswerAndAsksMacOSNothing() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        let offers = harness.makeOffers()
        await offers.consider([mp3])

        offers.leaveAsIs()
        await offers.waitForRequests()

        #expect(offers.current == nil)
        #expect(harness.registry.requests.isEmpty)
        let relaunched = harness.makeOffers()
        await relaunched.consider([mp3])
        #expect(relaunched.current == nil)
    }

    @Test func switchDefaultAsksMacOSForThatFormatAndRemembersIt() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        let offers = harness.makeOffers()
        await offers.consider([mp3])

        offers.switchDefault()

        #expect(offers.current == nil, "the card goes at once, before macOS has answered")
        await offers.waitForRequests()
        #expect(harness.registry.requests == ["public.mp3"])
        // The answer, not the default, is what stops the offer: with the default undone, it is not made again.
        harness.registry.defaultTypes = []
        let relaunched = harness.makeOffers()
        await relaunched.consider([mp3])
        #expect(relaunched.current == nil)
    }

    @Test func aFailedSwitchShowsNothingAndIsStillRemembered() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        harness.registry.failingTypes = ["public.mp3"]
        let offers = harness.makeOffers()
        await offers.consider([mp3])

        offers.switchDefault()
        await offers.waitForRequests()

        #expect(offers.current == nil)
        #expect(harness.registry.requests == ["public.mp3"], "macOS was asked, and failed")
        let relaunched = harness.makeOffers()
        await relaunched.consider([mp3])
        #expect(relaunched.current == nil)
    }

    @Test func aRequestLeftUnansweredDoesNotHoldUpTheNext() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        harness.registry.heldTypes = ["public.mp3"]
        let offers = harness.makeOffers()
        await offers.consider([mp3, wav])

        offers.switchDefault()
        offers.switchDefault()
        // The second request was made while the first was held: chained requests would never get here.
        await harness.registry.waitForRequests(2)

        #expect(Set(harness.registry.requests) == ["public.mp3", "com.microsoft.waveform-audio"])
        #expect(!harness.registry.defaultTypes.contains("public.mp3"), "MP3 waits for the person")

        harness.registry.answerHeld()
        await offers.waitForRequests()

        #expect(harness.registry.defaultTypes == ["public.mp3", "com.microsoft.waveform-audio"])
    }

    @Test func answeringWithNothingOfferedDoesNothing() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        let offers = harness.makeOffers()

        offers.switchDefault()
        offers.leaveAsIs()
        await offers.waitForRequests()

        #expect(harness.registry.requests.isEmpty)
        #expect(harness.defaults.stringArray(forKey: answeredKey) == nil)
    }

    // MARK: Remembering

    @Test func anUnansweredOfferIsMadeAgainAfterARelaunch() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        await harness.makeOffers().consider([mp3])

        let relaunched = harness.makeOffers()
        await relaunched.consider([mp3])

        #expect(relaunched.current?.formatName == "MP3")
    }

    @Test func theAnswersAreKeptInThePreferencesAsTypeIdentifiers() async throws {
        let harness = try OffersHarness()
        defer { harness.tearDown() }
        harness.defaults.set(["public.mp3"], forKey: answeredKey)
        let offers = harness.makeOffers()

        await offers.consider([mp3, wav])
        #expect(offers.waiting.map(\.formatName) == ["WAV"], "MP3 was answered by an earlier launch")
        offers.leaveAsIs()

        let kept = harness.defaults.stringArray(forKey: answeredKey) ?? []
        #expect(Set(kept) == ["public.mp3", "com.microsoft.waveform-audio"])
        #expect(kept.count == 2)
    }

    @Test func aModelWithoutPreferencesRemembersNothingAcrossLaunches() async {
        let registry = FakeDefaultAppRegistry()
        let offers = DefaultAppOffers(registry: registry, defaults: nil)
        await offers.consider([mp3])
        offers.leaveAsIs()

        let relaunched = DefaultAppOffers(registry: registry, defaults: nil)
        await relaunched.consider([mp3])

        #expect(relaunched.current?.formatName == "MP3")
    }

    // MARK: Previews

    @Test func thePreviewHoldsTheOffersItIsGiven() {
        let offers = DefaultAppOffers.preview([DefaultAppOffer(type: .mp3, formatName: "MP3")])

        #expect(offers.current?.formatName == "MP3")
    }
}

/// A registry that is slow to say whether Rokuon opens a format already: `isDefault` waits until the test lets it
/// answer, so that two `consider` calls can be under way at once and the test decides which of them goes on first.
/// Nothing is the default, and `makeDefault` is never called.
private nonisolated final class SlowLookupRegistry: DefaultAppRegistry, Sendable {
    private nonisolated struct Arrival {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private nonisolated struct State {
        var lookups: [CheckedContinuation<Void, Never>] = []
        var arrivals: [Arrival] = []
        var arrived = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func isDefault(for type: UTType) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let woken = state.withLock { state -> [CheckedContinuation<Void, Never>] in
                state.arrived += 1
                state.lookups.append(continuation)
                let ready = state.arrivals.filter { $0.count <= state.arrived }
                state.arrivals.removeAll { $0.count <= state.arrived }
                return ready.map(\.continuation)
            }
            for waiter in woken {
                waiter.resume()
            }
        }
        return false
    }

    func makeDefault(for type: UTType) async throws {}

    /// Returns once `isDefault` has been called `count` times. Each of those calls is waiting by then.
    func waitForLookups(_ count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let alreadyThere = state.withLock { state -> Bool in
                if state.arrived >= count { return true }
                state.arrivals.append(Arrival(count: count, continuation: continuation))
                return false
            }
            if alreadyThere {
                continuation.resume()
            }
        }
    }

    /// Lets the lookup that has waited longest answer. Nothing happens when none is waiting.
    func answerNextLookup() {
        let next = state.withLock { state -> CheckedContinuation<Void, Never>? in
            state.lookups.isEmpty ? nil : state.lookups.removeFirst()
        }
        next?.resume()
    }
}
