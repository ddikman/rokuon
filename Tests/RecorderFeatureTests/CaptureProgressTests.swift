import Testing

@testable import RecorderFeature

/// How one recording moves from starting to ended as the file output reports, and who is told what. These are the
/// decisions the live engine makes between the microphone and the model, tried without a microphone.
struct CaptureProgressTests {
    @Test func aNewRecordingIsStartingAndNobodyHasBeenTold() {
        let progress = CaptureProgress()
        #expect(progress.phase == .starting)
        #expect(!progress.began.isSent)
        #expect(!progress.ended.isSent)
    }

    // MARK: Starting

    @Test func whenDataStartsToFlowItIsRecordingAndTheStartIsDone() async {
        let progress = CaptureProgress()

        progress.started()

        #expect(progress.phase == .recording)
        #expect(await progress.began.wait() == nil)
        #expect(!progress.ended.isSent)
    }

    @Test func aFinishBeforeAnyDataMeansTheRecordingNeverStarted() async {
        let progress = CaptureProgress()

        let outcome = progress.finished(problem: nil)

        #expect(outcome == .neverStarted)
        #expect(progress.phase == .ended)
        #expect(await progress.began.wait() == .couldNotStart)
        #expect(await progress.ended.wait() == nil)
    }

    @Test func aFinishBeforeAnyDataKeepsItsProblemForTheStart() async {
        let progress = CaptureProgress()

        _ = progress.finished(problem: .noInputDevice)

        #expect(await progress.began.wait() == .noInputDevice)
        #expect(await progress.ended.wait() == .noInputDevice)
    }

    /// Waiting for the first data has a limit. Past it the start has failed, and a stop is expected to follow, so
    /// the finish that comes is the stop's and not an interruption.
    @Test func givingUpOnTheStartFailsItAndExpectsAStop() async {
        let progress = CaptureProgress()

        progress.giveUpWaiting()

        #expect(await progress.began.wait() == .couldNotStart)
        #expect(progress.phase == .stopping)
        #expect(progress.finished(problem: nil) == .stopped)
    }

    @Test func dataThatComesAfterGivingUpIsIgnored() async {
        let progress = CaptureProgress()
        progress.giveUpWaiting()

        progress.started()

        #expect(progress.phase == .stopping)
        #expect(await progress.began.wait() == .couldNotStart)
    }

    @Test func givingUpDoesNothingOnceTheRecordingBegan() async {
        let progress = CaptureProgress()
        progress.started()

        progress.giveUpWaiting()

        #expect(progress.phase == .recording)
        #expect(await progress.began.wait() == nil)
    }

    /// The first-data callback may never come. When the limit for it runs out, data that has been written is a
    /// recording that began; the callback is not the only proof of it.
    @Test func theStartLimitWithDataWrittenCountsAsStarted() async {
        let progress = CaptureProgress()

        progress.startLimitReached(hasWrittenData: true)

        #expect(progress.phase == .recording)
        #expect(await progress.began.wait() == nil)
        #expect(!progress.ended.isSent)
    }

    @Test func theStartLimitWithNothingWrittenGivesUpTheStart() async {
        let progress = CaptureProgress()

        progress.startLimitReached(hasWrittenData: false)

        #expect(progress.phase == .stopping)
        #expect(await progress.began.wait() == .couldNotStart)
        #expect(progress.finished(problem: nil) == .stopped)
    }

    /// The callback that was missing may still come after the limit counted the recording as started.
    @Test func theFirstDataCallbackAfterTheLimitCountedTheStartChangesNothing() async {
        let progress = CaptureProgress()
        progress.startLimitReached(hasWrittenData: true)

        progress.started()

        #expect(progress.phase == .recording)
        #expect(await progress.began.wait() == nil)
        #expect(progress.finished(problem: nil) == .endedByItself(.interrupted))
    }

    @Test(arguments: [true, false])
    func theStartLimitDoesNothingOnceTheRecordingBegan(hasWrittenData: Bool) async {
        let progress = CaptureProgress()
        progress.started()

        progress.startLimitReached(hasWrittenData: hasWrittenData)

        #expect(progress.phase == .recording)
        #expect(await progress.began.wait() == nil)
    }

    @Test(arguments: [true, false])
    func theStartLimitDoesNothingOnceTheRecordingEnded(hasWrittenData: Bool) async {
        let progress = CaptureProgress()
        _ = progress.finished(problem: nil)

        progress.startLimitReached(hasWrittenData: hasWrittenData)

        #expect(progress.phase == .ended)
        #expect(await progress.began.wait() == .couldNotStart)
    }

    // MARK: Stopping

    @Test func aStopThatWasAskedForEndsAsAStop() async {
        let progress = CaptureProgress()
        progress.started()

        #expect(progress.requestStop())
        #expect(progress.phase == .stopping)
        let outcome = progress.finished(problem: nil)

        #expect(outcome == .stopped)
        #expect(progress.phase == .ended)
        #expect(await progress.ended.wait() == nil)
    }

    @Test func aStopCarriesTheProblemOfTheFileToWhoWaitsForIt() async {
        let progress = CaptureProgress()
        progress.started()
        _ = progress.requestStop()

        let outcome = progress.finished(problem: .couldNotSave)

        #expect(outcome == .stopped)
        #expect(await progress.ended.wait() == .couldNotSave)
    }

