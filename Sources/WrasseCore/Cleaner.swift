import Foundation

public struct MovedItem: Codable, Sendable, Hashable {
    public var title: String
    public var original: String
    public var trashed: String
    /// Identifies the exact file, so nothing else in the Trash can be mistaken for it.
    public var fileNumber: UInt64
}

public struct Session: Codable, Identifiable, Sendable, Hashable {
    public enum State: String, Codable, Sendable { case inTrash, restored, freed }
    public var id = UUID()
    public var date: Date
    public var title: String
    public var size: Int64
    public var items: [MovedItem]
    public var state: State = .inTrash
    public init(date: Date, title: String, size: Int64, items: [MovedItem]) {
        self.date = date; self.title = title; self.size = size; self.items = items
    }
}

public struct CleanReport: Sendable {
    public var session: Session?
    public var skipped: [(title: String, why: String)] = []
    public init(session: Session? = nil, skipped: [(title: String, why: String)] = []) { self.session = session; self.skipped = skipped }
}

/// Moves things to the Trash, and can put them back.
public struct Cleaner: Sendable {
    let guardrail: SafetyGuard
    let trash: @Sendable (URL) throws -> URL

    public init(guardrail: SafetyGuard, trash: (@Sendable (URL) throws -> URL)? = nil) {
        self.guardrail = guardrail
        self.trash = trash ?? { url in
            var out: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &out)
            guard let u = out as URL? else { throw CocoaError(.fileWriteUnknown) }
            return u
        }
    }

    static func number(_ p: String) -> UInt64? {
        ((try? FileManager.default.attributesOfItem(atPath: p))?[.systemFileNumber] as? NSNumber)?.uint64Value
    }

    /// `running` is read again here, because an app may have been opened since the scan.
    public func clean(_ findings: [Finding], title: String, running: [String: String], progress: @Sendable (Int, String) -> Void = { _, _ in }) -> CleanReport {
        var report = CleanReport()
        var items: [MovedItem] = []
        var size: Int64 = 0
        for (i, f) in findings.enumerated() {
            progress(i, f.title)
            if f.safety == .keep { report.skipped.append((f.title, "Wrasse leaves this alone.")); continue }
            if let app = f.owners.lazy.compactMap({ running[$0.lowercased()] }).first {
                report.skipped.append((f.title, "\(app) is open. Quit it and clean again.")); continue
            }
            for p in f.paths where exists(p) {
                if let why = guardrail.refusal(p) { report.skipped.append((f.title, why)); continue }
                guard let n = Self.number(p) else { continue }
                let s = f.paths.count == 1 ? f.size : measure(p).bytes
                do {
                    let t = try trash(URL(fileURLWithPath: p))
                    items.append(MovedItem(title: f.title, original: p, trashed: t.path, fileNumber: n))
                    size += s
                } catch {
                    report.skipped.append((f.title, "macOS didn't allow it."))
                }
            }
        }
        if !items.isEmpty { report.session = Session(date: Date(), title: title, size: size, items: items) }
        return report
    }

    /// Puts everything back. Never overwrites: returns the items it couldn't restore.
    public func restore(_ s: Session) -> [MovedItem] {
        s.items.reversed().filter { it in
            guard Self.number(it.trashed) == it.fileNumber, !exists(it.original) else { return true }
            let parent = (it.original as NSString).deletingLastPathComponent
            try? FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
            return (try? FileManager.default.moveItem(atPath: it.trashed, toPath: it.original)) == nil
        }
    }

    /// Permanently deletes only what this session put in the Trash. Returns what's still there.
    public func free(_ s: Session, trashFolder: String) -> [MovedItem] {
        let root = URL(fileURLWithPath: trashFolder).resolvingSymlinksInPath().path + "/"
        return s.items.filter { it in
            let parent = URL(fileURLWithPath: it.trashed).deletingLastPathComponent().resolvingSymlinksInPath().path + "/"
            guard parent.hasPrefix(root) else { return true }
            guard let n = Self.number(it.trashed) else { return exists(it.trashed) }
            guard n == it.fileNumber else { return false } // Ours is gone; a different file took its name.
            return (try? FileManager.default.removeItem(atPath: it.trashed)) == nil
        }
    }
}

public struct History: Sendable {
    let file: URL
    public init(folder: URL) { file = folder.appendingPathComponent("history.json") }
    public func load() -> [Session] {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Session].self, from: $0) } ?? []
    }
    public func save(_ s: [Session]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(Array(s.prefix(50))).write(to: file, options: .atomic)
    }
}
