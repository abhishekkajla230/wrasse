import AppKit
import WrasseCore

/// `Wrasse --report` prints what a scan would find. It only looks.
enum Report {
    static func run() {
        let done = DispatchSemaphore(value: 0)
        let open = NSWorkspace.shared.runningApplications.reduce(into: [String: String]()) { d, a in if let i = a.bundleIdentifier?.lowercased() { d[i] = a.localizedName ?? i } }
        Task.detached {
            let home = FileManager.default.homeDirectoryForCurrentUser, t = Date()
            let folders = [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
            let idx = AppIndex(folders: folders, system: ["/System/Applications", "/System/Library/CoreServices"].map { URL(fileURLWithPath: $0) }, useSpotlight: true)
            print("\(idx.apps.count) apps, \(String(format: "%.1f", Date().timeIntervalSince(t)))s")
            let all = await Scanner(ScanContext(home: home, fullAccess: false, running: open), apps: idx, guardrail: SafetyGuard(home: home, appFolders: folders)).run { _ in }
            for c in WrasseCore.Category.allCases {
                let l = all.filter { $0.category == c }.sorted { $0.size > $1.size }
                print("\n\(c.title): \(l.count), \(bytes(l.reduce(0) { $0 + $1.size }))")
                for f in l { print("  [\(f.safety.label)\(f.runningApp == nil ? "" : ", open")] \(bytes(f.size))  \(f.title)  (\(f.paths.count))") }
            }
            print("\nSafe now: \(bytes(all.filter(\.preselected).reduce(0) { $0 + $1.size })), scan took \(String(format: "%.1f", Date().timeIntervalSince(t)))s")
            done.signal()
        }
        done.wait()
    }
}
