// Tests for the parts that must never go wrong. Everything happens in a throwaway fake home folder.
import Foundation
@testable import WrasseCore

var failed = 0, passed = 0
func check(_ ok: Bool, _ what: String) { if ok { passed += 1 } else { failed += 1; print("FAIL  \(what)") } }

// Every test below runs with the internet lock on, as in the app.
check(!NetworkLock.isOn, "the lock check can tell when the lock is off")
check(NetworkLock.turnOn(), "the lock turns on")
do { // Try for real, but only to this Mac itself: without the lock this port says "refused", with it macOS says "not permitted".
    let s = socket(AF_INET, SOCK_STREAM, 0)
    var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = in_port_t(9).bigEndian; a.sin_addr.s_addr = inet_addr("127.0.0.1")
    let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
    check(s < 0 || (r != 0 && errno == EPERM), "macOS refuses a real connection"); if s >= 0 { close(s) }
}
check(run("/usr/bin/curl", ["-s", "-m", "3", "-o", "/dev/null", "-w", "%{http_code}", "http://127.0.0.1:9"]) == "000", "tools it starts can't connect either")

nonisolated(unsafe) let fm = FileManager.default
let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("wrasse-checks-\(UUID().uuidString)")
let home = root.appendingPathComponent("home"), appsDir = root.appendingPathComponent("Applications"), bin = root.appendingPathComponent("home/.Trash")
defer { try? fm.removeItem(at: root) }

func put(_ rel: String, mb: Double = 2, days: Double = 0, in base: URL = home) {
    let u = base.appendingPathComponent(rel)
    try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! Data(repeating: 7, count: Int(mb * 1_000_000)).write(to: u)
    try! fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -days * 86400)], ofItemAtPath: u.path)
}
func app(_ name: String, _ id: String) {
    let c = appsDir.appendingPathComponent("\(name).app/Contents")
    try! fm.createDirectory(at: c, withIntermediateDirectories: true)
    (["CFBundleIdentifier": id] as NSDictionary).write(to: c.appendingPathComponent("Info.plist"), atomically: true)
}
func has(_ rel: String) -> Bool { fm.fileExists(atPath: home.appendingPathComponent(rel).path) }
func at(_ rel: String) -> String { home.appendingPathComponent(rel).path }

app("Goo Surf", "com.goo.Surf"); put("Library/Application Support/Goo/Surf/profile"); put("Library/Application Support/Goo/Earth/x"); app("Notely", "com.maker.notely"); app("Browser", "org.web.browser"); app("Pro", "com.duo.app"); app("Pro Helper", "com.duo.app.helper"); app("Pages", "com.apple.pages")
put("Library/Caches/com.maker.notely/a"); put("Library/Caches/org.web.browser/a"); put("Library/Caches/com.apple.bird/a"); put("Library/Caches/MysteryTool/a")
put("Library/Caches/JetBrains/LocalHistory/a")
put("Library/Caches/com.gone.oldapp/a", days: 90); put("Library/Preferences/com.gone.oldapp.plist", mb: 0.01, days: 90)
put("Library/Caches/com.lost.painter/a", days: 90); put("Library/Application Support/Painter/drawing", days: 90)
put("Library/Preferences/com.fresh.thing.plist", mb: 0.01, days: 1)
put("Library/Preferences/com.maker.otherapp.plist", mb: 0.01, days: 90) // same maker as an installed app
put("Library/Application Support/com.agilebits.onepassword/vault", days: 400)
put("Library/Logs/Notely/old.log", days: 20); put("Library/Logs/Browser/new.log", days: 1)
put("Library/Keychains/login.keychain-db"); put("Library/Mobile Documents/x/file"); put(".ssh/id_ed25519", mb: 0.001)
put("Downloads/Notely-2.1.dmg", days: 60); put("Downloads/Unknown.pkg", days: 60); put("Downloads/fresh.dmg", days: 2); put("Downloads/thesis.pdf", days: 900)
put("Library/Developer/Xcode/DerivedData/x")
put("code/old/package.json", mb: 0.001, days: 100); put("code/old/node_modules/x", mb: 25, days: 100)
put("code/live/package.json", mb: 0.001, days: 1); put("code/live/node_modules/x", mb: 25)
put("Library/Application Support/Notely/notes.db"); put("Library/Application Support/com.duo.app.helper/x"); put("Library/Application Support/com.duo.app/x")
put("Library/Application Support/com.duo.app.updater/x")
try! fm.createSymbolicLink(atPath: at("Library/Caches/com.trick.link"), withDestinationPath: at("Downloads"))
(["Program": "/nowhere/gone"] as NSDictionary).write(toFile: { try! fm.createDirectory(atPath: at("Library/LaunchAgents"), withIntermediateDirectories: true); return at("Library/LaunchAgents/com.gone.agent.plist") }(), atomically: true)
try! fm.createDirectory(at: bin, withIntermediateDirectories: true)

