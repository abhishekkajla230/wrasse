import AppKit
import SwiftUI
import WrasseCore

enum Screen: String, CaseIterable, Identifiable {
    case clean, uninstall, space, status, history, privacy
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clean: return "Clean"
        case .uninstall: return "Uninstall"
        case .space: return "Space"
        case .status: return "Live status"
        case .history: return "Undo & history"
        case .privacy: return "Privacy"
        }
    }
    var symbol: String {
        switch self {
        case .clean: return "sparkles"
        case .uninstall: return "xmark.app"
        case .space: return "chart.bar.xaxis"
        case .status: return "waveform.path.ecg"
        case .history: return "arrow.uturn.backward"
        case .privacy: return "lock.shield"
        }
    }
    var key: KeyEquivalent { KeyEquivalent(Character("\(Screen.allCases.firstIndex(of: self)! + 1)")) }
}

@MainActor
final class AppModel: ObservableObject {
    enum Stage { case start, scanning, results, cleaning, done }

    @Published var screen: Screen = .clean
    @Published var stage: Stage = .start

    // Scan
    @Published var findings: [Finding] = []
    @Published var chosen: Set<String> = []
    @Published var open: Set<WrasseCore.Category> = []
    @Published var phase: WrasseCore.Category?
    @Published var progress = 0.0
    @Published var looking = ""
    @Published var timeLeft: String?
    @Published var scanSeconds = 0.0
    @Published var report: CleanReport?

    // Apps
    @Published var apps: [AppInfo] = []
    @Published var appsLoaded = false
    @Published var picked: AppInfo?
    @Published var pickedFiles: AppFiles?
    @Published var uninstallNote: String?
    @Published var search = ""

    // Space, status, history
    @Published var folder: String
    @Published var folderItems: [FolderSize] = []
    @Published var folderBusy = false
    @Published var vitals: Vitals?
    @Published var sessions: [Session] = []
    @Published var message: String?
    @Published var fullAccess = false
    @Published var downloadsBlocked = false
    @Published var locked = NetworkLock.isOn
    @Published var disk: (free: Int64, total: Int64) = (0, 0)

    let home: URL
    let demo: Bool
    private let store: History
    private var index: AppIndex?
    private var job: Task<Void, Never>?
    private var spaceJob: Task<Void, Never>?
    private var fileJob: Task<Void, Never>?
    nonisolated private static let appFolders = [URL(fileURLWithPath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]

    init(demo: Bool = false) {
        self.demo = demo
        home = FileManager.default.homeDirectoryForCurrentUser
        folder = home.path
        store = History(folder: home.appendingPathComponent("Library/Application Support/Wrasse"))
        guard !demo else { return }
        sessions = store.load()
        refreshAccess()
    }

    var guardrail: SafetyGuard { SafetyGuard(home: home, appFolders: Self.appFolders) }
    var running: [String: String] {
        NSWorkspace.shared.runningApplications.reduce(into: [:]) { d, a in
            if let id = a.bundleIdentifier?.lowercased() { d[id] = a.localizedName ?? id }
        }
    }

    /// Reading this file is only possible with Full Disk Access, and trying never shows a prompt.
    func refreshAccess() {
        guard !demo else { return }
        let fd = Darwin.open(home.path + "/Library/Application Support/com.apple.TCC/TCC.db", O_RDONLY)
        fullAccess = fd >= 0
        if fd >= 0 { close(fd) }
        disk = diskSpace(home)
    }
    func askFullAccess() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
        message = "In the list that opens, switch on Wrasse. If it isn't there, press + and choose it. Then quit and reopen Wrasse. You only do this once."
    }

    func checkLock() { if !demo { locked = NetworkLock.isOn } }
    func showUndoFile() {
        let f = home.appendingPathComponent("Library/Application Support/Wrasse/history.json")
        if FileManager.default.fileExists(atPath: f.path) { NSWorkspace.shared.activateFileViewerSelecting([f]) } else { message = "There's no file yet. Wrasse makes one after your first clean." }
    }

    // MARK: Clean

    func items(_ c: WrasseCore.Category) -> [Finding] { findings.filter { $0.category == c }.sorted { $0.size > $1.size } }
    var chosenFindings: [Finding] { findings.filter { chosen.contains($0.id) } }
    var chosenSize: Int64 { chosenFindings.reduce(0) { $0 + $1.size } }
    var unusedApps: [AppInfo] {
        let limit = Date(timeIntervalSinceNow: -180 * 86400)
        return apps.filter { !$0.bundleID.hasPrefix("com.apple.") && ($0.lastUsed.map { $0 < limit } ?? false) }
    }
    var waiting: Int64 { sessions.filter { $0.state == .inTrash }.reduce(0) { $0 + $1.size } }
    var advice: [Advice] {
        Advisor.next(findings: findings, unusedApps: unusedApps, fullAccess: fullAccess, free: disk.free, total: disk.total, spaceWaiting: waiting)
    }
    var expectedTime: String {
        let last = UserDefaults.standard.double(forKey: "lastScanSeconds")
        if last > 0 { return "Last time this took \(roughTime(last))." }
        // First run: only a rough guess is honest. Real timing takes over once it starts.
        let used = disk.total - disk.free
        return "With \(bytes(used)) on your Mac, it should take \(used < 1_000_000_000_000 ? "under a minute" : "a minute or two")."
    }

