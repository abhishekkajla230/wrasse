import Foundation

public enum Safety: String, Codable, Sendable {
    case safe, check, keep
    public var label: String {
        switch self {
        case .safe: return "Safe"
        case .check: return "Check first"
        case .keep: return "Leave alone"
        }
    }
}

/// Also the order in which a scan runs.
public enum Category: String, Codable, CaseIterable, Identifiable, Sendable {
    case caches, leftovers, developer, logs, installers, bigFiles
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .caches: return "App caches"
        case .leftovers: return "Leftovers from deleted apps"
        case .developer: return "Developer files"
        case .logs: return "Old logs"
        case .installers: return "Old installers"
        case .bigFiles: return "Big forgotten files"
        }
    }
    public var blurb: String {
        switch self {
        case .caches: return "Temporary files that apps rebuild when they need them."
        case .leftovers: return "The app is gone, but these files stayed behind."
        case .developer: return "Build files and downloaded packages."
        case .logs: return "Diary files apps write and rarely read again."
        case .installers: return "Setup files you no longer need once the app is installed."
        case .bigFiles: return "Large files you haven't touched in six months."
        }
    }
    public var symbol: String {
        switch self {
        case .caches: return "square.stack.3d.up"
        case .leftovers: return "puzzlepiece.extension"
        case .developer: return "hammer"
        case .logs: return "doc.text"
        case .installers: return "shippingbox"
        case .bigFiles: return "film"
        }
    }
}

public struct Finding: Identifiable, Hashable, Sendable {
    public var id: String { category.rawValue + "|" + title + "|" + (paths.first ?? "") }
    public var title: String
    public var category: Category
    public var safety: Safety
    public var paths: [String]
    public var size: Int64
    /// Why Wrasse suggests this, in plain English.
    public var reason: String
    /// What the user will notice afterwards.
    public var after: String
    public var lastChanged: Date?
    /// Apps that must not be running while this is moved.
    public var owners: [String]
    public var runningApp: String?

    public init(title: String, category: Category, safety: Safety, paths: [String], size: Int64 = 0,
                reason: String, after: String, lastChanged: Date? = nil, owners: [String] = [], runningApp: String? = nil) {
        self.title = title; self.category = category; self.safety = safety; self.paths = paths
        self.size = size; self.reason = reason; self.after = after; self.lastChanged = lastChanged
        self.owners = owners; self.runningApp = runningApp
    }
    /// Wrasse only ticks things it is sure about, and never files of an app that is open.
    public var preselected: Bool { safety == .safe && runningApp == nil }
}

public func bytes(_ n: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
}

public func memory(_ n: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: n, countStyle: .memory)
}

public func roughTime(_ seconds: Double) -> String {
    if seconds < 5 { return "a few seconds" }
    if seconds < 55 { return "about \(Int((seconds / 5).rounded(.up)) * 5) seconds" }
    let m = Int((seconds / 60).rounded())
    return m <= 1 ? "about a minute" : "about \(m) minutes"
}
