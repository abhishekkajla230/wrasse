import Darwin
import Foundation

public struct Vitals: Sendable {
    public var cpu = 0.0            // 0...1
    public var memoryUsed: Int64 = 0
    public var memoryTotal = Int64(ProcessInfo.processInfo.physicalMemory)
    public var diskFree: Int64 = 0
    public var diskTotal: Int64 = 0
    public var uptime = ProcessInfo.processInfo.systemUptime
    public var busiest: [(name: String, cpu: Double, memory: Int64)] = []
    public var memory: Double { memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0 }
    public var disk: Double { diskTotal > 0 ? 1 - Double(diskFree) / Double(diskTotal) : 0 }
    public init() {}

    public var verdict: String {
        if disk > 0.9 { return "Your disk is nearly full, which can slow everything down. Clean up first." }
        if memory > 0.88, let m = busiest.max(by: { $0.memory < $1.memory }) { return "Memory is almost full. \(m.name) uses the most, so quit it if you're done with it." }
        if cpu > 0.8, let c = busiest.max(by: { $0.cpu < $1.cpu }) { return "Your Mac is working hard, mostly on \(c.name)." }
        if uptime > 14 * 86400 { return "All good. It's been on for \(Int(uptime / 86400)) days, so a restart may help if it feels slow." }
        return "Everything looks healthy."
    }
}

public final class VitalsReader: @unchecked Sendable { // Used from one task at a time.
    private var last: (busy: UInt64, all: UInt64)?
    public init() {}

    public func read(home: URL) -> Vitals {
        var v = Vitals()
        let host = mach_host_self()
        var load = host_cpu_load_info(), n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / 4)
        _ = withUnsafeMutablePointer(to: &load) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n) } }
        let t = load.cpu_ticks, idle = UInt64(t.2), busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3)
        if let l = last, busy + idle > l.all, busy >= l.busy { v.cpu = Double(busy - l.busy) / Double(busy + idle - l.all) }
        last = (busy, busy + idle)

        var vm = vm_statistics64(), m = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / 4)
        _ = withUnsafeMutablePointer(to: &vm) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(m)) { host_statistics64(host, HOST_VM_INFO64, $0, &m) } }
        // Same sum as "Memory Used" in Activity Monitor: app + wired + compressed.
        let app = Int64(vm.internal_page_count) - Int64(vm.purgeable_count)
        v.memoryUsed = (app + Int64(vm.wire_count) + Int64(vm.compressor_page_count)) * Int64(getpagesize())
        (v.diskFree, v.diskTotal) = diskSpace(home)

        v.busiest = run("/bin/ps", ["-Aceo", "pcpu=,rss=,comm=", "-r"]).split(separator: "\n").prefix(60).compactMap { line in
            let c = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard c.count == 3, let p = Double(c[0].replacingOccurrences(of: ",", with: ".")), let r = Int64(c[1]) else { return nil }
            return (String(c[2]).trimmingCharacters(in: .whitespaces), p, r * 1024)
        }
        return v
    }
}

public struct FolderSize: Identifiable, Sendable {
    public var id: String { path }
    public var name: String, path: String, size: Int64, isFolder: Bool, locked: Bool
    public init(name: String, path: String, size: Int64, isFolder: Bool, locked: Bool) {
        self.name = name; self.path = path; self.size = size; self.isFolder = isFolder; self.locked = locked
    }
}

/// Sizes of everything directly inside a folder, biggest first. Folders macOS would ask about are marked locked instead.
public func folderSizes(_ path: String, home: URL, fullAccess: Bool, onEach: @escaping @Sendable (FolderSize) -> Void) async {
    let h = home.resolvingSymlinksInPath().path
    let asks = fullAccess ? [] : ["Desktop", "Documents", "Library/Containers", "Library/Group Containers", "Library/Mobile Documents", "Library/CloudStorage",
                                  "Library/Mail", "Library/Messages", "Library/Safari", "Library/Calendars", "Library/Photos", "Pictures", "Music", ".Trash"].map { h + "/" + $0 }
    await withTaskGroup(of: FolderSize?.self) { g in
        var it = children(path).makeIterator()
        func add() {
            guard !Task.isCancelled, let n = it.next() else { return }
            g.addTask {
                let p = path + "/" + n
                if (try? FileManager.default.destinationOfSymbolicLink(atPath: p)) != nil { return nil }
                if asks.contains(p) { return FolderSize(name: n, path: p, size: 0, isFolder: true, locked: true) }
                if p == h + "/Library", !fullAccess { // Add up only the parts that need no permission.
                    let s = children(p).filter { !asks.contains(p + "/" + $0) }.reduce(Int64(0)) { $0 + measure(p + "/" + $1).bytes }
                    return FolderSize(name: n, path: p, size: s, isFolder: true, locked: false)
                }
                return FolderSize(name: n, path: p, size: measure(p).bytes, isFolder: isFolder(p), locked: false)
            }
        }
        for _ in 0..<4 { add() }
        for await r in g { if let r { onEach(r) }; add() }
    }
}