    func scan() {
        screen = .clean
        guard stage != .scanning, stage != .cleaning else { return }
        refreshAccess()
        stage = .scanning; findings = []; chosen = []; open = []; progress = 0; phase = nil; timeLeft = nil; report = nil
        looking = "Checking which apps you have"
        let started = Date(), home = home, access = fullAccess, open = running, rail = guardrail
        job = Task {
            let idx = await loadApps()
            if Task.isCancelled { return }
            let scanStart = Date()
            let scanner = Scanner(ScanContext(home: home, fullAccess: access, running: open), apps: idx, guardrail: rail)
            let (events, feed) = AsyncStream.makeStream(of: ScanEvent.self)
            let work = Task.detached { _ = await scanner.run { feed.yield($0) }; feed.finish() }
            await withTaskCancellationHandler {
                for await e in events {
                    phase = e.phase; looking = e.looking
                    findings += e.new
                    progress = Double(e.done) / Double(e.total)
                    let spent = Date().timeIntervalSince(scanStart)
                    if spent > 2, progress > 0.1 { timeLeft = roughTime(spent / progress * (1 - progress)) + " left" }
                }
            } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            scanSeconds = Date().timeIntervalSince(started)
            UserDefaults.standard.set(scanSeconds, forKey: "lastScanSeconds")
            chosen = Set(findings.filter(\.preselected).map(\.id))
            disk = diskSpace(home)
            downloadsBlocked = (try? FileManager.default.contentsOfDirectory(atPath: home.path + "/Downloads")) == nil
            stage = .results
        }
    }
    func stop() { job?.cancel(); findings = []; stage = .start }

    @discardableResult
    func loadApps() async -> AppIndex {
        let idx = await Task.detached {
            AppIndex(folders: Self.appFolders, system: ["/System/Applications", "/System/Library/CoreServices", "/Library/Input Methods", "/Library/PreferencePanes"].map { URL(fileURLWithPath: $0) }, useSpotlight: true)
        }.value
        index = idx; apps = idx.apps; appsLoaded = true
        return idx
    }

    func toggle(_ f: Finding) { if chosen.contains(f.id) { chosen.remove(f.id) } else if f.safety != .keep { chosen.insert(f.id) } }
    /// The tick beside a group only ever adds safe items. Anything marked "Check first" takes a deliberate click.
    func toggleSafe(_ c: WrasseCore.Category) {
        let safe = items(c).filter(\.preselected).map(\.id)
        if safe.allSatisfy(chosen.contains) { chosen.subtract(items(c).map(\.id)) } else { chosen.formUnion(safe) }
    }
    func tickAll(_ c: WrasseCore.Category) { chosen.formUnion(items(c).filter { $0.safety != .keep && $0.runningApp == nil }.map(\.id)) }

    func clean() {
        let list = chosenFindings
        guard stage == .results, !list.isEmpty else { return }
        stage = .cleaning; progress = 0; looking = ""
        let cleaner = Cleaner(guardrail: guardrail), open = running
        Task {
            let r = await Task.detached { [weak self] () -> CleanReport in
                let me = self
                return cleaner.clean(list, title: "Cleaned \(list.count) thing\(list.count == 1 ? "" : "s")", running: open) { i, name in
                    Task { @MainActor in me?.progress = Double(i) / Double(list.count); me?.looking = name }
                }
            }.value
            report = r
            if let s = r.session {
                remember(s)
                let gone = Set(s.items.map(\.original))
                findings = findings.filter { !$0.paths.contains(where: gone.contains) }
            }
            chosen = []; disk = diskSpace(home); stage = .done
        }
    }

    func act(_ a: Advice.Action) {
        switch a {
        case .scan: scan()
        case .show(let c): screen = .clean; stage = .results; open = [c]
        case .uninstall: screen = .uninstall
        case .space: screen = .space
        case .status: screen = .status
        case .history: screen = .history
        case .fullAccess: askFullAccess()
        }
    }

    // MARK: Undo

