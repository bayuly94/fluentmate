import Foundation

public enum SentenceSplitter {
    /// Splits a paragraph into short natural sentences so TTS can start speaking
    /// the first sentence immediately while prefetching the next ones.
    public static func split(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var sentences: [String] = []
        var current = ""
        for char in trimmed {
            current.append(char)
            if char == "." || char == "!" || char == "?" {
                let piece = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty {
                    sentences.append(piece)
                }
                current = ""
            }
        }
        let remainder = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainder.isEmpty {
            sentences.append(remainder)
        }
        return sentences.isEmpty ? [trimmed] : sentences
    }
}
