import Testing
@testable import FreefallCore

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SpeechStatusTests {
    @Test func followsAMessageFromSubmissionToTheEnd() async {
        let provider = FakeProvider(), output = FakeOutput()
        output.holds = true
        let queue = makeQueue(provider, output)
        #expect(queue.status == SpeechStatus(kind: .ready, title: "Idle", detail: ""))

        queue.submit("one")
        // Readable at once, before any audio has arrived.
        #expect(queue.status == SpeechStatus(kind: .speaking, title: "Speaking", detail: "one"))
        queue.submit("two")
        #expect(queue.status.title == "Speaking · 1 queued")

        await output.waitForStarts(1)
        output.finishCurrent()
        await output.waitForStarts(2)
        output.finishCurrent()
        await queue.drain()
        #expect(queue.status == SpeechStatus(kind: .spoken, title: "Idle · Spoken", detail: "two"))
    }

    @Test func stoppingIsNotReportedAsSpoken() async {
        let provider = FakeProvider(), output = FakeOutput()
        output.holds = true
        let queue = makeQueue(provider, output)
        queue.submit("one")
        await output.waitForStarts(1)

        queue.stop()
        #expect(queue.status == SpeechStatus(kind: .stopped, title: "Idle · Stopped", detail: "one"))
    }

    @Test func anErrorNamesTheMessageThatWasNotSpokenUntilDismissed() async {
        let provider = FakeProvider(failures: ["bad": .quotaExceeded]), output = FakeOutput()
        output.holds = true
        let queue = makeQueue(provider, output)
        queue.submit("bad")
        queue.submit("good")
        await output.waitForStarts(1)
        #expect(queue.status.title == "Speaking · 1+ failed")

        output.finishCurrent()
        await queue.drain()
        #expect(queue.status.kind == .failed)
        #expect(queue.status.title == "Error")
        #expect(queue.status.detail == "ElevenLabs credits are used up. Not spoken: “bad”")

        queue.dismissFailure()
        #expect(queue.status.kind == .ready)
    }
}
