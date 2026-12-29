import Darwin
import Foundation

// Two functions macOS provides for limiting a process. Swift has no header for the raw forms, so they are declared here.
@_silgen_name("sandbox_init") private func sandbox_init(_ profile: UnsafePointer<CChar>, _ flags: UInt64, _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32
@_silgen_name("sandbox_check") private func sandbox_check(_ pid: pid_t, _ operation: UnsafePointer<CChar>?, _ type: Int32) -> Int32

/// Asks macOS to refuse this process, and any tool it starts, all network access.
/// The rule is enforced by the system and can't be lifted until the app quits, not even by Wrasse.
public enum NetworkLock {
    static let rules = """
    (version 1)
    (allow default)
    (deny network*)
    (deny mach-lookup (global-name "com.apple.nsurlsessiond"))
    (allow process-exec (literal "/bin/ps") (with no-sandbox))
    """
    // The last rule lets Live status run /bin/ps, Apple's own process list, which macOS won't start inside a restricted app.

    /// Call once, before anything else runs.
    @discardableResult
    public static func turnOn() -> Bool {
        var message: UnsafeMutablePointer<CChar>?
        return sandbox_init(rules, 0, &message) == 0 && isOn
    }

    /// Asks macOS, right now, whether this process may go online. Makes no connection.
    public static var isOn: Bool {
        sandbox_check(getpid(), "network-outbound", 0) != 0 && sandbox_check(getpid(), "network-inbound", 0) != 0
    }
}
