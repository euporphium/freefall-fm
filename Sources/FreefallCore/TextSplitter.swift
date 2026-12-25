import Foundation

/// Splits a message that is over a provider's per-request limit, preferring sentence
/// boundaries, then word boundaries, and only then cutting inside a word.
public enum TextSplitter {
    public static func split(_ text: String, limit: Int) -> [String] {
        precondition(limit > 0)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard length(trimmed) > limit else { return [trimmed] }

        var parts: [String] = []
        var current = ""

        func flush() {
            let part = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !part.isEmpty { parts.append(part) }
            current = ""
        }

        /// Adds a piece to the current part if it fits, starting a new part if not.
        /// Returns false if the piece is too long to fit in any part.
        func append(_ piece: Substring) -> Bool {
            if length((current + piece).trimmingCharacters(in: .whitespacesAndNewlines)) <= limit {
                current += piece
                return true
            }
            flush()
            guard length(piece.trimmingCharacters(in: .whitespacesAndNewlines)) <= limit else { return false }
            current = String(piece)
            return true
        }

        for sentence in pieces(of: trimmed[...], by: .bySentences) where !append(sentence) {
            for word in words(sentence) where !append(word) {
                for character in word where !append(String(character)[...]) {
                    // One grapheme longer than the whole limit: send it on its own.
                    current = String(character)
                }
            }
        }
        flush()
        return parts
    }

    /// Providers count characters as code points, not as what a reader sees as one.
    private static func length(_ text: some StringProtocol) -> Int {
        text.unicodeScalars.count
    }

    /// Consecutive slices covering all of `text`, each keeping its trailing whitespace.
    private static func pieces(of text: Substring, by unit: String.EnumerationOptions) -> [Substring] {
        var result: [Substring] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: [unit, .substringNotRequired]) {
            _, _, enclosing, _ in
            result.append(text[enclosing])
        }
        return result.isEmpty ? [text] : result
    }

    private static func words(_ text: Substring) -> [Substring] {
        var result: [Substring] = []
        var start = text.startIndex
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            if text[index].isWhitespace, next == text.endIndex || !text[next].isWhitespace {
                result.append(text[start..<next])
                start = next
            }
            index = next
        }
        if start < text.endIndex { result.append(text[start...]) }
        return result
    }
}
