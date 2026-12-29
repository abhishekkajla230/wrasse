import Foundation

public struct ScanContext: Sendable {
    public var home: URL
    public var fullAccess: Bool
    /// bundle ID (lowercase) -> name of apps that are open now
    public var running: [String: String]
    public var now: Date
    public init(home: URL, fullAccess: Bool, running: [String: String], now: Date = Date()) {
        self.home = home.resolvingSymlinksInPath(); self.fullAccess = fullAccess; self.running = running; self.now = now
    }
}

public struct ScanEvent: Sendable {
    public var phase: Category
    public var done: Int
    public var total: Int
    public var looking: String
    public var new: [Finding]
}

public struct Scanner: Sendable {
    let ctx: ScanContext, apps: AppIndex, guardrail: SafetyGuard
    let lib: String, home: String

    public init(_ ctx: ScanContext, apps: AppIndex, guardrail: SafetyGuard) {
        self.ctx = ctx; self.apps = apps; self.guardrail = guardrail
        home = ctx.home.path; lib = home + "/Library"
    }

    struct Unit: Sendable { let label: String; let work: @Sendable () -> [Finding] }

    /// Runs one phase after another; inside a phase, folders are measured side by side.
    public func run(_ onEvent: @escaping @Sendable (ScanEvent) -> Void) async -> [Finding] {
        let plan = Category.allCases.map { ($0, units($0)) }
        let total = max(1, plan.reduce(0) { $0 + $1.1.count })
        let width = max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2))
        var done = 0
        var all: [Finding] = []
        for (phase, units) in plan {
            if Task.isCancelled { return all }
            onEvent(ScanEvent(phase: phase, done: done, total: total, looking: phase.title, new: []))
            await withTaskGroup(of: (String, [Finding]).self) { group in
                var next = units.makeIterator()
                func add() { if !Task.isCancelled, let u = next.next() { group.addTask { (u.label, u.work()) } } }
                for _ in 0..<width { add() }
                for await (label, found) in group {
                    done += 1; all += found
                    onEvent(ScanEvent(phase: phase, done: done, total: total, looking: label, new: found))
                    add()
                }
            }
        }
        return all
    }

    func units(_ c: Category) -> [Unit] {
        switch c {
        case .caches: return caches()
        case .leftovers: return leftovers()
        case .developer: return developer()
        case .logs: return [Unit(label: "Logs") { logs() }]
        case .installers: return [Unit(label: "Downloads") { installers() }]
        case .bigFiles: return (["Downloads", "Movies"] + (ctx.fullAccess ? ["Desktop", "Documents"] : [])).map { f in Unit(label: f) { bigFiles(f) } }
        }
    }

    /// Measures a candidate, drops what is protected or tiny, and notes if its app is open.
    func finish(_ f: Finding, min: Int64 = 1_000_000) -> [Finding] {
        var f = f
        if f.safety != .keep { f.paths = f.paths.filter { exists($0) && guardrail.refusal($0) == nil } }
        guard !f.paths.isEmpty else { return [] }
        for p in f.paths {
            let m = measure(p)
            f.size += m.bytes
            if let n = m.newest { f.lastChanged = max(f.lastChanged ?? n, n) }
        }
        f.runningApp = f.owners.lazy.compactMap { ctx.running[$0.lowercased()] }.first
        return f.size >= min ? [f] : []
    }
    func unit(_ f: Finding, min: Int64 = 1_000_000) -> Unit { Unit(label: f.title) { finish(f, min: min) } }
    func daysOld(_ d: Date?) -> Double { d.map { ctx.now.timeIntervalSince($0) / 86400 } ?? 0 }

    // MARK: Caches

    struct Tool { let name: String, title: String, safety: Safety, reason: String, after: String }
    static let again = "It downloads again when needed."
    static let tools: [Tool] = [
        .init(name: "Homebrew", title: "Homebrew downloads", safety: .safe, reason: "Installers Homebrew already used.", after: again),
        .init(name: "pip", title: "Python package cache", safety: .safe, reason: "Copies of Python packages you already installed.", after: again),
        .init(name: "Yarn", title: "Yarn cache", safety: .safe, reason: "Copies of JavaScript packages.", after: again),
        .init(name: "CocoaPods", title: "CocoaPods cache", safety: .safe, reason: "Copies of iOS code packages.", after: again),
        .init(name: "go-build", title: "Go build cache", safety: .safe, reason: "Half-finished build files.", after: "Your next Go build is slower once."),
        .init(name: "node-gyp", title: "Node build cache", safety: .safe, reason: "Build helpers for JavaScript packages.", after: again),
        .init(name: "typescript", title: "TypeScript cache", safety: .safe, reason: "Type files your code editor fetched.", after: again),
        .init(name: "org.swift.swiftpm", title: "Swift package cache", safety: .safe, reason: "Copies of Swift packages.", after: again),
        .init(name: "Firefox", title: "Firefox cache", safety: .safe, reason: "Saved bits of websites. Not your bookmarks or passwords.", after: "Some sites load slower the first time."),
        .init(name: "Google/Chrome", title: "Chrome cache", safety: .safe, reason: "Saved bits of websites. Not your bookmarks or passwords.", after: "Some sites load slower the first time."),
        .init(name: "ms-playwright", title: "Playwright test browsers", safety: .check, reason: "Whole browsers used for testing websites.", after: "Tests need them downloaded again."),
        .init(name: "Cypress", title: "Cypress test app", safety: .check, reason: "An app used for testing websites.", after: "Tests need it downloaded again."),
        .init(name: "JetBrains", title: "JetBrains cache", safety: .check, reason: "Mostly indexes, but it also holds your editor's Local History.", after: "You lose Local History and projects re-index."),
        .init(name: "pypoetry", title: "Poetry environments", safety: .check, reason: "Can hold the Python setups your projects run on.", after: "Affected projects need setting up again."),
    ]
    static let owners = ["Firefox": "org.mozilla.firefox", "Google/Chrome": "com.google.Chrome"]
    static let appleCaches: Set<String> = ["cloudkit", "geoservices", "familycircle", "passkit", "metadata", "askpermissiond", "gamekit", "animoji",
                                           "googlesoftwareupdate", "google", "homekit", "temporaryitems", "wrasse"]

    func caches() -> [Unit] {
        var out: [Unit] = []
        for t in Self.tools {
            out.append(unit(Finding(title: t.title, category: .caches, safety: t.safety, paths: ["\(lib)/Caches/\(t.name)"],
                                    reason: t.reason, after: t.after, owners: Self.owners[t.name].map { [$0] } ?? [])))
        }
        let known = Set(Self.tools.map(\.name))
        for n in children(lib + "/Caches") where !known.contains(n) && !Self.appleCaches.contains(n.lowercased()) && !n.lowercased().hasPrefix("com.apple.") && !n.lowercased().contains("wrasse") {
            let p = "\(lib)/Caches/\(n)"
            guard isFolder(p) else { continue }
            let id = AppIndex.appID(from: n)
            if let id, !apps.stillInUse(id) { continue } // handled as a leftover
            if let a = id.flatMap(apps.app(for:)) ?? apps.app(named: n) {
                out.append(unit(Finding(title: "\(a.name) cache", category: .caches, safety: .safe, paths: [p],
                                        reason: "Temporary files \(a.name) made to load faster.", after: "\(a.name) rebuilds what it needs.", owners: [a.bundleID])))
            } else if let id {
                out.append(unit(Finding(title: "\(AppIndex.friendlyName([id])) helper cache", category: .caches, safety: .check, paths: [p],
                                        reason: "Temporary files from a helper of an app you have.", after: "The helper rebuilds what it needs.")))
            } else {
                out.append(unit(Finding(title: n, category: .caches, safety: .check, paths: [p],
                                        reason: "It's in the cache folder, but I don't recognise the app.", after: "The app that made it should rebuild it.")))
            }
        }
        // Apps built on Chromium keep extra caches beside their real data. Only the cache folders are listed.
        let parts = ["Cache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache", "CachedData", "CachedExtensionVSIXs"]
        for n in children(lib + "/Application Support") {
            let base = "\(lib)/Application Support/\(n)"
            guard exists(base + "/Code Cache") || exists(base + "/GPUCache") else { continue }
            let a = apps.app(named: n)
            let name = a?.name ?? n
            out.append(unit(Finding(title: "\(name) web cache", category: .caches, safety: a == nil ? .check : .safe, paths: parts.map { base + "/" + $0 },
                                    reason: "Temporary web files. Your \(name) account and settings stay.", after: "\(name) opens a little slower once.", owners: a.map { [$0.bundleID] } ?? [])))
        }
        return out
    }

    // MARK: Leftovers

    func leftovers() -> [Unit] {
        let light = ["Caches", "Preferences", "Saved Application State", "HTTPStorages", "WebKit", "Logs"]
        // Other apps' containers make macOS ask for permission, so they wait for Full Disk Access.
        let heavy = ["Application Support"] + (ctx.fullAccess ? ["Containers", "Application Scripts"] : [])
        var groups: [String: (ids: [String], paths: [String], heavy: Bool)] = [:]
        for f in light + heavy {
            for n in children("\(lib)/\(f)") {
                guard let id = AppIndex.appID(from: n), !apps.stillInUse(id), !SafetyGuard.isVault(id) else { continue }
                let maker = AppIndex.vendor(id.lowercased())! // One entry per maker, so the list stays short.
                var g = groups[maker] ?? ([], [], false)
                if !g.ids.contains(id) { g.ids.append(id) }
                g.paths.append("\(lib)/\(f)/\(n)")
                g.heavy = g.heavy || heavy.contains(f)
                groups[maker] = g
            }
        }
        let support = children(lib + "/Application Support")
        var out: [Unit] = groups.sorted { $0.key < $1.key }.map(\.value).map { g in
            let last = AppIndex.friendlyName(g.ids)
            var paths = g.paths, heavy = g.heavy
            if last.count >= 4, let twin = support.first(where: { normal($0) == normal(last) }), apps.app(named: twin) == nil {
                paths.append("\(lib)/Application Support/\(twin)"); heavy = true
            }
            let f = Finding(title: last, category: .leftovers, safety: heavy ? .check : .safe, paths: paths,
                            reason: heavy ? "I can't find this app on your Mac, but its data is still here. It could include things you made in it."
                                          : "I can't find this app on your Mac. Only its settings and temporary files are left.",
                            after: heavy ? "If you reinstall the app, it may start fresh." : "Nothing, unless you reinstall it. Then its settings reset.")
            return Unit(label: f.title) {
                finish(f, min: 1).map { // Recently changed means something may still be using it.
                    var f = $0
                    if f.safety == .safe, daysOld(f.lastChanged) < 30 {
                        f.safety = .check; f.reason = "I can't find this app, but something changed these files in the last month."
                    }
                    return f
                }
            }
        }
        for n in children(lib + "/LaunchAgents") where n.hasSuffix(".plist") {
            let p = "\(lib)/LaunchAgents/\(n)"
            guard let d = NSDictionary(contentsOfFile: p),
                  let prog = d["Program"] as? String ?? (d["ProgramArguments"] as? [String])?.first,
                  prog.hasPrefix("/"), !prog.hasPrefix("/Volumes/"), !exists(prog) else { continue }
            out.append(unit(Finding(title: "Broken startup item: \(n.dropLast(6))", category: .leftovers, safety: .check, paths: [p],
                                    reason: "Your Mac tries to start this at login, but the program is gone.", after: "Your Mac stops trying to start it."), min: 1))
        }
        return out
    }

    // MARK: Developer files

    func developer() -> [Unit] {
        func f(_ t: String, _ s: Safety, _ rel: [String], _ r: String, _ a: String, _ o: [String] = []) -> Unit {
            unit(Finding(title: t, category: .developer, safety: s, paths: rel.map { home + "/" + $0 }, reason: r, after: a, owners: o))
        }
        let xc = ["com.apple.dt.Xcode"]
        var out = [
            f("Xcode build files", .safe, ["Library/Developer/Xcode/DerivedData"], "Files Xcode makes while building. Your code isn't in here.", "Your next build is slower once.", xc),
            f("Simulator caches", .safe, ["Library/Developer/CoreSimulator/Caches"], "Temporary files for the iPhone simulator.", "They rebuild when needed.", ["com.apple.iphonesimulator"]),
            f("Old iPhone support files", .check, ["Library/Developer/Xcode/iOS DeviceSupport"], "Helps Xcode talk to iPhones you've plugged in.", "Xcode copies it again from your iPhone.", xc),
            f("Xcode archives", .check, ["Library/Developer/Xcode/Archives"], "Finished builds of your apps. You may need them to read crash reports.", "You can't re-upload those exact builds.", xc),
            f("npm cache", .safe, [".npm/_cacache"], "Copies of JavaScript packages.", Self.again),
            f("Bun cache", .safe, [".bun/install/cache"], "Copies of JavaScript packages.", Self.again),
            f("uv cache", .safe, [".cache/uv"], "Copies of Python packages.", Self.again),
            f("pip cache", .safe, [".cache/pip"], "Copies of Python packages.", Self.again),
            f("Rust downloads", .safe, [".cargo/registry/cache"], "Copies of Rust packages.", Self.again),
            f("Gradle cache", .safe, [".gradle/caches"], "Copies of Java and Android packages.", Self.again, ["com.google.android.studio"]),
            f("pnpm store", .check, ["Library/pnpm/store"], "Packages shared by your JavaScript projects.", Self.again),
            f("Maven packages", .check, [".m2/repository"], "Java packages. May include ones you built yourself.", Self.again),
            f("Go packages", .check, ["go/pkg/mod"], "Go packages your projects use.", Self.again),
            f("Hugging Face models", .check, [".cache/huggingface"], "AI models you downloaded.", "Big downloads if you want them back."),
            f("Ollama models", .check, [".ollama/models"], "AI models that run on your Mac.", "Big downloads if you want them back."),
        ]
        if ctx.fullAccess {
            out.append(f("Docker data", .keep, ["Library/Containers/com.docker.docker"], "Your containers and databases live here. Clean it from inside Docker.", ""))
        }
        for r in ["Developer", "Projects", "projects", "Code", "code", "src", "dev", "repos", "workspace", "GitHub"].reduce(into: [String](), { a, n in
            // Macs ignore upper and lower case in names, so avoid listing the same folder twice.
            if children(home).contains(n) { a.append(n) }
        }) {
            out.append(Unit(label: "~/" + r) { projects(home + "/" + r) })
        }
        return out
    }

    /// Rebuildable folders inside projects nobody has touched for two months.
    func projects(_ root: String) -> [Finding] {
        var out: [Finding] = []
        func look(_ dir: String, _ depth: Int) {
            if Task.isCancelled { return }
            let names = children(dir), set = Set(names)
            var junk: [String] = []
            if set.contains("package.json") { junk += ["node_modules", ".next"].filter(set.contains) }
            if set.contains("Cargo.toml"), set.contains("target") { junk.append("target") }
            if set.contains("Package.swift"), set.contains(".build") { junk.append(".build") }
            if !junk.isEmpty {
                let newest = names.filter { !junk.contains($0) }.compactMap { (try? FileManager.default.attributesOfItem(atPath: dir + "/" + $0))?[.modificationDate] as? Date }.max()
                if daysOld(newest) > 60 {
                    out += finish(Finding(title: "\((dir as NSString).lastPathComponent) (project)", category: .developer, safety: .check, paths: junk.map { dir + "/" + $0 },
                                          reason: "Downloaded and built files in a project you haven't touched for two months. Your code stays.", after: "Reinstall its packages before you run it again."), min: 20_000_000)
                }
            }
            guard depth > 0 else { return }
            for n in names where !n.hasPrefix(".") && !junk.contains(n) && n != "node_modules" {
                let p = dir + "/" + n
                if isFolder(p), (try? FileManager.default.destinationOfSymbolicLink(atPath: p)) == nil { look(p, depth - 1) }
            }
        }
        look(root, 4)
        return out
    }

    // MARK: Logs, installers, big files

    func logs() -> [Finding] {
        let old = children(lib + "/Logs").map { "\(lib)/Logs/\($0)" }.filter { p in
            let n = (p as NSString).lastPathComponent
            if let id = AppIndex.appID(from: n), !apps.stillInUse(id) { return false }
            guard let d = measure(p).newest else { return false }
            return daysOld(d) > 7
        }
        return finish(Finding(title: "App logs older than a week", category: .logs, safety: .safe, paths: old,
                              reason: "Notes apps write for troubleshooting.", after: "Nothing you'd notice."))
    }

    static let setupTypes: Set<String> = ["dmg", "pkg", "xip", "mpkg"]

    func installers() -> [Finding] {
        (["Downloads"] + (ctx.fullAccess ? ["Desktop"] : [])).flatMap { folder in
            children("\(home)/\(folder)").flatMap { n -> [Finding] in
                let p = "\(home)/\(folder)/\(n)"
                guard Self.setupTypes.contains((n as NSString).pathExtension.lowercased()), !isFolder(p),
                      let d = (try? FileManager.default.attributesOfItem(atPath: p))?[.modificationDate] as? Date, daysOld(d) > 14 else { return [] }
                let k = normal(n)
                let match = daysOld(d) > 30 ? apps.apps.first { normal($0.name).count >= 4 && k.hasPrefix(normal($0.name)) } : nil
                return finish(Finding(title: n, category: .installers, safety: match == nil ? .check : .safe, paths: [p],
                                      reason: match.map { "\($0.name) is already installed, so its setup file is done." } ?? "A setup file that's been sitting here for over two weeks.",
                                      after: "You can download it again from the maker."))
            }
        }
    }

    func bigFiles(_ folder: String) -> [Finding] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentModificationDateKey, .contentAccessDateKey, .addedToDirectoryDateKey]
        guard let e = FileManager.default.enumerator(at: ctx.home.appendingPathComponent(folder), includingPropertiesForKeys: Array(keys),
                                                     options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { return [] }
        var out: [Finding] = []
        for case let u as URL in e {
            if Task.isCancelled { break }
            if u.lastPathComponent == "node_modules" { e.skipDescendants(); continue }
            guard let v = try? u.resourceValues(forKeys: keys), v.isRegularFile == true, let s = v.totalFileAllocatedSize, s >= 250_000_000,
                  !Self.setupTypes.contains(u.pathExtension.lowercased()) else { continue }
            let last = [v.contentModificationDate, v.contentAccessDate, v.addedToDirectoryDate].compactMap { $0 }.max()
            guard daysOld(last) > 180, guardrail.refusal(u.path) == nil else { continue }
            out.append(Finding(title: u.lastPathComponent, category: .bigFiles, safety: .check, paths: [u.path], size: Int64(s),
                               reason: "Not opened or changed in over six months.", after: "It's your own file, so make sure you don't need it.", lastChanged: last))
        }
        return out
    }
}
