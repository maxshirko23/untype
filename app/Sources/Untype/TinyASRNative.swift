import Darwin
import Foundation

struct NativeTranscribeResult {
    let text: String
    let sttMs: Int
}

final class TinyASRNative {
    private typealias FnLoadFile = @convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>, UnsafeMutablePointer<CChar>, Int) -> UnsafeMutableRawPointer?
    private typealias FnSetParaFile = @convention(c) (UnsafeMutableRawPointer, UnsafePointer<CChar>, UnsafeMutablePointer<CChar>, Int) -> Int32
    private typealias FnSetThreads = @convention(c) (UnsafeMutableRawPointer, UInt32) -> Void
    private typealias FnFree = @convention(c) (UnsafeMutableRawPointer) -> Void
    private typealias FnFileNew = @convention(c) (UnsafeMutableRawPointer, UnsafePointer<CChar>, UInt32, UnsafeMutablePointer<CChar>, Int) -> UnsafeMutableRawPointer?
    private typealias FnFileSetContext = @convention(c) (UnsafeMutableRawPointer, UnsafePointer<CChar>, UnsafePointer<CChar>?, UnsafePointer<CChar>?, Float) -> Void
    private typealias FnFilePush = @convention(c) (UnsafeMutableRawPointer, UnsafePointer<Float>, Int) -> Void
    private typealias FnFileFinish = @convention(c) (UnsafeMutableRawPointer) -> Void
    private typealias FnFileNext = @convention(c) (UnsafeMutableRawPointer) -> UnsafePointer<CChar>?
    private typealias FnFileFree = @convention(c) (UnsafeMutableRawPointer) -> Void

    private typealias FnLidLoad = @convention(c) (UnsafePointer<UInt8>, Int) -> UnsafeMutableRawPointer?
    private typealias FnLidSetThreads = @convention(c) (UnsafeMutableRawPointer, UInt32) -> Void
    private typealias FnLidSetVad = @convention(c) (UnsafeMutableRawPointer, UnsafePointer<UInt8>, Int) -> Int32
    private typealias FnLidDetect = @convention(c) (UnsafeMutableRawPointer, UnsafePointer<Float>, Int, UnsafePointer<CChar>, UnsafeMutablePointer<CChar>, Int, UnsafeMutablePointer<Float>) -> Int32
    private typealias FnLidFree = @convention(c) (UnsafeMutableRawPointer) -> Void

    private let queue = DispatchQueue(label: "untype.tinyasr.native", qos: .userInitiated)
    private var dlHandle: UnsafeMutableRawPointer?
    private var modelsPtr: UnsafeMutableRawPointer?
    private var lidPtr: UnsafeMutableRawPointer?

    private var fnLoadFile: FnLoadFile?
    private var fnSetParaFile: FnSetParaFile?
    private var fnSetThreads: FnSetThreads?
    private var fnFree: FnFree?
    private var fnFileNew: FnFileNew?
    private var fnFileSetContext: FnFileSetContext?
    private var fnFilePush: FnFilePush?
    private var fnFileFinish: FnFileFinish?
    private var fnFileNext: FnFileNext?
    private var fnFileFree: FnFileFree?
    private var fnLidLoad: FnLidLoad?
    private var fnLidSetThreads: FnLidSetThreads?
    private var fnLidSetVad: FnLidSetVad?
    private var fnLidDetect: FnLidDetect?
    private var fnLidFree: FnLidFree?

    private(set) var isReady: Bool = false

    private static func resolvePaths() -> (dylib: URL, modelsDir: URL)? {
        let fm = FileManager.default
        let supportDir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Untype/tinyasr")

        let dylibCandidates: [URL?] = [
            Bundle.main.privateFrameworksURL?.appendingPathComponent("libtinyasr.dylib"),
            Bundle.main.resourceURL?.appendingPathComponent("tinyasr/libtinyasr.dylib"),
            supportDir.appendingPathComponent("libtinyasr.dylib")
        ]
        let modelsCandidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("models"),
            Bundle.main.resourceURL?.appendingPathComponent("tinyasr/models"),
            supportDir.appendingPathComponent("models")
        ]

        guard let dylib = dylibCandidates.compactMap({ $0 }).first(where: { fm.fileExists(atPath: $0.path) }),
              let models = modelsCandidates.compactMap({ $0 }).first(where: { fm.fileExists(atPath: $0.appendingPathComponent("en-ru-uk.tzf").path) }) else {
            return nil
        }
        return (dylib, models)
    }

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
        guard let paths = Self.resolvePaths() else {
            throw NSError(domain: "UntypeASR", code: 1, userInfo: [NSLocalizedDescriptionKey: "TinyASR models not found"])
        }

        guard let handle = dlopen(paths.dylib.path, RTLD_NOW | RTLD_LOCAL) else {
            let msg = dlerror().map { String(cString: $0) } ?? "dlopen failed"
            throw NSError(domain: "UntypeASR", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        self.dlHandle = handle

        func sym<T>(_ name: String) throws -> T {
            guard let ptr = dlsym(handle, name) else {
                throw NSError(domain: "UntypeASR", code: 3, userInfo: [NSLocalizedDescriptionKey: "Missing symbol \(name)"])
            }
            return unsafeBitCast(ptr, to: T.self)
        }

        fnLoadFile = try sym("tinyasr_load_file")
        fnSetParaFile = try sym("tinyasr_set_para_file")
        fnSetThreads = try sym("tinyasr_set_threads")
        fnFree = try sym("tinyasr_free")
        fnFileNew = try sym("tinyasr_file_new")
        fnFileSetContext = try sym("tinyasr_file_set_context")
        fnFilePush = try sym("tinyasr_file_push")
        fnFileFinish = try sym("tinyasr_file_finish")
        fnFileNext = try sym("tinyasr_file_next")
        fnFileFree = try sym("tinyasr_file_free")
        fnLidLoad = try sym("tinylid_load")
        fnLidSetThreads = try sym("tinylid_set_threads")
        fnLidSetVad = try sym("tinylid_set_vad")
        fnLidDetect = try sym("tinylid_detect")
        fnLidFree = try sym("tinylid_free")

        let asrPath = paths.modelsDir.appendingPathComponent("en-ru-uk.tzf").path
        let vadPath = paths.modelsDir.appendingPathComponent("silero_vad.onnx").path
        let paraPath = paths.modelsDir.appendingPathComponent("tinypar.tpar").path
        let lidPath = paths.modelsDir.appendingPathComponent("tinylid.bin")

        var errBuf = [CChar](repeating: 0, count: 512)
        guard let mPtr = asrPath.withCString({ asrC in
            vadPath.withCString { vadC in
                fnLoadFile?(asrC, vadC, &errBuf, errBuf.count)
            }
        }) else {
            let msg = String(cString: errBuf)
            throw NSError(domain: "UntypeASR", code: 4, userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "tinyasr_load_file failed" : msg])
        }
        self.modelsPtr = mPtr

        if FileManager.default.fileExists(atPath: paraPath) {
            _ = paraPath.withCString { fnSetParaFile?(mPtr, $0, &errBuf, errBuf.count) }
        }
        fnSetThreads?(mPtr, 4)

        if let lidData = try? Data(contentsOf: lidPath) {
            let lPtr: UnsafeMutableRawPointer? = lidData.withUnsafeBytes { raw in
                guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
                return fnLidLoad?(base, lidData.count)
            }
            if let lPtr = lPtr {
                self.lidPtr = lPtr
                fnLidSetThreads?(lPtr, 4)
                if let vadData = try? Data(contentsOf: URL(fileURLWithPath: vadPath)) {
                    vadData.withUnsafeBytes { raw in
                        if let base = raw.bindMemory(to: UInt8.self).baseAddress {
                            _ = fnLidSetVad?(lPtr, base, vadData.count)
                        }
                    }
                }
            }
        }

        isReady = true
        NSLog("[Untype] Native TinyASR loaded from %@", paths.modelsDir.path)
    }

    func shutdown() {
        queue.sync {
            if let l = lidPtr {
                fnLidFree?(l)
                lidPtr = nil
            }
            if let m = modelsPtr {
                fnFree?(m)
                modelsPtr = nil
            }
            if let h = dlHandle {
                dlclose(h)
                dlHandle = nil
            }
            isReady = false
        }
    }

    func transcribe(samples: [Float], language: String, dictionary: [String]) async throws -> NativeTranscribeResult {
        try await withCheckedThrowingContinuation { cont in
            queue.async { [weak self] in
                guard let self = self else {
                    cont.resume(throwing: NSError(domain: "UntypeASR", code: 0))
                    return
                }
                do {
                    let res = try self.transcribeSync(samples: samples, language: language, dictionary: dictionary)
                    cont.resume(returning: res)
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    private func transcribeSync(samples: [Float], language: String, dictionary: [String]) throws -> NativeTranscribeResult {
        guard isReady, let mPtr = modelsPtr else {
            throw NSError(domain: "UntypeASR", code: 5, userInfo: [NSLocalizedDescriptionKey: "Engine not ready"])
        }
        guard samples.count >= 2400 else { // < 0.15s
            return NativeTranscribeResult(text: "", sttMs: 0)
        }

        // Fast silence pre-check
        var sqSum: Float = 0
        for s in samples { sqSum += s * s }
        let rms = sqrt(sqSum / Float(samples.count))
        if rms < 0.0015 {
            return NativeTranscribeResult(text: "", sttMs: 0)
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
        guard let fPtr = lang.withCString({ fnFileNew?(mPtr, $0, 4, &errBuf, errBuf.count) }) else {
            let msg = String(cString: errBuf)
            throw NSError(domain: "UntypeASR", code: 6, userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "tinyasr_file_new failed" : msg])
        }
        defer { fnFileFree?(fPtr) }

        let biasTerms = Self.extractBiasTerms(from: dictionary)
        if !biasTerms.isEmpty {
            let terms = biasTerms.joined(separator: ", ")
            terms.withCString { fnFileSetContext?(fPtr, $0, nil, nil, 3.0) }
        }

        var words: [(text: String, join: Bool)] = []
        func drain() {
            while let rawPtr = fnFileNext?(fPtr) {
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
                fnFilePush?(fPtr, base.advanced(by: offset), cnt)
                drain()
                offset += cnt
            }
        }
        fnFileFinish?(fPtr)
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
        return NativeTranscribeResult(text: text, sttMs: ms)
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
        guard let lPtr = lidPtr, let fnDetect = fnLidDetect else { return "ru" }
        let sampleN = min(samples.count, 16000 * 60)
        var langBuf = [CChar](repeating: 0, count: 32)
        var prob: Float = 0
        let rc: Int32 = samples.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return 0 }
            return "ru,uk,en".withCString { cands in
                fnDetect(lPtr, base, sampleN, cands, &langBuf, langBuf.count, &prob)
            }
        }
        if rc == 1 {
            let detected = String(cString: langBuf).trimmingCharacters(in: .whitespacesAndNewlines)
            if !detected.isEmpty { return detected }
        }
        return "ru"
    }
}
