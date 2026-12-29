import Foundation

/// Two-level phonetic + transliteration dictionary matcher (EN / RU / UK).
/// Matches multi-word ASR outputs (e.g. "три джей эс", "three js", "3js") to dictionary entries ("threejs"),
/// as well as explicit replacements ("как слышит = как писать").
enum DictionaryMatcher {

    static func extractBiasTerms(from dictionary: [String]) -> [String] {
        var out: [String] = []
        for raw in dictionary.prefix(60) {
            let item = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else { continue }
            if let (_, target) = splitMapping(item) {
                out.append(target)
            } else {
                out.append(item)
            }
        }
        return out
    }

    static func apply(_ text: String, dictionary: [String]) -> String {
        guard !text.isEmpty, !dictionary.isEmpty else { return text }

        // 1. Explicit mappings first ("source = target", "source -> target") + exact case-insensitive matches
        var result = text
        var singleEntries: [(target: String, keys: Set<String>)] = []

        for raw in dictionary {
            let item = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else { continue }

            if let pair = splitMapping(item) {
                result = replaceRegex(in: result, source: pair.source, target: pair.target)
            } else {
                result = replaceRegex(in: result, source: item, target: item)
                let keys = phoneticKeys(for: item)
                if !keys.isEmpty {
                    singleEntries.append((target: item, keys: keys))
                }
            }
        }

        guard !singleEntries.isEmpty else { return result }

        // 2. Token-window phonetic & transliteration matching (1 to 3 words, e.g. "три джей эс" -> "threejs")
        return applyPhoneticWindowMatch(result, entries: singleEntries)
    }

