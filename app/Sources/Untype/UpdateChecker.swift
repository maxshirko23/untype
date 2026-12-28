import AppKit
import CryptoKit
import Foundation

struct UpdateManifest: Decodable, Equatable {
    let version: String
    let build: Int
    let minimumOS: String
    let architecture: String
    let url: String
    let sha256: String
    let size: Int64
    let notes: String?
}

@MainActor
final class UpdateChecker: ObservableObject {
    // Public Ed25519 key (base64); private key lives only on author's release machine.
    private static let publicKeyBase64 = "XZUUDB6hVZECLRWa/xjF3N28iy6+PKK+G6yAjebr/I0="
    private static let manifestURL = URL(string: "https://dev.maxshirko.me/un-type/version.json")!
    private static let sigURL = URL(string: "https://dev.maxshirko.me/un-type/version.json.sig")!
    private static let allowedHosts: Set<String> = ["dev.maxshirko.me", "maxshirko.me", "github.com", "objects.githubusercontent.com"]

    @Published var availableUpdate: UpdateManifest?
    @Published var isChecking: Bool = false
    @Published var isDownloading: Bool = false
    @Published var statusNote: String?

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.0.0"
    }

    func checkIfDue() {
        let last = UserDefaults.standard.double(forKey: "untype.lastUpdateCheck")
        let now = Date().timeIntervalSince1970
        if now - last > 12 * 3600 {
            Task { await checkNow(silent: true) }
        }
    }

    func checkNow(silent: Bool = false) async {
        guard !isChecking else { return }
        isChecking = true
        if !silent { statusNote = nil }
        defer { isChecking = false }

        do {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 12
            let session = URLSession(configuration: cfg)

            async let mReq = session.data(from: Self.manifestURL)
            async let sReq = session.data(from: Self.sigURL)
            let (mData, mResp) = try await mReq
            let (sData, sResp) = try await sReq

            guard let mh = mResp as? HTTPURLResponse, mh.statusCode == 200,
                  let sh = sResp as? HTTPURLResponse, sh.statusCode == 200 else {
                if !silent { statusNote = L10n.upToDate }
                return
            }

            // Verify Ed25519 signature over exact manifest bytes
            let sigText = String(data: sData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let pubRaw = Data(base64Encoded: Self.publicKeyBase64),
                  let sigRaw = Data(base64Encoded: sigText),
                  let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubRaw),
                  pubKey.isValidSignature(sigRaw, for: mData) else {
                NSLog("[Untype] Update manifest signature verification failed")
                return
            }

            let manifest = try JSONDecoder().decode(UpdateManifest.self, from: mData)
            guard manifest.architecture == "arm64",
                  let dlURL = URL(string: manifest.url),
                  dlURL.scheme == "https",
                  let host = dlURL.host, Self.allowedHosts.contains(host) else {
                return
            }

            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "untype.lastUpdateCheck")

            if Self.isNewer(remote: manifest.version, local: currentVersion) {
                availableUpdate = manifest
                statusNote = L10n.updateAvailable(manifest.version)
            } else {
                availableUpdate = nil
                if !silent { statusNote = L10n.upToDate }
            }
        } catch {
            if !silent { statusNote = L10n.upToDate }
        }
    }

    func downloadAndOpenUpdate() async {
        guard let update = availableUpdate,
              let url = URL(string: update.url),
              !isDownloading else { return }
        isDownloading = true
        statusNote = L10n.downloadingUpdate
        defer { isDownloading = false }

        do {
            let (tmpURL, resp) = try await URLSession.shared.download(from: url)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                throw NSError(domain: "UntypeUpdate", code: 1)
            }
            let data = try Data(contentsOf: tmpURL)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest.lowercased() == update.sha256.lowercased() else {
                try? FileManager.default.removeItem(at: tmpURL)
                statusNote = "Checksum mismatch"
                return
            }

            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let dest = downloads.appendingPathComponent("Untype-\(update.version).dmg")
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: tmpURL, to: dest)
            NSWorkspace.shared.open(dest)
            statusNote = nil
        } catch {
            statusNote = "Download failed"
        }
    }

    static func isNewer(remote: String, local: String) -> Bool {
        let r = remote.split(separator: ".").compactMap { Int($0) }
        let l = local.split(separator: ".").compactMap { Int($0) }
        let count = max(r.count, l.count)
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }
}
