import Foundation

public struct Advice: Identifiable, Sendable {
    public enum Action: Sendable, Equatable { case scan, show(Category), uninstall, space, status, fullAccess, history }
    public var id: String { title }
    public var symbol: String, title: String, detail: String, button: String, action: Action
}

/// Looks at the whole picture and picks what to do next, most useful first.
public enum Advisor {
    public static func next(findings: [Finding], unusedApps: [AppInfo], fullAccess: Bool, free: Int64, total: Int64, spaceWaiting: Int64) -> [Advice] {
        var out: [Advice] = []
        func size(_ c: Category) -> Int64 { findings.filter { $0.category == c && $0.safety != .keep }.reduce(0) { $0 + $1.size } }
        let tight = total > 0 && Double(free) / Double(total) < 0.1

        if spaceWaiting > 0, tight {
            out.append(Advice(symbol: "arrow.3.trianglepath", title: "Free up \(bytes(spaceWaiting)) now", detail: "Your disk is nearly full, and what you cleaned is still in the Trash.", button: "Show it", action: .history))
        }
        if let b = blocked(findings) {
            out.append(Advice(symbol: "power", title: "Quit \(b.names) to clean \(bytes(b.size)) more", detail: "Wrasse never touches an app's files while it's open.", button: "Scan again", action: .scan))
        }
        let left = findings.filter { $0.category == .leftovers }
        if !left.isEmpty {
            out.append(Advice(symbol: Category.leftovers.symbol, title: left.count == 1 ? "1 deleted app left files behind" : "\(left.count) deleted apps left files behind",
                              detail: "They take up \(bytes(size(.leftovers))). See what's worth keeping.", button: "Review", action: .show(.leftovers)))
        }
        if size(.bigFiles) > 0 {
            out.append(Advice(symbol: Category.bigFiles.symbol, title: "\(bytes(size(.bigFiles))) in files you forgot about", detail: "You haven't opened them in six months.", button: "Review", action: .show(.bigFiles)))
        }
        let dev = findings.filter { $0.category == .developer && $0.safety == .check }.reduce(0) { $0 + $1.size }
        if dev > 500_000_000 {
            out.append(Advice(symbol: Category.developer.symbol, title: "\(bytes(dev)) in developer files", detail: "Worth a look if you've finished with those projects.", button: "Review", action: .show(.developer)))
        }
        if !unusedApps.isEmpty {
            let names = unusedApps.prefix(3).map(\.name).joined(separator: ", ")
            out.append(Advice(symbol: "app.badge.checkmark", title: unusedApps.count == 1 ? "1 app you haven't opened in six months" : "\(unusedApps.count) apps you haven't opened in six months",
                              detail: unusedApps.count > 3 ? "Including \(names)." : names + ".", button: "Show apps", action: .uninstall))
        }
        if !fullAccess {
            out.append(Advice(symbol: "lock.open", title: "Let Wrasse look deeper", detail: "Turn on Full Disk Access once and it won't need to ask for folders one by one.", button: "Turn on", action: .fullAccess))
        }
        if tight, spaceWaiting == 0 {
            out.append(Advice(symbol: "chart.pie", title: "Your disk is nearly full", detail: "Only \(bytes(free)) left. See what takes the most room.", button: "Open Space", action: .space))
        }
        if out.isEmpty {
            out.append(Advice(symbol: "checkmark.seal", title: "Nothing else to do", detail: "Your Mac is in good shape. Once a month is plenty.", button: "See live status", action: .status))
        }
        return out
    }

    /// Safe files that have to wait because their app is open.
    static func blocked(_ findings: [Finding]) -> (names: String, size: Int64)? {
        let l = findings.filter { $0.safety == .safe && $0.runningApp != nil && $0.size > 50_000_000 }.sorted { $0.size > $1.size }
        let names = l.compactMap(\.runningApp).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard !names.isEmpty else { return nil }
        let shown = names.count > 2 ? "\(names[0]), \(names[1]) and others" : names.joined(separator: " and ")
        return (shown, l.reduce(0) { $0 + $1.size })
    }

    public static func summary(_ findings: [Finding]) -> String {
        let safe = findings.filter(\.preselected)
        let little = safe.reduce(0) { $0 + $1.size } < 5_000_000
        let more = blocked(findings).map { " Quit \($0.names) and scan again to clean \(bytes($0.size)) more." } ?? ""
        if little, !more.isEmpty { return more.trimmingCharacters(in: .whitespaces) }
        guard let top = Dictionary(grouping: safe, by: \.category).mapValues({ $0.reduce(0) { $0 + $1.size } }).max(by: { $0.value < $1.value }) else {
            return findings.isEmpty ? "I found nothing worth cleaning." : "Nothing is an automatic yes, but a few things are worth a look.\(more)"
        }
        return "Most of it is \(top.key.title.lowercased()) (\(bytes(top.value))). I've ticked only what's safe to clean.\(more)"
    }
}
