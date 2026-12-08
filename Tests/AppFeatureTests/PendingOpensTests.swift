import Foundation
import Testing

@testable import AppFeature

struct PendingOpensTests {
    private let a = URL(fileURLWithPath: "/Music/a.wav")
    private let b = URL(fileURLWithPath: "/Music/b.wav")
    private let c = URL(fileURLWithPath: "/Music/c.wav")

    @Test func drainReturnsWhatWasAddedInOrderAndEmptiesTheBuffer() {
        var pending = PendingOpens()
        pending.add([a, b])
        pending.add([c])

        #expect(pending.drain() == [a, b, c])
        #expect(pending.drain() == [])
    }

    @Test func drainingTwiceGivesNothingTheSecondTime() {
        var pending = PendingOpens()
        pending.add([a])

        _ = pending.drain()

        #expect(pending.drain().isEmpty)
    }

    @Test func drainingAnEmptyBufferGivesNothing() {
        var pending = PendingOpens()

        #expect(pending.drain().isEmpty)
    }

    @Test func fileOpenedAfterADrainIsKeptForTheNextOne() {
        var pending = PendingOpens()
        pending.add([a])
        _ = pending.drain()

        pending.add([b])

        #expect(pending.drain() == [b])
    }

    @Test func addingNothingAddsNothing() {
        var pending = PendingOpens()
        pending.add([])

        #expect(pending.drain().isEmpty)
    }
}
