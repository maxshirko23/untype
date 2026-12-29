import Foundation

struct IOSTranscribeResult {
    let text: String
    let sttMs: Int
}

final class TinyASRBridge {
    static let shared = TinyASRBridge()

    private let queue = DispatchQueue(label: "me.maxshirko.untype.tinyasr", qos: .userInitiated)
    private var modelsPtr: UnsafeMutableRawPointer?
    private var lidPtr: UnsafeMutableRawPointer?
    private(set) var isReady: Bool = false

    private init() {}

    func loadAsync() async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self = self else {
                    cont.resume(throwing: NSError(domain: "UntypeASR", code: 0))
                    return
                }
                do {
                    try self.loadSync()
                    cont.resume()
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    private func loadSync() throws {
        if isReady { return }
        guard let resURL = Bundle.main.resourceURL else {
            throw NSError(domain: "UntypeASR", code: 1, userInfo: [NSLocalizedDescriptionKey: "Bundle resources unavailable"])
        }

        let modelsDir = FileManager.default.fileExists(atPath: resURL.appendingPathComponent("Models/en-ru-uk.tzf").path)
            ? resURL.appendingPathComponent("Models")
            : resURL

        let asrURL = modelsDir.appendingPathComponent("en-ru-uk.tzf")
        let vadURL = modelsDir.appendingPathComponent("silero_vad.onnx")
        let paraURL = modelsDir.appendingPathComponent("tinypar.tpar")
        let lidURL = modelsDir.appendingPathComponent("tinylid.bin")

        guard FileManager.default.fileExists(atPath: asrURL.path),
              FileManager.default.fileExists(atPath: vadURL.path) else {
            throw NSError(domain: "UntypeASR", code: 2, userInfo: [NSLocalizedDescriptionKey: "TinyASR model files missing in bundle"])
        }

        var errBuf = [CChar](repeating: 0, count: 512)
        guard let mPtr = asrURL.path.withCString({ asrC in
            vadURL.path.withCString { vadC in
                tinyasr_load_file(asrC, vadC, &errBuf, errBuf.count)
            }
        }) else {
            let msg = String(cString: errBuf)
            throw NSError(domain: "UntypeASR", code: 3, userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "tinyasr_load_file failed" : msg])
        }
        self.modelsPtr = mPtr

        if FileManager.default.fileExists(atPath: paraURL.path) {
            _ = paraURL.path.withCString { tinyasr_set_para_file(mPtr, $0, &errBuf, errBuf.count) }
        }
        tinyasr_set_threads(mPtr, 4)

        if let lidData = try? Data(contentsOf: lidURL) {
            let lPtr: UnsafeMutableRawPointer? = lidData.withUnsafeBytes { raw in
                guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
                return tinylid_load(base, lidData.count)
            }
            if let lPtr = lPtr {
                self.lidPtr = lPtr
                tinylid_set_threads(lPtr, 2)
                if let vadData = try? Data(contentsOf: vadURL) {
                    vadData.withUnsafeBytes { raw in
                        if let base = raw.bindMemory(to: UInt8.self).baseAddress {
                            _ = tinylid_set_vad(lPtr, base, vadData.count)
                        }
                    }
                }
            }
        }

        isReady = true
    }

