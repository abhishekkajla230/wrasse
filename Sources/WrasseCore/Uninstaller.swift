import Foundation

public struct AppFiles: Sendable {
    public var appSize: Int64
    public var extras: [(path: String, size: Int64)]
    public var kept: [String]
    public init(appSize: Int64, extras: [(path: String, size: Int64)], kept: [String]) { self.appSize = appSize; self.extras = extras; self.kept = kept }
    public var total: Int64 { appSize + extras.reduce(0) { $0 + $1.size } }
}

public struct Uninstaller: Sendable {
    let lib: String, apps: AppIndex, guardrail: SafetyGuard, fullAccess: Bool
    public init(home: URL, apps: AppIndex, guardrail: SafetyGuard, fullAccess: Bool) {
        lib = home.resolvingSymlinksInPath().path + "/Library"; self.apps = apps; self.guardrail = guardrail; self.fullAccess = fullAccess
    }

    /// Everything that belongs to exactly this app, and to no other installed app.
    public func files(for app: AppInfo) -> AppFiles {
        let id = app.bundleID.lowercased(), name = normal(app.name)
        let others = apps.apps.filter { $0.path != app.path }
        let nameIsUnique = name.count >= 3 && !others.contains { normal($0.name) == name }
        let duplicate = others.contains { $0.bundleID.lowercased() == id }
        let idParts = id.split(separator: ".").map(String.init)
        let maker = idParts.count >= 3 ? normal(idParts[1]) : nil, lastPart = normal(idParts.last ?? "")
        let shortName = maker.map { name.hasPrefix($0) ? String(name.dropFirst($0.count)) : name } ?? name
        var hits: [String] = [], kept: [String] = []
        let folders = ["Application Support", "Caches", "Preferences", "Saved Application State", "HTTPStorages", "WebKit", "Logs", "LaunchAgents"]
            + (fullAccess ? ["Containers", "Application Scripts"] : [])
        if !duplicate { // A second copy of the app still needs these files.
            for f in folders {
                for n in children("\(lib)/\(f)") {
                    var stem = n.lowercased()
                    for x in [".plist", ".savedstate", ".binarycookies"] where stem.hasSuffix(x) { stem = String(stem.dropLast(x.count)) }
                    // Some makers nest their apps, such as Google/Chrome.
                    if let maker, ["Application Support", "Caches"].contains(f), normal(n) == maker {
                        for inner in children("\(lib)/\(f)/\(n)") where [name, shortName, lastPart].contains(normal(inner)) && normal(inner).count >= 3 {
                            let p = "\(lib)/\(f)/\(n)/\(inner)"
                            if guardrail.refusal(p) == nil { hits.append(p) } else { kept.append(p) }
                        }
                    }
                    let byID = stem == id || (stem.hasPrefix(id + ".") && !others.contains { o in
                        let k = o.bundleID.lowercased(); return k.count > id.count && (stem == k || stem.hasPrefix(k + "."))
                    })
                    let byName = nameIsUnique && ["Application Support", "Caches", "Logs"].contains(f) && normal(n) == name
                    guard byID || byName else { continue }
                    let p = "\(lib)/\(f)/\(n)"
                    if guardrail.refusal(p) == nil { hits.append(p) } else { kept.append(p) }
                }
            }
        }
        return AppFiles(appSize: measure(app.path).bytes, extras: hits.map { ($0, measure($0).bytes) }.sorted { $0.1 > $1.1 }, kept: kept)
    }
}
