import Testing
@testable import FreefallCore

struct TextSplitterTests {
    @Test func shortTextIsLeftWhole() {
        #expect(TextSplitter.split("  Hello there. Bye. ", limit: 100) == ["Hello there. Bye."])
    }

    @Test func emptyTextProducesNothing() {
        #expect(TextSplitter.split("  \n ", limit: 10) == [])
    }

    @Test func splitsAtSentenceBoundariesPackingAsManyAsFit() {
        let parts = TextSplitter.split("One two. Three four! Five six? Seven.", limit: 20)
        #expect(parts == ["One two. Three four!", "Five six? Seven."])
    }

    @Test func anOverlongSentenceSplitsBetweenWords() {
        let parts = TextSplitter.split("alpha bravo charlie delta echo", limit: 12)
        #expect(parts == ["alpha bravo", "charlie", "delta echo"])
    }

    @Test func anOverlongWordIsCut() {
        #expect(TextSplitter.split("abcdefghij", limit: 4) == ["abcd", "efgh", "ij"])
    }

    @Test func limitCountsCodePointsAndNeverBreaksACharacter() {
        // Each flag is one character but two code points.
        let parts = TextSplitter.split("🇺🇸🇬🇧🇫🇷", limit: 4)
        #expect(parts == ["🇺🇸🇬🇧", "🇫🇷"])
    }

    @Test(arguments: [1, 7, 16, 40, 200])
    func nothingIsLostAndEveryPartFits(limit: Int) {
        let text = """
            The build passed. I opened the settings window, checked the voice list, and picked one! \
            Is that right? Averyveryverylongunbrokentokenthatcannotfit.\nNew line here
            """
        let parts = TextSplitter.split(text, limit: limit)
        #expect(parts.allSatisfy { !$0.isEmpty && $0.unicodeScalars.count <= limit })
        let letters = { (s: String) in s.filter { !$0.isWhitespace } }
        #expect(letters(parts.joined()) == letters(text))
    }
}