    func transcribe(samples: [Float], language: String, dictionary: [String] = []) async throws -> IOSTranscribeResult {
        try await withCheckedThrowingContinuation { cont in
            queue.async { [weak self] in
                guard let self = self else {
                    cont.resume(throwing: NSError(domain: "UntypeASR", code: 0))
                    return
                }
                do {
                    if !self.isReady {
                        try self.loadSync()
                    }
                    let res = try self.transcribeSync(samples: samples, language: language, dictionary: dictionary)
                    cont.resume(returning: res)
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    private func transcribeSync(samples: [Float], language: String, dictionary: [String]) throws -> IOSTranscribeResult {
        guard let mPtr = modelsPtr else {
            throw NSError(domain: "UntypeASR", code: 4, userInfo: [NSLocalizedDescriptionKey: "Engine not initialized"])
        }
        guard samples.count >= 2400 else {
            return IOSTranscribeResult(text: "", sttMs: 0)
        }

        var sqSum: Float = 0
        for s in samples { sqSum += s * s }
        let rms = sqrt(sqSum / Float(samples.count))
        if rms < 0.0015 {
            return IOSTranscribeResult(text: "", sttMs: 0)
        }

        let t0 = Date()
        var lang = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lang.isEmpty || lang == "auto" {
            lang = detectLanguage(samples: samples)
        }
        if lang != "ru" && lang != "uk" && lang != "en" {
            lang = "ru"
        }

        var errBuf = [CChar](repeating: 0, count: 512)
        guard let fPtr = lang.withCString({ tinyasr_file_new(mPtr, $0, 4, &errBuf, errBuf.count) }) else {
            let msg = String(cString: errBuf)
            throw NSError(domain: "UntypeASR", code: 5, userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "tinyasr_file_new failed" : msg])
        }
        defer { tinyasr_file_free(fPtr) }

        // Pass dictionary terms as high-priority context biasing (title slot, boosted score 3.0)
        let biasTerms = Self.extractBiasTerms(from: dictionary)
        if !biasTerms.isEmpty {
            let joined = biasTerms.joined(separator: ", ")
            joined.withCString { tinyasr_file_set_context(fPtr, $0, nil, nil, 3.0) }
        }

        var words: [(text: String, join: Bool)] = []
        func drain() {
            while let rawPtr = tinyasr_file_next(fPtr) {
                let jsonStr = String(cString: rawPtr)
                if let data = jsonStr.data(using: .utf8),
                   let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    for obj in arr {
                        let txt = obj["text"] as? String ?? ""
                        let join = obj["join"] as? Bool ?? false
                        if !txt.isEmpty { words.append((txt, join)) }
                    }
                }
            }
        }

        let chunkSize = 16000 * 4
        samples.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            var offset = 0
            while offset < buf.count {
                let cnt = min(chunkSize, buf.count - offset)
                tinyasr_file_push(fPtr, base.advanced(by: offset), cnt)
                drain()
                offset += cnt
            }
        }
        tinyasr_file_finish(fPtr)
        drain()

        var parts: [String] = []
        for w in words {
            if w.join || w.text == "\n" || w.text == "\n\n" {
                parts.append(w.text)
            } else {
                if let last = parts.last, !last.hasSuffix("\n"), !last.hasSuffix(" ") {
                    parts.append(" ")
                }
                parts.append(w.text)
            }
        }

        let rawText = parts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        let text = Self.applyDictionary(rawText, dictionary: dictionary)
        let ms = Int(Date().timeIntervalSince(t0) * 1000)
        return IOSTranscribeResult(text: text, sttMs: ms)
    }

    private static func extractBiasTerms(from dictionary: [String]) -> [String] {
        var out: [String] = []
        for raw in dictionary.prefix(80) {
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

    private static func applyDictionary(_ text: String, dictionary: [String]) -> String {
        guard !text.isEmpty, !dictionary.isEmpty else { return text }
        var result = text
        for raw in dictionary {
            let item = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else { continue }
            let source: String
            let target: String
            if let pair = splitMapping(item) {
                source = pair.source
                target = pair.target
            } else {
                source = item
                target = item
            }
            let escaped = NSRegularExpression.escapedPattern(for: source)
            let pattern = "(?i)(?<![\\p{L}\\p{N}])" + escaped + "(?![\\p{L}\\p{N}])"
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let nsRange = NSRange(result.startIndex..<result.endIndex, in: result)
                let safeReplacement = NSRegularExpression.escapedTemplate(for: target)
                result = regex.stringByReplacingMatches(in: result, options: [], range: nsRange, withTemplate: safeReplacement)
            }
        }
        return result
    }

    private func detectLanguage(samples: [Float]) -> String {
        guard let lPtr = lidPtr else { return "ru" }
        let sampleN = min(samples.count, 16000 * 30)
        var langBuf = [CChar](repeating: 0, count: 32)
        var prob: Float = 0
        let rc: Int32 = samples.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return 0 }
            return "ru,uk,en".withCString { cands in
                tinylid_detect(lPtr, base, sampleN, cands, &langBuf, langBuf.count, &prob)
            }
        }
        if rc == 1 {
            let detected = String(cString: langBuf).trimmingCharacters(in: .whitespacesAndNewlines)
            if !detected.isEmpty { return detected }
        }
        return "ru"
    }
}
