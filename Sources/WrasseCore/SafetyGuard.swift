import Foundation

/// The last gate before anything moves. Every path passes through here again at clean time,
/// so a mistake in a scanning rule still cannot reach personal data.
public struct SafetyGuard: Sendable {
    public let home: String
    public let appFolders: [String]

    public init(home: URL, appFolders: [URL]) {
        self.home = home.resolvingSymlinksInPath().path
        self.appFolders = appFolders.map { $0.resolvingSymlinksInPath().path }
    }

    static let neverInside = [
        "Library/Keychains", "Library/Mail", "Library/Messages", "Library/Safari", "Library/Calendars",
        "Library/Mobile Documents", "Library/CloudStorage", "Library/Accounts", "Library/Cookies",
        "Library/Photos", "Library/Contacts", "Library/Group Containers", "Library/Application Support/AddressBook",
        "Library/Application Support/MobileSync", "Library/Application Support/CloudDocs",
        "Library/Containers/com.docker.docker",
        ".ssh", ".gnupg", ".aws", ".kube", ".config", ".docker", ".Trash",
    ]
    /// Password managers, wallets and authenticators: losing this data can be permanent.
    static let vaults = ["1password", "agilebits", "bitwarden", "keepass", "lastpass", "dashlane", "enpass", "strongbox",
                         "nordpass", "protonpass", "authy", "yubi", "ledger", "trezor", "exodus", "electrum", "metamask", "wallet", "bitcoin"]
    static let rebuildable: Set<String> = ["node_modules", ".next", "target", ".build"]
    static let personal = ["Documents", "Desktop", "Downloads", "Movies", "Music", "Pictures"]

    public static func isVault(_ name: String) -> Bool {
        let n = normal(name)
        return vaults.contains { n.contains($0) }
    }

    /// nil means allowed. Otherwise, the reason it is protected.
    public func refusal(_ path: String) -> String? {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        let p = url.path
        guard path.hasPrefix("/"), !path.contains("/../") else { return "The path isn't clear." }
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true { return "It's a link to somewhere else." }
        guard url.resolvingSymlinksInPath().path == p else { return "It's reached through a link." }

        if p.hasSuffix(".app"), appFolders.contains(where: { p.hasPrefix($0 + "/") }) {
            let id = Bundle(path: p)?.bundleIdentifier ?? ""
            return id.hasPrefix("com.apple.") ? "It's part of macOS." : nil
        }
        guard p.hasPrefix(home + "/") else { return "It's outside your home folder." }
        let rel = String(p.dropFirst(home.count + 1))
        let parts = rel.split(separator: "/").map(String.init)

        for n in Self.neverInside where rel == n || rel.hasPrefix(n + "/") || n.hasPrefix(rel + "/") { return "It can hold personal data." }
        if parts.contains(where: Self.isVault) { return "It may hold passwords or a wallet." }
        if parts[0] == "Library" {
            if parts.count < 3 { return "It's a main Library folder." }
            if parts[2].lowercased().hasPrefix("com.apple.") { return "It belongs to macOS." }
            return nil
        }
        if parts.count < 2 { return "It's a main folder in your home." }
        if Self.personal.contains(parts[0]) {
            // Here Wrasse may touch single files, or folders that tools can rebuild.
            if parts.contains(where: { $0.hasSuffix(".photoslibrary") || $0.hasSuffix(".musiclibrary") || $0.hasSuffix(".tvlibrary") }) { return "It's a media library." }
            if isFolder(p) { return "It's a personal folder." }
        } else if !parts[0].hasPrefix("."), isFolder(p), rel != "go/pkg/mod", !Self.rebuildable.contains(parts.last!) {
            return "It's a personal folder."
        }
        return nil
    }
}
