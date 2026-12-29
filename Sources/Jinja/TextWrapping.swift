import Foundation

/// Wraps one line of text as Python's `textwrap.wrap` does,
/// with `expand_tabs` and `replace_whitespace` off, as Jinja2's `wordwrap` filter calls it.
///
/// - Parameters:
///   - text: The text, which should have no line breaks.
///   - width: The longest length of a line, in code points.
///   - breakLongWords: Whether to break words that are longer than a line.
///   - breakOnHyphens: Whether to break compound words after hyphens.
/// - Throws: `JinjaError.runtime` if the width isn't positive.
internal func pythonTextWrap(
    _ text: String,
    width: Int,
    breakLongWords: Bool,
    breakOnHyphens: Bool
) throws -> [String] {
    guard width > 0 else {
        throw JinjaError.runtime("invalid width \(width) (must be > 0)")
    }

    func isBlank(_ chunk: ArraySlice<Unicode.Scalar>) -> Bool {
        chunk.allSatisfy(\.isPythonWhitespace)
    }

    var chunks = splitForWrapping(text, breakOnHyphens: breakOnHyphens)[...]
    var lines: [String] = []
    while !chunks.isEmpty {
        var line: [ArraySlice<Unicode.Scalar>] = []
        var length = 0
        if !lines.isEmpty, isBlank(chunks.first!) { chunks.removeFirst() }
        while let chunk = chunks.first, length + chunk.count <= width {
            line.append(chunk)
            length += chunk.count
            chunks.removeFirst()
        }
        if let chunk = chunks.first, chunk.count > width {
            // The next chunk doesn't fit on any line.
            if breakLongWords {
                var end = width - length
                if breakOnHyphens,
                    let hyphen = chunk.prefix(end).lastIndex(of: "-"),
                    chunk[..<hyphen].contains(where: { $0 != "-" })
                {
                    end = hyphen + 1 - chunk.startIndex
                }
                line.append(chunk.prefix(end))
                chunks[chunks.startIndex] = chunk.dropFirst(end)
            } else if line.isEmpty {
                line.append(chunks.removeFirst())
            }
        }
        // Python drops one blank chunk, which can be the empty start of a long word
        // instead of the whitespace before it.
        if let last = line.last, isBlank(last) { line.removeLast() }
        if !line.isEmpty {
            lines.append(String(String.UnicodeScalarView(line.joined())))
        }
    }
    return lines
}

/// Splits text into the chunks that a line can end after: words, parts of hyphenated words, and whitespace.
private func splitForWrapping(_ text: String, breakOnHyphens: Bool) -> [ArraySlice<Unicode.Scalar>] {
    let regex = breakOnHyphens ? hyphenatedWordSeparator : wordSeparator
    var chunks: [String] = []
    var end = text.startIndex
    for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
        guard let range = Range(match.range, in: text) else { continue }
        chunks.append(String(text[end ..< range.lowerBound]))
        chunks.append(String(text[range]))
        end = range.upperBound
    }
    chunks.append(String(text[end...]))
    return chunks.filter { !$0.isEmpty }.map { Array($0.unicodeScalars)[...] }
}

/// `TextWrapper.wordsep_simple_re` in Python's `textwrap`, which only splits at these six characters.
private let wordSeparator = try! NSRegularExpression(pattern: #"[\t\n\x0b\x0c\r ]+"#)

/// `TextWrapper.wordsep_re` in Python's `textwrap`, with Python's definition of `\w` spelled out.
private let hyphenatedWordSeparator: NSRegularExpression = {
    let space = #"[\t\n\x0b\x0c\r ]"#
    let word = #"[\p{L}\p{N}_]"#
    let letter = #"[\p{L}\p{Nl}\p{No}_]"#
    let punctuated = #"[\p{L}\p{N}_!"'\&.,?]"#
    return try! NSRegularExpression(
        pattern: "\(space)+"
            + "|(?<=\(punctuated))-{2,}(?=\(word))"
            + #"|[^\t\n\x0b\x0c\r ]+?(?:"#
            + "-(?:(?<=\(letter){2}-)|(?<=\(letter)-\(letter)-))(?=\(letter)-?\(letter))"
            + #"|(?=\#(space)|\z)"#
            + "|(?<=\(punctuated))(?=-{2,}\(word)))"
    )
}()
