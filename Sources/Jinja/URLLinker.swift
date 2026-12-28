import Foundation

/// Turns the URLs in text into HTML links, as Jinja2's `urlize` does.
struct URLLinker {
    /// The `rel` and `target` attributes of a link to a URL.
    let attributes: String
    /// The length after which the text of a link is cut, or none.
    /// As in Jinja2, another type is an error only if there is a link.
    let limit: Value
    /// The prefixes to recognize in addition to the default ones, such as `tel:`.
    let schemes: [String]

    private let urlPattern: NSRegularExpression
    private let emailPattern: NSRegularExpression

    /// `[\p{L}\p{N}_]` is Python's `\w`, which doesn't match a combining mark.
    init(attributes: String, limit: Value, schemes: [String]) throws {
        self.attributes = attributes
        self.limit = limit
        self.schemes = schemes
        urlPattern = try NSRegularExpression(
            pattern: #"""
                ^(
                    (https?://|www\.)  # scheme or www
                    (([\p{L}\p{N}_%-]+\.)+)?  # subdomain
                    ([a-z]{2,63}|xn--[\p{L}\p{N}_%]{2,59})  # basic or IDNA top-level domain
                |
                    ([\p{L}\p{N}_%-]{2,63}\.)+  # basic domain
                    (com|net|int|edu|gov|org|info|mil)
                |
                    (https?://)
                    (
                        (([\d]{1,3})(\.[\d]{1,3}){3})  # IPv4
                    |
                        (\[([\da-f]{0,4}:){2}([\da-f]{0,4}:?){1,6}\])  # IPv6
                    )
                )
                (?::[\d]{1,5})?  # port
                (?:[/?\x23]\S*)?  # path, query, and fragment
                $
                """#,
            options: [.caseInsensitive, .allowCommentsAndWhitespace]
        )
        emailPattern = try NSRegularExpression(pattern: #"^\S+@[\p{L}\p{N}_][\p{L}\p{N}_.-]*\.[\p{L}\p{N}_]+$"#)
    }

    /// Links the URLs in text that is already escaped for HTML.
    func link(_ html: String) throws -> String {
        var result = ""
        var word = String.UnicodeScalarView()
        for scalar in html.unicodeScalars {
            if scalar.isPythonWhitespace {
                if !word.isEmpty { result += try link(word: String(word)) }
                word = String.UnicodeScalarView()
                result.unicodeScalars.append(scalar)
            } else {
                word.append(scalar)
            }
        }
        return word.isEmpty ? result : try result + link(word: String(word))
    }

    private func link(word: String) throws -> String {
        let scalars = Array(word.unicodeScalars)
        var middle = scalars[...]
        while let count = ["(", "<", "&lt;"].first(where: { middle.starts(with: $0.unicodeScalars) })?.count {
            middle.removeFirst(count)
        }
        while let count = [")", ">", ".", ",", "&gt;"].first(where: {
            middle.suffix($0.count).elementsEqual($0.unicodeScalars)
        })?.count {
            middle.removeLast(count)
        }

        func string(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
            String(String.UnicodeScalarView(scalars))
        }
        // Move closing characters from the tail to balance the opening ones in the URL.
        var url = string(middle)
        var rest = string(scalars[middle.endIndex...])
        for (start, end) in [("(", ")"), ("<", ">"), ("&lt;", "&gt;")] {
            let starts = url.pythonSplit(separator: start).count
            guard starts > url.pythonSplit(separator: end).count else { continue }
            let parts = rest.pythonSplit(separator: end)
            let moved = Swift.min(starts - 1, parts.count - 1)
            url += parts.prefix(moved).map { $0 + end }.joined()
            rest = parts.dropFirst(moved).joined(separator: end)
        }
        return try string(scalars[..<middle.startIndex]) + link(url: url) + rest
    }

    private func link(url: String) throws -> String {
        func has(_ prefix: String) -> Bool {
            url.utf8.starts(with: prefix.utf8)
        }
        func matches(_ pattern: NSRegularExpression, _ text: String) -> Bool {
            pattern.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
        }

        if matches(urlPattern, url) {
            let address = has("https://") || has("http://") ? url : "https://" + url
            return "<a href=\"\(address)\"\(attributes)>\(try shortened(url))</a>"
        }
        let address = String(url.unicodeScalars.dropFirst(7))
        if has("mailto:"), matches(emailPattern, address) {
            return "<a href=\"\(url)\">\(address)</a>"
        }
        if url.pythonContains("@"), !has("www."), !has("@"), !url.pythonContains(":"), matches(emailPattern, url) {
            return "<a href=\"mailto:\(url)\">\(url)</a>"
        }
        // Like Jinja2, link the result again if another scheme is its prefix.
        var result = url
        for scheme in schemes where !result.isPythonEqual(to: scheme) && result.utf8.starts(with: scheme.utf8) {
            result = "<a href=\"\(result)\"\(attributes)>\(result)</a>"
        }
        return result
    }

    private func shortened(_ url: String) throws -> String {
        if limit == .null { return url }
        guard case let .int(limit) = limit.booleanAsInt else {
            throw JinjaError.runtime("urlize filter requires an integer or none for trim_url_limit")
        }
        let count = url.pythonCount
        guard count > limit else { return url }
        // Like Python's `url[:limit]`, a negative limit counts from the end.
        return url.pythonPrefix(limit >= 0 ? limit : count + limit) + "..."
    }
}
