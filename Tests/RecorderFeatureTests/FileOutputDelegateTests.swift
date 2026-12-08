import AVFoundation
import Foundation
import Testing

@testable import RecorderFeature

/// What AVFoundation's file-output callbacks become. The callbacks are called by hand, with an output that is not in
/// any session: nothing is captured and nothing asks for the microphone.
struct FileOutputDelegateTests {
    private static let url = URL(fileURLWithPath: "/Recording.wav")

    private static func events(
        _ calls: (FileOutputDelegate, AVCaptureAudioFileOutput) -> Void
    ) async -> [CaptureEvent] {
        let (stream, continuation) = AsyncStream.makeStream(of: CaptureEvent.self)
        let delegate = FileOutputDelegate(events: continuation)
        calls(delegate, AVCaptureAudioFileOutput())
        var received: [CaptureEvent] = []
        // The stream ends when the delegate reports the file finished, so this loop returns.
        for await event in stream {
            received.append(event)
        }
        return received
    }

    @Test(.timeLimit(.minutes(1)))
    func dataStartingThenTheFileFinishingAreTwoEventsInOrder() async {
        let received = await Self.events { delegate, output in
            delegate.fileOutput(output, didStartRecordingTo: Self.url, from: [])
            delegate.fileOutput(output, didFinishRecordingTo: Self.url, from: [], error: nil)
        }
        #expect(received == [.started, .finished(nil)])
    }

    @Test(.timeLimit(.minutes(1)))
    func aFinishWithoutStartingIsOneEvent() async {
        let received = await Self.events { delegate, output in
            delegate.fileOutput(output, didFinishRecordingTo: Self.url, from: [], error: nil)
        }
        #expect(received == [.finished(nil)])
    }

    /// The error AVFoundation gives is turned into what the person is told, here and not by the engine.
    @Test(.timeLimit(.minutes(1)))
    func theFinishCarriesTheProblemInTheWordsOfTheApp() async {
        let diskFull = NSError(
            domain: AVError.errorDomain,
            code: AVError.Code.diskFull.rawValue,
            userInfo: [AVErrorRecordingSuccessfullyFinishedKey: true],
        )
        let received = await Self.events { delegate, output in
            delegate.fileOutput(output, didStartRecordingTo: Self.url, from: [])
            delegate.fileOutput(output, didFinishRecordingTo: Self.url, from: [], error: diskFull)
        }
        #expect(received == [.started, .finished(.couldNotSave)])
    }

    /// Nothing is delivered after the finish, so a late callback cannot reach a recording that is over.
    @Test(.timeLimit(.minutes(1)))
    func nothingIsDeliveredAfterTheFinish() async {
        let received = await Self.events { delegate, output in
            delegate.fileOutput(output, didFinishRecordingTo: Self.url, from: [], error: nil)
            delegate.fileOutput(output, didStartRecordingTo: Self.url, from: [])
            delegate.fileOutput(output, didFinishRecordingTo: Self.url, from: [], error: nil)
        }
        #expect(received == [.finished(nil)])
    }
}
