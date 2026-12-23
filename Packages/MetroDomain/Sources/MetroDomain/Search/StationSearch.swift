/// The forgiving half of station search. All input is already `PersianNormalizer.normalize`d.
enum StationSearch {
    /// Letters and digits only, split at spaces and hyphens. An apostrophe joins: "qa'em" is one word.
    /// "gh" and "q" are the same Persian sound, so "Gholhak" and "Qolhak" compare equal.
    static func words(_ text: String) -> [String] {
        text.split { $0 == " " || $0 == "-" }
            .map { $0.filter { $0.isLetter || $0.isNumber }.replacingOccurrences(of: "gh", with: "q") }
            .filter { !$0.isEmpty }
    }

    /// Riders type the numbers that date-named stations spell out ("۷ تیر", "15 Khordad"), and English for the Persian words in names ("Azadi Square").
    private static let spelledOut = ["7": ["هفت", "haft"], "15": ["پانزده", "panzdah"], "17": ["هفده", "hefdah"],
                                    "square": ["meydan"], "sq": ["meydan"], "university": ["daneshgah"], "park": ["bustan", "boostan"]]
    static func spellings(of word: String) -> [String] { [word] + (spelledOut[word] ?? []) }

    /// Words in most addresses, which say nothing about which one.
    static let addressFiller: Set<String> = ["خیابان", "میدان", "بزرگراه", "اتوبان", "بلوار", "تقاطع", "ضلع", "جنب", "شهید"]

    /// Short words are too easy to turn into each other, so they must be typed correctly.
    static func allowedTypos(in query: String) -> Int? {
        query.count < 4 ? nil : query.count < 8 ? 1 : 2
    }

    /// Fewest single-letter edits that turn `query` into the start of `name`, counted from any of its words.
    static func typos(_ query: String, in name: String) -> Int {
        let query = Array(query), words = words(name)
        return words.indices.map { start in
            var row = Array(0...query.count)
            var best = row[query.count]
            for letter in words[start...].joined() {
                var next = [row[0] + 1]
                for i in query.indices {
                    next.append(min(row[i] + (query[i] == letter ? 0 : 1), row[i + 1] + 1, next[i] + 1))
                }
                row = next
                best = min(best, row[query.count])
            }
            return best
        }.min() ?? .max
    }
}

extension Station {
    /// The other name a search found this station by, or nil when its own name matches too and needs no explaining.
    public func otherName(matching query: String) -> String? {
        func letters(_ text: String) -> String { StationSearch.words(PersianNormalizer.normalize(text)).joined() }
        let q = letters(query)
        guard q.count > 1, !letters(nameEN).contains(q), !letters(nameFA).contains(q) else { return nil }
        return otherNames?.first { letters($0).contains(q) }
    }
}
