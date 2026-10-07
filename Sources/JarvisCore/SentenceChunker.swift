/// Groups streamed text fragments into complete sentences so speech can start
/// before the whole reply has been generated.
public struct SentenceChunker: Sendable {
    private var buffer = ""

    public init() {}

    /// Feeds a fragment; returns the sentences completed so far.
    public mutating func feed(_ fragment: String) -> [String] {
        buffer += fragment
        var sentences: [String] = []
        var start = buffer.startIndex
        var index = buffer.startIndex
        while index < buffer.endIndex {
            let char = buffer[index]
            let next = buffer.index(after: index)
            let endsSentence = char == "\n"
                || (".!?…".contains(char) && next < buffer.endIndex && buffer[next].isWhitespace)
            if endsSentence {
                let sentence = buffer[start..<next].trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentence.isEmpty { sentences.append(sentence) }
                start = next
            }
            index = next
        }
        buffer = String(buffer[start...])
        return sentences
    }

    /// Returns the remaining text once the stream is over.
    public mutating func flush() -> String? {
        let rest = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = ""
        return rest.isEmpty ? nil : rest
    }
}