    private func remember(_ s: Session) { sessions.insert(s, at: 0); persist() }
    private func persist() {
        guard !demo else { return }
        do { try store.save(sessions) } catch { message = "I couldn't save the undo list. Your files are still in the Trash." }
    }
    func undo(_ s: Session) {
        let c = Cleaner(guardrail: guardrail)
        Task {
            let stuck = await Task.detached { c.restore(s) }.value
            settle(s, stuck: stuck, to: .restored)
            if stuck.isEmpty { message = "Everything is back where it was." }
            else if stuck.count == s.items.count { message = "I couldn't put these back. The Trash may have been emptied, or the apps already made new copies." }
            else { message = "Put back \(s.items.count - stuck.count) of \(s.items.count). The rest already have newer copies or have left the Trash." }
            if report?.session?.id == s.id { report = nil; findings = []; stage = .start }
        }
    }
    func free(_ s: Session) {
        let c = Cleaner(guardrail: guardrail), t = home.appendingPathComponent(".Trash").path
        Task {
            let stuck = await Task.detached { c.free(s, trashFolder: t) }.value
            settle(s, stuck: stuck, to: .freed)
            disk = diskSpace(home)
            if !stuck.isEmpty { message = "macOS kept \(stuck.count) item\(stuck.count == 1 ? "" : "s"). Empty the Trash in Finder to finish." }
        }
    }
    private func settle(_ s: Session, stuck: [MovedItem], to state: Session.State) {
        guard let i = sessions.firstIndex(where: { $0.id == s.id }) else { return }
        if stuck.isEmpty { sessions[i].state = state } else { sessions[i].items = stuck }
        persist()
    }
    func current(_ s: Session) -> Session { sessions.first { $0.id == s.id } ?? s }

    // MARK: Uninstall

    func pick(_ a: AppInfo) {
        picked = a; pickedFiles = nil; uninstallNote = nil
        guard !demo, let index else { return }
        fileJob?.cancel()
        let u = Uninstaller(home: home, apps: index, guardrail: guardrail, fullAccess: fullAccess)
        fileJob = Task {
            let work = Task.detached { u.files(for: a) }
            let f = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            if !Task.isCancelled, picked == a { pickedFiles = f }
        }
    }
    func uninstall() {
        guard let a = picked, let files = pickedFiles else { return }
        if let open = running[a.bundleID.lowercased()] { uninstallNote = "\(open) is open. Quit it first, then try again."; return }
        let rail = guardrail, cleaner = Cleaner(guardrail: rail), open = running
        Task {
            // The app goes first. If macOS refuses, its files stay too.
            let main = Finding(title: a.name, category: .leftovers, safety: .safe, paths: [a.path], size: files.appSize, reason: "", after: "", owners: [a.bundleID])
            let rest = Finding(title: "\(a.name) files", category: .leftovers, safety: .safe, paths: files.extras.map(\.path), reason: "", after: "", owners: [a.bundleID])
            var r = await Task.detached { cleaner.clean([main], title: "Uninstalled \(a.name)", running: open) }.value
            guard var s = r.session else {
                uninstallNote = "macOS didn't let me remove \(a.name). \(r.skipped.first?.why ?? "") You can drag it to the Trash in Finder, and Wrasse will find its leftovers next time."
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: a.path)])
                return
            }
            r = await Task.detached { cleaner.clean([rest], title: "", running: [:]) }.value
            if let more = r.session { s.items += more.items; s.size += more.size }
            remember(s)
            picked = nil; pickedFiles = nil
            await loadApps()
            uninstallNote = "\(a.name) is gone, along with \(s.items.count - 1) leftover item\(s.items.count == 2 ? "" : "s"). That's \(bytes(s.size)). Changed your mind? Use Undo & history."
        }
    }

    // MARK: Space and status

    func look(at path: String) {
        spaceJob?.cancel(); folder = path; folderItems = []
        guard !demo else { return }
        folderBusy = true
        let home = home, access = fullAccess
        spaceJob = Task {
            let (s, feed) = AsyncStream.makeStream(of: FolderSize.self)
            let work = Task.detached { await folderSizes(path, home: home, fullAccess: access) { feed.yield($0) }; feed.finish() }
            await withTaskCancellationHandler {
                for await f in s where !Task.isCancelled { folderItems.append(f); folderItems.sort { $0.size > $1.size } }
            } onCancel: { work.cancel() }
            if !Task.isCancelled { folderBusy = false }
        }
    }
    func watchStatus() async {
        guard !demo else { return }
        let r = VitalsReader(), home = home
        while !Task.isCancelled {
            let first = vitals == nil
            let v = await Task.detached { r.read(home: home) }.value
            vitals = v
            try? await Task.sleep(for: .seconds(first ? 1 : 3))
        }
    }
}