let guardrail = SafetyGuard(home: home, appFolders: [appsDir])
let index = AppIndex(folders: [appsDir], useSpotlight: false)
let ctx = ScanContext(home: home, fullAccess: false, running: ["org.web.browser": "Browser"])
let found = await Scanner(ctx, apps: index, guardrail: guardrail).run { _ in }
func f(_ t: String) -> Finding? { found.first { $0.title == t } }
let listed = Set(found.flatMap(\.paths))

// What it finds
check(f("Notely cache")?.preselected == true, "an installed app's cache is safe")
check(f("Browser cache")?.safety == .safe && f("Browser cache")?.preselected == false, "an open app's cache is not ticked")
check(f("MysteryTool")?.safety == .check, "an unknown cache needs a look")
check(f("JetBrains cache")?.safety == .check, "caches with local history need a look")
check(f("Oldapp")?.safety == .safe && f("Oldapp")?.paths.count == 2, "a deleted app's cache and settings are one safe leftover")
check(f("Painter")?.safety == .check && f("Painter")?.paths.count == 2, "leftovers with real data need a look")
check(f("Thing")?.safety == .check, "recently changed leftovers need a look")
check(f("Otherapp") == nil, "same maker as an installed app is not a leftover")
check(f("Broken startup item: com.gone.agent") != nil, "a startup item whose program is gone is found")
check(f("Notely-2.1.dmg")?.safety == .safe, "installer of an installed app is safe")
check(f("Unknown.pkg")?.safety == .check && f("fresh.dmg") == nil, "other installers need a look; new ones are ignored")
check(f("old (project)")?.paths == [at("code/old/node_modules")] && f("live (project)") == nil, "only idle projects are offered, and only their packages")
check(f("App logs older than a week")?.paths == [at("Library/Logs/Notely")], "only old logs")
check(f("Xcode build files")?.preselected == true, "Xcode build files are safe")

check(AppIndex.friendlyName(["us.zoom.xos"]) == "Zoom" && AppIndex.friendlyName(["com.hnc.Discord"]) == "Discord" && AppIndex.friendlyName(["us.zoom.a", "us.zoom.b"]) == "Zoom", "leftovers get readable names")
check(Advisor.blocked([Finding(title: "c", category: .caches, safety: .safe, paths: ["/x"], size: 90_000_000, reason: "", after: "", runningApp: "Browser")])?.names == "Browser", "advice says which app to quit")

// What it must never list
for p in ["Library/Caches/com.apple.bird", "Library/Application Support/com.agilebits.onepassword", "Library/Keychains", "Downloads/thesis.pdf", "Library/Caches/com.trick.link", "Library/Application Support/Notely"] {
    check(!listed.contains(at(p)), "never lists \(p)")
}
check(Set(found.map(\.id)).count == found.count, "every finding is unique")
check(listed.count == found.flatMap(\.paths).count, "nothing is counted twice")

// The guard, asked directly
for p in ["", "Library", "Library/Caches", "Library/Application Support", "Documents", "Downloads", "Library/Keychains/login.keychain-db", ".ssh/id_ed25519", ".ssh",
          "Library/Mobile Documents/x", "Library/Preferences/com.apple.finder.plist", "Library/Caches/com.trick.link", "Library/Caches/com.trick.link/thesis.pdf",
          "Library/Application Support/com.agilebits.onepassword", "code/old", "code", "Library/Caches/../Keychains"] {
    check(guardrail.refusal(p.isEmpty ? home.path : home.path + "/" + p) != nil, "guard refuses ~/\(p)")
}
for p in ["/", "/System", "/Library/Caches/x", "/etc/hosts", "relative/path", appsDir.path, appsDir.path + "/Pages.app"] { check(guardrail.refusal(p) != nil, "guard refuses \(p)") }
check(guardrail.refusal(appsDir.path + "/Notely.app") == nil, "guard allows removing a normal app")

// Clean, undo, free
let cleaner = Cleaner(guardrail: guardrail) { u in
    let t = bin.appendingPathComponent(UUID().uuidString + "-" + u.lastPathComponent); try fm.moveItem(at: u, to: t); return t
}
let evil = Finding(title: "Bad rule", category: .caches, safety: .safe, paths: [at("Library/Keychains"), at("Documents"), "/etc/hosts"], size: 1, reason: "", after: "")
let r1 = cleaner.clean([f("Notely cache")!, f("Browser cache")!, f("Oldapp")!, evil], title: "Test", running: ctx.running)
check(!has("Library/Caches/com.maker.notely") && !has("Library/Caches/com.gone.oldapp") && !has("Library/Preferences/com.gone.oldapp.plist"), "chosen items moved")
check(has("Library/Caches/org.web.browser/a"), "an open app's files stayed")
check(has("Library/Keychains/login.keychain-db"), "a bad rule can't reach the keychain")
check(r1.session?.items.count == 3 && r1.skipped.count >= 2, "the report lists what moved and what didn't")
let store = History(folder: root.appendingPathComponent("support")); try! store.save([r1.session!])
let loaded = store.load().first!
put("Library/Caches/com.maker.notely/new")
let stuck = cleaner.restore(loaded)
check(stuck.map(\.original) == [at("Library/Caches/com.maker.notely")] && has("Library/Caches/com.maker.notely/new"), "undo never overwrites newer files")
check(has("Library/Caches/com.gone.oldapp/a") && has("Library/Preferences/com.gone.oldapp.plist"), "undo puts files back after a relaunch")

