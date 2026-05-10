import AppKit
import CryptoKit
import Foundation

actor ImageCache {
    static let shared = ImageCache()

    private let memory = NSCache<NSURL, NSImage>()
    private let diskFolder: URL

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        diskFolder = base.appendingPathComponent("ArenaFrameScreensaver/Cache", isDirectory: true)
        try? fm.createDirectory(at: diskFolder, withIntermediateDirectories: true)
        memory.countLimit = 24
    }

    func image(for remoteURL: URL) async throws -> NSImage {
        if let cached = memory.object(forKey: remoteURL as NSURL) {
            return cached
        }
        let local = diskURL(for: remoteURL)
        if FileManager.default.fileExists(atPath: local.path),
           let data = try? Data(contentsOf: local),
           let img = NSImage(data: data)
        {
            memory.setObject(img, forKey: remoteURL as NSURL)
            return img
        }

        var request = URLRequest(url: remoteURL)
        request.timeoutInterval = 60
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard let img = NSImage(data: data) else {
            throw URLError(.cannotDecodeContentData)
        }
        try? data.write(to: local, options: .atomic)
        memory.setObject(img, forKey: remoteURL as NSURL)
        return img
    }

    private func diskURL(for remoteURL: URL) -> URL {
        let hash = Self.sha256(remoteURL.absoluteString)
        let ext = remoteURL.pathExtension.isEmpty ? "img" : remoteURL.pathExtension
        return diskFolder.appendingPathComponent("\(hash).\(ext)")
    }

    private static func sha256(_ string: String) -> String {
        let digest = SHA256.hash(data: Data(string.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
