import Testing
@testable import FreefallCore

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SpeechQueueTests {
    @Test func playsInOrderWithoutOverlap() async {
        let provider = FakeProvider(), output = FakeOutput()
        let queue = makeQueue(provider, output)

        queue.submit("one")
        queue.submit("two")
        queue.submit("three")
        await queue.drain()

        #expect(output.finished == ["one", "two", "three"])
        #expect(output.mostAtOnce == 1)
        #expect(!queue.isSpeaking)
        #expect(queue.queuedCount == 0)
        #expect(queue.lastLine == "three")
    }

    @Test func aMessageSubmittedDuringPlaybackWaitsItsTurn() async {
        let provider = FakeProvider(), output = FakeOutput()
        output.holds = true
        let queue = makeQueue(provider, output)

        queue.submit("one")
        await output.waitForStarts(1)
        queue.submit("two")

        #expect(output.started == ["one"])
        #expect(provider.requests.map(\.text) == ["one"])
        #expect(queue.isSpeaking)
        #expect(queue.queuedCount == 1)
        #expect(queue.lastLine == "one")

        output.finishCurrent()
        await output.waitForStarts(2)
        #expect(queue.queuedCount == 0)
        #expect(queue.lastLine == "two")
        output.finishCurrent()
        await queue.drain()
        #expect(output.finished == ["one", "two"])
    }

    @Test func emptyAndWhitespaceOnlyInputIsIgnored() async {
        let provider = FakeProvider(), output = FakeOutput()
        let queue = makeQueue(provider, output)

        queue.submit("")
        queue.submit("   \n\t ")
        #expect(!queue.isSpeaking)
        queue.submit("  hello \n")
        await queue.drain()

        #expect(provider.requests.map(\.text) == ["hello"])
    }

    @Test func stopSilencesPlaybackAndClearsTheQueue() async {
        let provider = FakeProvider(), output = FakeOutput()
        output.holds = true
        let queue = makeQueue(provider, output)
        queue.submit("one")
        queue.submit("two")
        queue.submit("three")
        await output.waitForStarts(1)

        queue.stop()

        #expect(output.stopCount == 1)
        #expect(!queue.isSpeaking)
        #expect(queue.queuedCount == 0)
        #expect(queue.failure == nil)
        for _ in 0..<50 { await Task.yield() }
        #expect(output.started == ["one"])
        #expect(output.finished == [])
    }

    @Test func worksAgainAfterStop() async {
        let provider = FakeProvider(), output = FakeOutput()
        output.holds = true
        let queue = makeQueue(provider, output)
        queue.submit("one")
        await output.waitForStarts(1)
        queue.stop()

        queue.submit("two")
        await output.waitForStarts(2)
        // The cancelled worker must not have disturbed the new one.
        #expect(queue.isSpeaking)
        output.finishCurrent()
        await queue.drain()
        #expect(output.finished == ["two"])
    }

    @Test func aFailureIsReportedAndDoesNotBlockTheQueue() async {
        let provider = FakeProvider(failures: ["bad": .quotaExceeded]), output = FakeOutput()
        output.holds = true
        let queue = makeQueue(provider, output)

        queue.submit("bad")
        queue.submit("good")
        await output.waitForStarts(1)

        #expect(output.started == ["good"])
        #expect(queue.failure == .quotaExceeded)
        output.finishCurrent()
        await queue.drain()
        // A later message playing must not hide that "bad" was never heard.
        #expect(queue.failure == .quotaExceeded)
        #expect(queue.failedMessage == "bad")
        #expect(queue.lastEnd == nil)
    }

    @Test func theNextBatchClearsAnOldFailure() async {
        let provider = FakeProvider(failures: ["bad": .quotaExceeded]), output = FakeOutput()
        let queue = makeQueue(provider, output)
        queue.submit("bad")
        await queue.drain()

        queue.submit("good")
        #expect(queue.failure == nil)
        await queue.drain()
        #expect(queue.lastEnd == .spoken)
    }

    @Test(arguments: [
        SpeechError.missingAPIKey, .invalidAPIKey, .noVoiceSelected, .quotaExceeded,
        .network("Offline."),
    ])
    func failuresSurfaceInPlainWords(error: SpeechError) async {
        let provider = FakeProvider(failures: ["x": error]), output = FakeOutput()
        let queue = makeQueue(provider, output)

        queue.submit("x")
        await queue.drain()

        #expect(queue.failure == error)
        #expect(queue.failure?.message.isEmpty == false)
        #expect(!queue.isSpeaking)
    }

    @Test func aLongMessageIsSplitAndPlayedInOrder() async {
        let provider = FakeProvider(limit: 20), output = FakeOutput()
        let queue = makeQueue(provider, output)

        queue.submit("First sentence here. Second one. Third sentence now.")
        queue.submit("after")
        await queue.drain()

        #expect(output.finished == ["First sentence here.", "Second one.", "Third sentence now.", "after"])
        #expect(queue.lastLine == "after")
    }

    @Test func aFailedPartDropsTheRestOfThatMessageOnly() async {
        let provider = FakeProvider(limit: 8, failures: ["Two two.": .serviceUnavailable])
        let output = FakeOutput()
        let queue = makeQueue(provider, output)

        queue.submit("One one. Two two. Six six.")
        queue.submit("next")
        await queue.drain()

        #expect(output.finished == ["One one.", "next"])
    }

    @Test func settingsChangesApplyToTheNextMessage() async {
        let provider = FakeProvider(), output = FakeOutput()
        @MainActor final class Choice { var voice = "first" }
        let choice = Choice()
        let queue = makeQueue(provider, output) { SpeechSettings(voiceID: choice.voice, model: "m") }

        queue.submit("a")
        await queue.drain()
        choice.voice = "second"
        queue.submit("b")
        await queue.drain()

        #expect(provider.requests.map(\.voiceID) == ["first", "second"])
    }
}