    private static func splitMapping(_ entry: String) -> (source: String, target: String)? {
        for sep in ["->", "→", "="] {
            if let range = entry.range(of: sep) {
                let lhs = entry[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                let rhs = entry[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !lhs.isEmpty && !rhs.isEmpty {
                    return (lhs, rhs)
                }
            }
        }
        return nil
    }

    private static func replaceRegex(in text: String, source: String, target: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: source)
        let pattern = "(?i)(?<![\\p{L}\\p{N}])" + escaped + "(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return text }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let safeReplacement = NSRegularExpression.escapedTemplate(for: target)
        return regex.stringByReplacingMatches(in: text, options: [], range: nsRange, withTemplate: safeReplacement)
    }

    // MARK: - Tokenization & Window Matching

    private struct WordToken {
        let range: Range<String.Index>
        let text: String
        let key: String
    }

    private static let stopBoundaryWords: Set<String> = [
        "в", "и", "с", "к", "у", "о", "а", "я", "на", "по", "из", "от", "до", "за", "не", "ни", "но", "да", "же", "ли", "про", "или", "для", "при", "под", "над", "без", "как", "что", "это",
        "a", "i", "in", "on", "at", "to", "of", "or", "by", "as", "is", "it", "be", "we", "he", "my", "no", "so", "up", "an", "and", "the", "for", "with"
    ]

    private static func applyPhoneticWindowMatch(_ text: String, entries: [(target: String, keys: Set<String>)]) -> String {
        guard let wordRegex = try? NSRegularExpression(pattern: "[\\p{L}\\p{N}]+(?:[\\-—.][\\p{L}\\p{N}]+)*", options: []) else {
            return text
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = wordRegex.matches(in: text, options: [], range: nsRange)
        guard !matches.isEmpty else { return text }

        let tokens: [WordToken] = matches.compactMap { m in
            guard let r = Range(m.range, in: text) else { return nil }
            let w = String(text[r])
            return WordToken(range: r, text: w, key: phoneticKey(w))
        }

        var replacements: [(range: Range<String.Index>, target: String)] = []
        var i = 0
        while i < tokens.count {
            var matched = false
            // Try longest window first (3 -> 2 -> 1 words) so "три джей эс" beats single-word partial match
            let maxSpan = min(3, tokens.count - i)
            for span in stride(from: maxSpan, through: 1, by: -1) {
                let firstRange = tokens[i].range
                let lastRange = tokens[i + span - 1].range

                // Ensure words in multi-word span are only separated by spaces/hyphens/dots (no sentence breaks)
                if span > 1 {
                    let firstLower = tokens[i].text.lowercased()
                    let lastLower = tokens[i + span - 1].text.lowercased()
                    if stopBoundaryWords.contains(firstLower) || stopBoundaryWords.contains(lastLower) {
                        continue
                    }
                    let gap = text[firstRange.upperBound..<lastRange.lowerBound]
                    if gap.contains(where: { !($0.isWhitespace || $0 == "-" || $0 == "—" || $0 == "." || $0.isLetter || $0.isNumber) }) {
                        continue
                    }
                    if gap.contains("\n") { continue }
                }

                let combinedRaw = tokens[i..<(i + span)].map(\.text).joined(separator: " ")
                let combinedKey = phoneticKey(combinedRaw)
                guard combinedKey.count >= 3 else { continue }

                if let target = bestMatch(for: combinedKey, spoken: combinedRaw, entries: entries) {
                    let fullRange = firstRange.lowerBound..<lastRange.upperBound
                    if String(text[fullRange]) != target {
                        replacements.append((range: fullRange, target: target))
                    }
                    i += span
                    matched = true
                    break
                }
            }
            if !matched { i += 1 }
        }

        guard !replacements.isEmpty else { return text }
        var out = text
        for rep in replacements.reversed() {
            out.replaceSubrange(rep.range, with: rep.target)
        }
        return out
    }

    private static func bestMatch(for candidateKey: String, spoken: String, entries: [(target: String, keys: Set<String>)]) -> String? {
        // 1. Exact phonetic key match
        for entry in entries {
            if entry.keys.contains(candidateKey) {
                return entry.target
            }
        }
        // 2. Tight fuzzy match for longer brand/technical words. Only across alphabets ("телеграмм" -> "Telegram") and from the same
        // first letter: otherwise ordinary words turn into brands ("motion" -> "Notion", "cloud" -> "Claude", "сигма" -> "Figma").
        let spokenIsCyrillic = isCyrillic(spoken)
        var bestTarget: String?
        var bestDist = Int.max
        for entry in entries where isCyrillic(entry.target) != spokenIsCyrillic {
            for k in entry.keys where k.first == candidateKey.first {
                let minLen = min(k.count, candidateKey.count)
                guard minLen >= 5 else { continue }
                let maxAllowed = minLen >= 8 ? 2 : 1
                if abs(k.count - candidateKey.count) > maxAllowed { continue }
                let d = levenshtein(candidateKey, k)
                if d <= maxAllowed && d < bestDist {
                    bestDist = d
                    bestTarget = entry.target
                }
            }
        }
        return bestTarget
    }

    private static func isCyrillic(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }
    }

    // MARK: - Phonetic Key Generation (EN / RU / UK -> unified phonetic skeleton)

    private static func phoneticKeys(for raw: String) -> Set<String> {
        var keys = Set<String>()
        let base = phoneticKey(raw)
        if base.count >= 3 { keys.insert(base) }

        // Expand common spoken suffixes / acronyms for tech terms (e.g. "threejs" -> "trijes", "trijeies", "trijis")
        let lower = raw.lowercased().replacingOccurrences(of: "—", with: "").replacingOccurrences(of: "-", with: "").replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")
        if lower.hasSuffix("js") && lower.count > 2 {
            let stem = String(lower.dropLast(2))
            let stemKey = phoneticKey(stem)
            for sfx in ["js", "ds", "des", "jes", "jeies", "jees", "djs", "djes", "djeies"] {
                keys.insert(stemKey + sfx)
            }
        }
        if lower.hasPrefix("three") {
            let tail = String(lower.dropFirst(5))
            for prefix in ["tri", "fri", "sri", "3"] {
                let v = prefix + tail
                keys.insert(phoneticKey(v))
                if tail == "js" {
                    for sfx in ["js", "ds", "des", "jes", "jeies", "jees", "djs", "djes", "djeies"] {
                        keys.insert(phoneticKey(prefix) + sfx)
                    }
                }
            }
        }
        if lower.hasPrefix("un") && lower.count >= 5 {
            let tail = String(lower.dropFirst(2))
            keys.insert("an" + phoneticKey(tail))
        }
        return keys
    }

    private static func phoneticKey(_ raw: String) -> String {
        var s = raw.lowercased()
        // Normalize digits spoken as words
        s = s.replacingOccurrences(of: "three", with: "tri")
        s = s.replacingOccurrences(of: "3", with: "tri")
        // Normalize Cyrillic multi-letter spoken English letters
        s = s.replacingOccurrences(of: "джей", with: "j")
        s = s.replacingOccurrences(of: "джэй", with: "j")
        s = s.replacingOccurrences(of: "джес", with: "js")
        s = s.replacingOccurrences(of: "джс", with: "js")
        s = s.replacingOccurrences(of: "эй", with: "ei")
        s = s.replacingOccurrences(of: "эс", with: "s")
        s = s.replacingOccurrences(of: "ес", with: "s")
        // Cyrillic -> phonetic Latin
        let cyrMap: [Character: String] = [
            "а":"a", "б":"b", "в":"v", "г":"g", "ґ":"g", "д":"d", "е":"e", "є":"e", "ё":"o",
            "ж":"j", "з":"z", "и":"i", "і":"i", "ї":"i", "й":"i", "к":"k", "л":"l", "м":"m",
            "н":"n", "о":"o", "п":"p", "р":"r", "с":"s", "т":"t", "у":"u", "ф":"f", "х":"h",
            "ц":"ts", "ч":"ch", "ш":"sh", "щ":"sh", "ъ":"", "ы":"i", "ь":"", "э":"e", "ю":"u", "я":"a"
        ]
        var latin = ""
        latin.reserveCapacity(s.count)
        for ch in s {
            if let mapped = cyrMap[ch] {
                latin.append(mapped)
            } else if ch.isASCII && (ch.isLetter || ch.isNumber) {
                latin.append(ch)
            }
        }
        // English phonetic folding
        latin = latin.replacingOccurrences(of: "ph", with: "f")
        latin = latin.replacingOccurrences(of: "th", with: "t")
        latin = latin.replacingOccurrences(of: "ee", with: "i")
        latin = latin.replacingOccurrences(of: "ea", with: "i")
        latin = latin.replacingOccurrences(of: "oo", with: "u")
        latin = latin.replacingOccurrences(of: "ck", with: "k")
        latin = latin.replacingOccurrences(of: "qu", with: "kv")
        latin = latin.replacingOccurrences(of: "c", with: "k")
        latin = latin.replacingOccurrences(of: "w", with: "v")
        latin = latin.replacingOccurrences(of: "ai", with: "i")
        latin = latin.replacingOccurrences(of: "ay", with: "i")
        latin = latin.replacingOccurrences(of: "y", with: "i")
        latin = latin.replacingOccurrences(of: "dj", with: "j")
        latin = latin.replacingOccurrences(of: "dzh", with: "j")
        if latin.count >= 4 && latin.hasSuffix("e") {
            latin.removeLast()
        }

        // Collapse consecutive duplicate chars ("app" -> "ap", "antigravity" stays intact)
        var collapsed = ""
        var prev: Character?
        for ch in latin {
            if ch != prev {
                collapsed.append(ch)
                prev = ch
            }
        }
        return collapsed
    }

    private static func levenshtein(_ a: String, _ b: String) -> Int {
        let s = Array(a)
        let t = Array(b)
        let m = s.count
        let n = t.count
        if m == 0 { return n }
        if n == 0 { return m }
        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)
        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = s[i - 1] == t[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &curr)
        }
        return prev[n]
    }
}