    @Test func aStopCanOnlyBeAskedForWhileRecording() {
        let starting = CaptureProgress()
        #expect(!starting.requestStop())
        #expect(starting.phase == .starting)

        let stopping = CaptureProgress()
        stopping.started()
        #expect(stopping.requestStop())
        #expect(!stopping.requestStop())

        let ended = CaptureProgress()
        ended.started()
        _ = ended.finished(problem: nil)
        #expect(!ended.requestStop())
        #expect(ended.phase == .ended)
    }

    // MARK: Ending by itself

    @Test func aFinishNobodyAskedForIsTheRecordingEndingByItself() async {
        let progress = CaptureProgress()
        progress.started()

        let outcome = progress.finished(problem: nil)

        #expect(outcome == .endedByItself(.interrupted))
        #expect(progress.phase == .ended)
        #expect(await progress.ended.wait() == .interrupted)
    }

    @Test func aFinishNobodyAskedForKeepsTheProblemOfTheFile() async {
        let progress = CaptureProgress()
        progress.started()

        let outcome = progress.finished(problem: .couldNotSave)

        #expect(outcome == .endedByItself(.couldNotSave))
        #expect(await progress.ended.wait() == .couldNotSave)
    }

    /// The engine ended the recording because the microphone went away or the session failed. The file output then
    /// finishes cleanly, and what the person is told is the reason the engine had.
    @Test func anInterruptionTheEngineStartedIsTheReasonWhenTheFileHasNoOtherProblem() async {
        let progress = CaptureProgress()
        progress.started()

        #expect(progress.interrupt(by: .interrupted))
        #expect(progress.phase == .recording)
        let outcome = progress.finished(problem: nil)

        #expect(outcome == .endedByItself(.interrupted))
        #expect(await progress.ended.wait() == .interrupted)
    }

    @Test func aProblemWithTheFileIsMoreImportantThanTheInterruptionAroundIt() async {
        let progress = CaptureProgress()
        progress.started()
        _ = progress.interrupt(by: .interrupted)

        let outcome = progress.finished(problem: .couldNotSave)

        #expect(outcome == .endedByItself(.couldNotSave))
    }

    @Test func anInterruptionCanOnlyBeStartedWhileRecording() {
        let starting = CaptureProgress()
        #expect(!starting.interrupt(by: .interrupted))

        let stopping = CaptureProgress()
        stopping.started()
        _ = stopping.requestStop()
        #expect(!stopping.interrupt(by: .interrupted))

        let ended = CaptureProgress()
        ended.started()
        _ = ended.finished(problem: nil)
        #expect(!ended.interrupt(by: .interrupted))
    }

    // MARK: A file that does not close

    /// Waiting for the file to close has a limit too. Past it the engine takes the session down, which closes the
    /// file, and the file could not be saved as far as anyone waiting is concerned.
    @Test func theFinishLimitEndsTheRecordingWithTheFileNotSaved() async {
        let progress = CaptureProgress()
        progress.started()
        _ = progress.requestStop()

        progress.finishLimitReached()

        #expect(progress.phase == .ended)
        #expect(await progress.ended.wait() == .couldNotSave)
    }

    @Test func theFinishLimitOfAStartThatWasGivenUpLeavesTheStartFailed() async {
        let progress = CaptureProgress()
        progress.giveUpWaiting()

        progress.finishLimitReached()

        #expect(progress.phase == .ended)
        #expect(await progress.began.wait() == .couldNotStart)
        #expect(await progress.ended.wait() == .couldNotSave)
    }

    /// The file that was not reported closed is reported in the end, and is ignored: nobody is answered twice and
    /// nobody is told that the microphone went away.
    @Test func aFinishAfterTheFinishLimitIsIgnored() async {
        let progress = CaptureProgress()
        progress.started()
        _ = progress.requestStop()
        progress.finishLimitReached()

        #expect(progress.finished(problem: nil) == .ignored)
        #expect(progress.finished(problem: .interrupted) == .ignored)

        #expect(await progress.ended.wait() == .couldNotSave)
        #expect(progress.phase == .ended)
    }

    @Test func theFinishLimitDoesNothingAfterTheFileWasReportedClosed() async {
        let progress = CaptureProgress()
        progress.started()
        _ = progress.requestStop()
        _ = progress.finished(problem: nil)

        progress.finishLimitReached()

        #expect(await progress.ended.wait() == nil)
    }

    // MARK: Repeats and late news

    @Test func aSecondFinishChangesNothing() async {
        let progress = CaptureProgress()
        progress.started()
        _ = progress.requestStop()
        #expect(progress.finished(problem: nil) == .stopped)

        #expect(progress.finished(problem: .couldNotSave) == .ignored)

        #expect(await progress.ended.wait() == nil)
        #expect(progress.phase == .ended)
    }

    @Test func dataAfterTheEndIsIgnored() async {
        let progress = CaptureProgress()
        _ = progress.finished(problem: nil)

        progress.started()

        #expect(progress.phase == .ended)
        #expect(await progress.began.wait() == .couldNotStart)
    }

    @Test func aSecondStartChangesNothing() async {
        let progress = CaptureProgress()
        progress.started()
        _ = progress.requestStop()

        progress.started()

        #expect(progress.phase == .stopping)
    }
}
