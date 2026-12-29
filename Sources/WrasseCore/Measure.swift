import Foundation

public struct Measurement: Sendable {
    public var bytes: Int64 = 0
    public var newest: Date?
}

/// Space really used on disk by a file or folder. Never follows links or leaves the disk.
public func measure(_ path: String) -> Measurement {
    var out = Measurement()
    guard let c = strdup(path) else { return out }
    defer { free(c) }
    var argv: [UnsafeMutablePointer<CChar>?] = [c, nil]
    guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return out }
    defer { fts_close(fts) }
    var newest = 0
    var seenLinks = Set<UInt64>()
    var n = 0
    while let e = fts_read(fts) {
        n += 1
        if n % 512 == 0, Task.isCancelled { break }
        let info = Int32(e.pointee.fts_info)
        guard info == FTS_F || info == FTS_D || info == FTS_SL, let st = e.pointee.fts_statp else { continue }
        if st.pointee.st_nlink > 1, info == FTS_F, !seenLinks.insert(st.pointee.st_ino).inserted { continue }
        out.bytes += Int64(st.pointee.st_blocks) * 512
        if info == FTS_F { newest = max(newest, st.pointee.st_mtimespec.tv_sec) }
    }
    if newest > 0 { out.newest = Date(timeIntervalSince1970: Double(newest)) }
    return out
}

/// Stops macOS downloading iCloud-only files just because Wrasse looked at them.
public func neverDownloadCloudFiles() {
    setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_PROCESS, IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
}

public func diskSpace(_ home: URL) -> (free: Int64, total: Int64) {
    let v = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
    return (v?.volumeAvailableCapacityForImportantUsage ?? 0, Int64(v?.volumeTotalCapacity ?? 0))
}

func children(_ path: String) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []).filter { $0 != ".DS_Store" && $0 != ".localized" }.sorted()
}
func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }
func isFolder(_ path: String) -> Bool {
    var d: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &d) && d.boolValue
}
func normal(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
