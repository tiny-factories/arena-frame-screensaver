import Foundation
import ScreenSaver

enum ImageQuality: String, CaseIterable, Sendable {
    case small
    case medium
    case original

    var displayName: String {
        switch self {
        case .small: return "Small (faster)"
        case .medium: return "Medium"
        case .original: return "Original (largest)"
        }
    }
}

struct AppSettings: Sendable {
    private static var defaultsSuiteName: String {
        Bundle(for: ArenaFrameScreensaverView.self).bundleIdentifier ?? "dev.gndclouds.ArenaFrameScreensaver"
    }

    private static var defaults: ScreenSaverDefaults {
        ScreenSaverDefaults(forModuleWithName: defaultsSuiteName)!
    }

    private enum Keys {
        static let channelSlug = "channelSlug"
        static let dwellSeconds = "dwellSeconds"
        static let shuffle = "shuffle"
        static let imageQuality = "imageQuality"
        static let showCaption = "showCaption"
    }

    var channelSlug: String {
        get {
            let raw = Self.defaults.string(forKey: Keys.channelSlug) ?? "arena-influences"
            return Self.normalizeChannelInput(raw)
        }
        set {
            Self.defaults.set(Self.normalizeChannelInput(newValue), forKey: Keys.channelSlug)
        }
    }

    var dwellSeconds: Double {
        get {
            let v = Self.defaults.object(forKey: Keys.dwellSeconds) as? Double
            ?? Self.defaults.integer(forKey: Keys.dwellSeconds).doubleValue
            if v > 0 { return min(max(v, 3), 600) }
            return 8
        }
        set {
            Self.defaults.set(min(max(newValue, 3), 600), forKey: Keys.dwellSeconds)
        }
    }

    var shuffle: Bool {
        get { Self.defaults.bool(forKey: Keys.shuffle) }
        set {
            Self.defaults.set(newValue, forKey: Keys.shuffle)
        }
    }

    var imageQuality: ImageQuality {
        get {
            let raw = Self.defaults.string(forKey: Keys.imageQuality) ?? ImageQuality.medium.rawValue
            return ImageQuality(rawValue: raw) ?? .medium
        }
        set {
            Self.defaults.set(newValue.rawValue, forKey: Keys.imageQuality)
        }
    }

    var showCaption: Bool {
        get {
            if Self.defaults.object(forKey: Keys.showCaption) == nil { return true }
            return Self.defaults.bool(forKey: Keys.showCaption)
        }
        set {
            Self.defaults.set(newValue, forKey: Keys.showCaption)
        }
    }

    /// Single flush after batching writes from the options panel (avoids redundant `synchronize()` work).
    static func flushIfNeeded() {
        defaults.synchronize()
    }

    /// Accepts slug, or full Are.na channel URL; returns API channel slug (last path component).
    static func normalizeChannelInput(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("http://") || s.hasPrefix("https://") {
            if let url = URL(string: s), let host = url.host, host.contains("are.na") {
                let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let parts = path.split(separator: "/").map(String.init)
                if let last = parts.last, !last.isEmpty { return last }
            }
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let last = s.split(separator: "/").map(String.init).last, !last.isEmpty {
            return last
        }
        return s.isEmpty ? "arena-influences" : s
    }
}

private extension Int {
    var doubleValue: Double { Double(self) }
}
