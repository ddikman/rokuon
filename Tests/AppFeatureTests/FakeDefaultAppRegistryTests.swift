import Testing
import UniformTypeIdentifiers

@testable import AppFeature

/// The fake stands in for macOS in the model's tests, in previews and in the app's own tests, so what it promises is
/// tested too: what a request changes, the types that fail, the types that wait for an answer, and the wait for requests.
@Suite(.timeLimit(.minutes(1)))
struct FakeDefaultAppRegistryTests {
    @Test func aSuccessfulRequestMakesTheTypeTheDefault() async throws {
        let registry = FakeDefaultAppRegistry()
        #expect(await registry.isDefault(for: .mp3) == false)

        try await registry.makeDefault(for: .mp3)

        #expect(await registry.isDefault(for: .mp3))
        #expect(await registry.isDefault(for: .wav) == false)
        #expect(registry.defaultTypes == ["public.mp3"])
        #expect(registry.requests == ["public.mp3"])
    }

    @Test func aFailingTypeThrowsAndChangesNothing() async {
        let registry = FakeDefaultAppRegistry()
        registry.failingTypes = ["public.mp3"]

        await #expect(throws: FakeDefaultAppRegistry.Failure()) {
            try await registry.makeDefault(for: .mp3)
        }

        #expect(registry.defaultTypes.isEmpty)
        #expect(registry.requests == ["public.mp3"], "a request that failed was still made")
    }

    @Test func aHeldTypeWaitsUntilTheHeldCallsAreAnswered() async throws {
        let registry = FakeDefaultAppRegistry()
        registry.heldTypes = ["public.mp3"]

        let request = Task { try await registry.makeDefault(for: .mp3) }
        await registry.waitForRequests(1)

        #expect(registry.requests == ["public.mp3"])
        #expect(registry.defaultTypes.isEmpty, "nothing changes before the answer")

        registry.answerHeld()
        try await request.value

        #expect(registry.defaultTypes == ["public.mp3"])
    }

    @Test func waitForRequestsReturnsAtOnceWhenTheyHaveAlreadyArrived() async throws {
        let registry = FakeDefaultAppRegistry()
        try await registry.makeDefault(for: .mp3)

        await registry.waitForRequests(1)
        await registry.waitForRequests(0)

        #expect(registry.requests.count == 1)
    }
}