let r2 = cleaner.clean([f("Oldapp")!], title: "Test", running: [:]).session!
try! Data("mine".utf8).write(to: bin.appendingPathComponent("holiday.jpg"))
var swapped = r2; swapped.items.append(MovedItem(title: "x", original: at("x"), trashed: bin.appendingPathComponent("holiday.jpg").path, fileNumber: 1))
swapped.items.append(MovedItem(title: "x", original: at("x"), trashed: at("Downloads/thesis.pdf"), fileNumber: Cleaner.number(at("Downloads/thesis.pdf"))!))
_ = cleaner.free(swapped, trashFolder: bin.path)
check(r2.items.allSatisfy { !fm.fileExists(atPath: $0.trashed) }, "free removes what Wrasse moved")
check(has(".Trash/holiday.jpg"), "free leaves other things in the Trash")
check(has("Downloads/thesis.pdf"), "free never deletes outside the Trash")

// Uninstall
let un = Uninstaller(home: home, apps: index, guardrail: guardrail, fullAccess: false)
let duo = un.files(for: index.apps.first { $0.bundleID == "com.duo.app" }!).extras.map(\.path)
check(Set(duo) == [at("Library/Application Support/com.duo.app"), at("Library/Application Support/com.duo.app.updater")], "uninstall leaves another app's files alone")
let note = un.files(for: index.apps.first { $0.name == "Notely" }!).extras.map(\.path)
check(note.contains(at("Library/Application Support/Notely")) && note.contains(at("Library/Logs/Notely")), "uninstall finds files by app name")

check(un.files(for: index.apps.first { $0.name == "Goo Surf" }!).extras.map(\.path) == [at("Library/Application Support/Goo/Surf")], "uninstall finds nested folders, and only its own")

// Advice
let adv = Advisor.next(findings: found, unusedApps: [], fullAccess: false, free: 50, total: 100, spaceWaiting: 0)
check(adv.first?.action == .show(.leftovers) && adv.contains { $0.action == .fullAccess }, "advice puts leftovers first")
check(Advisor.next(findings: [], unusedApps: [], fullAccess: true, free: 50, total: 100, spaceWaiting: 0).count == 1, "advice knows when you're done")

// Optional: the real Trash, using one folder made here for the purpose.
if CommandLine.arguments.contains("--real-trash") {
    let h = fm.homeDirectoryForCurrentUser, dir = h.appendingPathComponent("Library/Caches/wrasse-selftest-\(UUID().uuidString)")
    try! fm.createDirectory(at: dir, withIntermediateDirectories: true); try! Data("test".utf8).write(to: dir.appendingPathComponent("a"))
    let c = Cleaner(guardrail: SafetyGuard(home: h, appFolders: []))
    let item = Finding(title: "Self test", category: .caches, safety: .safe, paths: [dir.path], size: 4, reason: "", after: "")
    let one = c.clean([item], title: "Self test", running: [:]).session
    check(one != nil && !fm.fileExists(atPath: dir.path), "real Trash: moves")
    if let one { check(c.restore(one).isEmpty && fm.fileExists(atPath: dir.path + "/a"), "real Trash: undo") }
    if let two = c.clean([item], title: "Self test", running: [:]).session {
        check(c.free(two, trashFolder: h.path + "/.Trash").isEmpty && !fm.fileExists(atPath: two.items[0].trashed), "real Trash: free")
    }
}

if CommandLine.arguments.contains("--real-trash") { // The same, for an app in /Applications.
    let u = URL(fileURLWithPath: "/Applications/WrasseSelfTest.app")
    if !fm.fileExists(atPath: u.path) {
        try! fm.createDirectory(at: u.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        (["CFBundleIdentifier": "test.wrasse.selftest"] as NSDictionary).write(to: u.appendingPathComponent("Contents/Info.plist"), atomically: true)
        let c = Cleaner(guardrail: SafetyGuard(home: fm.homeDirectoryForCurrentUser, appFolders: [URL(fileURLWithPath: "/Applications")]))
        let s = c.clean([Finding(title: "Self test", category: .leftovers, safety: .safe, paths: [u.path], size: 1, reason: "", after: "")], title: "Self test", running: [:]).session
        check(s != nil && !fm.fileExists(atPath: u.path), "real app folder: moves an app")
        if let s { check(c.free(s, trashFolder: fm.homeDirectoryForCurrentUser.path + "/.Trash").isEmpty, "real app folder: free") }
        try? fm.removeItem(at: u)
    }
}

print("\(passed) passed, \(failed) failed")
if failed > 0 { try? fm.removeItem(at: root); exit(1) }
