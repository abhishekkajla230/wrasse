import CoreServices
import Foundation

public struct AppInfo: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var name: String
    public var bundleID: String
    public var path: String
    public var lastUsed: Date?
    public init(name: String, bundleID: String, path: String, lastUsed: Date? = nil) {
        self.name = name; self.bundleID = bundleID; self.path = path; self.lastUsed = lastUsed
    }
}

/// Knows which apps are installed, so Wrasse can tell "in use" from "left behind".
public struct AppIndex: Sendable {
    public let apps: [AppInfo]
    let ids: Set<String>
    let vendors: Set<String>
    let names: Set<String>

    public init(folders: [URL], system: [URL] = [], useSpotlight: Bool) {
        var found: [AppInfo] = []
        var all: [AppInfo] = []
        func look(_ dir: String, _ depth: Int, _ removable: Bool) {
            for n in children(dir) {
                let p = dir + "/" + n
                if n.hasSuffix(".app") {
                    if let a = Self.read(p, dates: useSpotlight && removable) { all.append(a); if removable { found.append(a) } }
                } else if depth > 0, !n.hasPrefix("."), isFolder(p) { look(p, depth - 1, removable) }
            }
        }
        folders.forEach { look($0.path, 2, true) }
        system.forEach { look($0.path, 2, false) }
        if useSpotlight { // Apps kept anywhere else, such as Downloads or another drive.
            let known = Set(all.map(\.path))
            for p in run("/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"]).split(separator: "\n").map(String.init)
            where !known.contains(p) && !p.contains("/.Trash/") { if let a = Self.read(p, dates: false) { all.append(a) } }
        }
        apps = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        ids = Set(all.map { $0.bundleID.lowercased() })
        vendors = Set(ids.compactMap(Self.vendor))
        names = Set(all.map { normal($0.name) }.filter { $0.count >= 4 })
    }

    static func read(_ path: String, dates: Bool) -> AppInfo? {
        guard let d = NSDictionary(contentsOfFile: path + "/Contents/Info.plist"), let id = d["CFBundleIdentifier"] as? String else { return nil }
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        var used: Date?
        if dates, let item = MDItemCreate(nil, path as CFString) { used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date }
        return AppInfo(name: name, bundleID: id, path: path, lastUsed: used)
    }

    static func vendor(_ id: String) -> String? {
        let c = id.split(separator: ".")
        return c.count >= 2 ? c[0] + "." + c[1] : nil
    }

    public func app(for id: String) -> AppInfo? {
        let l = id.lowercased()
        return apps.first { $0.bundleID.lowercased() == l } ?? apps.first { l.hasPrefix($0.bundleID.lowercased() + ".") }
    }
    public func app(named n: String) -> AppInfo? { let k = normal(n); return apps.first { normal($0.name) == k } }

    /// Deliberately generous: if anything from the same maker is installed, it isn't called a leftover.
    public func stillInUse(_ id: String) -> Bool {
        let l = id.lowercased()
        if ids.contains(l) || ids.contains(where: { l.hasPrefix($0 + ".") || $0.hasPrefix(l + ".") }) { return true }
        if let v = Self.vendor(l), vendors.contains(v) { return true }
        let n = normal(l)
        return names.contains { n.contains($0) }
    }

    static let endings: Set<String> = ["com", "org", "net", "io", "app", "dev", "co", "me", "ai", "de", "in", "us", "uk", "eu", "fr", "tv", "jp", "cn", "ru",
                                       "ch", "nl", "se", "no", "it", "es", "at", "be", "pl", "cz", "ca", "au", "br", "kr", "xyz", "info", "sh", "so", "gg", "cc", "im", "is", "fm", "pro", "software", "tech"]
    /// Building blocks shared by many apps, and command-line tools that have no app to find.
    static let shared = ["org.sparkle-project", "com.crashlytics", "io.sentry", "com.plausiblelabs", "org.swift", "org.python", "org.nodejs",
                         "homebrew.", "com.github.", "io.github.", "com.electron.", "com.microsoft.appcenter", "org.gnu", "org.gnupg", "com.docker", "com.launchdarkly", "com.segment", "com.amplitude", "com.mixpanel", "io.branch", "com.bugsnag"]

    static let vague: Set<String> = ["app", "mac", "macos", "osx", "xos", "desktop", "studio", "x", "config", "updater", "launcher", "export", "hotkey", "xml",
                                     "mini", "helper", "client", "main", "electron", "agent", "daemon", "shared", "settings", "beta", "installer"]
    /// A name people recognise: "us.zoom.xos" -> "Zoom", "com.hnc.Discord" -> "Discord".
    static func friendlyName(_ ids: [String]) -> String {
        let parts = ids[0].split(separator: ".").map(String.init)
        let last = parts.last!, maker = parts[1]
        let code = last.count > 20 && last.contains(where: \.isNumber)
        let pick = Set(ids.map { $0.lowercased() }).count > 1 || vague.contains(last.lowercased()) || code ? maker : last
        return pick.prefix(1).uppercased() + pick.dropFirst()
    }

    /// "com.maker.App.savedState" -> "com.maker.App"; nil when it doesn't look like an app's ID.
    static func appID(from file: String) -> String? {
        var s = file
        for x in [".plist", ".savedState", ".binarycookies", ".ShipIt"] where s.hasSuffix(x) { s = String(s.dropLast(x.count)) }
        let c = s.split(separator: ".", omittingEmptySubsequences: false)
        guard c.count >= 3, !c.contains(""), !s.contains(" "), endings.contains(c[0].lowercased()) else { return nil }
        let l = s.lowercased()
        if l.hasPrefix("com.apple.") || shared.contains(where: { l.hasPrefix($0) }) { return nil }
        return s
    }
}

@discardableResult
func run(_ tool: String, _ args: [String]) -> String {
    let p = Process(); let out = Pipe()
    p.executableURL = URL(fileURLWithPath: tool); p.arguments = args
    p.standardOutput = out; p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return "" }
    let d = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(decoding: d, as: UTF8.self)
}
