import SwiftUI
import WrasseCore

/// Draws the app icon, and every screen with made-up data, for checking the design and for the project page.
@MainActor
enum Pictures {
    static func make(in dir: String) {
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        save(IconArt(), CGSize(width: 1024, height: 1024), dir + "/icon.png", dark: false)
        let day = 86400.0
        func f(_ t: String, _ c: WrasseCore.Category, _ s: Safety, _ gb: Double, _ r: String, _ a: String, open: String? = nil) -> Finding {
            Finding(title: t, category: c, safety: s, paths: ["/x/" + t], size: Int64(gb * 1e9), reason: r, after: a, lastChanged: Date(timeIntervalSinceNow: -day * 90), runningApp: open)
        }
        func model(_ stage: AppModel.Stage, _ screen: Screen = .clean) -> AppModel {
            let m = AppModel(demo: true)
            m.stage = stage; m.screen = screen; m.disk = (84_000_000_000, 494_000_000_000)
            m.findings = [
                f("Chrome cache", .caches, .safe, 1.9, "Saved bits of websites. Not your bookmarks or passwords.", "Some sites load slower the first time."),
                f("Spotify cache", .caches, .safe, 0.8, "Temporary files Spotify made to load faster.", "Spotify rebuilds what it needs.", open: "Spotify"),
                f("Sketchpad", .leftovers, .check, 1.2, "I can't find this app on your Mac, but its data is still here. It could include things you made in it.", "If you reinstall the app, it may start fresh."),
                f("Oldplayer", .leftovers, .safe, 0.04, "I can't find this app on your Mac. Only its settings and temporary files are left.", "Nothing, unless you reinstall it. Then its settings reset."),
                f("Xcode build files", .developer, .safe, 6.4, "Files Xcode makes while building. Your code isn't in here.", "Your next build is slower once."),
                f("App logs older than a week", .logs, .safe, 0.2, "Notes apps write for troubleshooting.", "Nothing you'd notice."),
                f("holiday-2023.mov", .bigFiles, .check, 4.1, "Not opened or changed in over six months.", "It's your own file, so make sure you don't need it."),
            ]
            m.chosen = Set(m.findings.filter(\.preselected).map(\.id))
            m.apps = [("Quick Sketch", 400.0), ("Calculator Plus", 300), ("Studio", 2), ("Reader", 9)].map { AppInfo(name: $0.0, bundleID: "demo." + $0.0, path: "/Applications/\($0.0).app", lastUsed: Date(timeIntervalSinceNow: -day * $0.1)) }
            m.appsLoaded = true; m.locked = true
            return m
        }
        func shot(_ name: String, _ m: AppModel) {
            for dark in [false, true] { save(Root().environmentObject(m), CGSize(width: 960, height: 680), "\(dir)/\(name)-\(dark ? "dark" : "light").png", dark: dark) }
        }
        shot("1-start", model(.start))
        let s = model(.scanning); s.phase = .developer; s.progress = 0.62; s.looking = "Xcode build files"; s.timeLeft = "about 15 seconds left"; s.findings.removeLast(2); shot("2-scanning", s)
        let r = model(.results); r.open = [.caches, .leftovers]; shot("3-results", r)
        let d = model(.done); let old = Session(date: Date(), title: "Cleaned 4 things", size: 8_540_000_000, items: [])
        d.report = CleanReport(session: old, skipped: [("Spotify cache", "Spotify is open. Quit it and clean again.")]); d.sessions = [old]; d.findings.removeAll { $0.safety == .safe }; shot("4-done", d)
        let u = model(.start, .uninstall); u.picked = u.apps[0]
        u.pickedFiles = AppFiles(appSize: 310_000_000, extras: [("/l/Application Support/Quick Sketch", 92_000_000), ("/l/Caches/demo.notes", 41_000_000), ("/l/Preferences/demo.notes.plist", 8_000)], kept: []); shot("5-uninstall", u)
        let sp = model(.start, .space); sp.folderItems = [("Library", 98.0, false), ("Movies", 41, false), ("Developer", 22, false), ("Downloads", 9, false), ("Documents", 0, true)].map { FolderSize(name: $0.0, path: "/h/" + $0.0, size: Int64($0.1 * 1e9), isFolder: true, locked: $0.2) }; shot("6-space", sp)
        let st = model(.start, .status); var v = Vitals(); v.cpu = 0.23; v.memoryUsed = 11_200_000_000; v.memoryTotal = 17_180_000_000; v.diskFree = 84_000_000_000; v.diskTotal = 494_000_000_000; v.uptime = 90000
        v.busiest = [("Studio", 41, 1_900_000_000), ("Browser", 12, 2_300_000_000), ("Music", 3, 310_000_000)]; st.vitals = v; shot("7-status", st)
        let h = model(.start, .history); var freed = Session(date: Date(timeIntervalSinceNow: -day * 30), title: "Uninstalled Oldplayer", size: 640_000_000, items: []); freed.state = .freed; h.sessions = [old, freed]; shot("8-history", h)
        shot("9-privacy", model(.start, .privacy))
    }

    /// Runs the real scan and app lookup through the real screens, without moving anything.
    static func live(_ dir: String) {
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let m = AppModel()
        func wait(_ s: Double, _ ok: () -> Bool) -> Bool {
            let end = Date(timeIntervalSinceNow: s)
            while !ok(), Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
            return ok()
        }
        print("internet lock on:", m.locked)
        m.scan()
        print("scan finished:", wait(60) { m.stage == .results }, "| items:", m.findings.count, "| ticked:", bytes(m.chosenSize), "| downloads blocked:", m.downloadsBlocked)
        m.open = [.leftovers]
        save(Root().environmentObject(m), CGSize(width: 960, height: 680), dir + "/live-results.png", dark: false)
        for a in m.apps.filter({ !$0.bundleID.hasPrefix("com.apple.") }).prefix(2) {
            m.pick(a); print("files found for an app:", wait(30) { m.pickedFiles != nil }, m.pickedFiles?.extras.count ?? -1)
        }
        m.look(at: m.home.path + "/Library"); print("space finished:", wait(60) { !m.folderBusy }, m.folderItems.count)
        let t = Task { await m.watchStatus() }
        print("status reads:", wait(8) { (m.vitals?.cpu ?? 0) > 0 }, memory(m.vitals?.memoryUsed ?? 0)); t.cancel()
    }

    static func save<V: View>(_ v: V, _ size: CGSize, _ path: String, dark: Bool) {
        let host = NSHostingView(rootView: v.frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        let w = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); w.isOpaque = false; w.backgroundColor = .clear; w.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
