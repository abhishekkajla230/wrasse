import SwiftUI
import WrasseCore

@main
enum Entry {
    static func main() {
        NetworkLock.turnOn() // First, so no other line of Wrasse ever runs with internet access.
        neverDownloadCloudFiles()
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--pictures"), a.count > i + 1 { MainActor.assumeIsolated { Pictures.make(in: a[i + 1]) }; return }
        if let i = a.firstIndex(of: "--try"), a.count > i + 1 { MainActor.assumeIsolated { Pictures.live(a[i + 1]) }; return }
        if a.contains("--report") { Report.run(); return }
        WrasseApp.main()
    }
}

struct WrasseApp: App {
    @StateObject private var m = AppModel()
    var body: some Scene {
        Window("Wrasse", id: "main") {
            Root().environmentObject(m).frame(minWidth: 860, minHeight: 600)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in m.refreshAccess() }
        }
        .windowStyle(.hiddenTitleBar).defaultSize(width: 960, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) { Button("Wrasse Guide on the Web") { NSWorkspace.shared.open(projectPage) } }
            CommandMenu("Go") {
                ForEach(Screen.allCases) { s in Button(s.title) { m.screen = s }.keyboardShortcut(s.key) }
                Divider()
                Button("Scan My Mac") { m.scan() }.keyboardShortcut("r")
            }
        }
    }
}

struct Root: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 9) {
                    Fish().frame(width: 40)
                    Text("Wrasse").font(.system(size: 17, weight: .bold)).foregroundStyle(Color.ink)
                }.padding(.leading, 8).padding(.bottom, 16)
                ForEach(Screen.allCases) { s in
                    Button { m.screen = s } label: {
                        HStack(spacing: 10) {
                            Image(systemName: s.symbol).frame(width: 20)
                            Text(s.title)
                            Spacer()
                        }
                        .font(.system(size: 13, weight: m.screen == s ? .semibold : .regular)).foregroundStyle(m.screen == s ? Color.wrasse : Color.ink)
                        .padding(.horizontal, 10).frame(height: 34).background(m.screen == s ? Color.wrasse.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(m.screen == s ? .isSelected : [])
                }
                Spacer()
                if m.disk.total > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        Bar(value: 1 - Double(m.disk.free) / Double(m.disk.total))
                        Text("\(bytes(m.disk.free)) free of \(bytes(m.disk.total))").font(.system(size: 11)).foregroundStyle(Color.soft)
                    }.padding(.horizontal, 10).padding(.bottom, 12)
                }
                if m.locked {
                    Label("Internet blocked", systemImage: "lock.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.kelp).padding(.leading, 10)
                        .help("macOS is blocking Wrasse from the internet")
                }
            }.padding(.horizontal, 12).padding(.top, 46).padding(.bottom, 18).frame(width: 196).background(Color.shallow)
            Rectangle().fill(Color.line).frame(width: 1)
            Group {
                switch m.screen {
                case .clean: CleanView()
                case .uninstall: UninstallView()
                case .space: SpaceView()
                case .status: StatusView()
                case .history: HistoryView()
                case .privacy: PrivacyView()
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.water).ignoresSafeArea()
        .alert("Wrasse", isPresented: Binding(get: { m.message != nil }, set: { if !$0 { m.message = nil } })) { Button("OK") {} } message: { Text(m.message ?? "") }
    }
}
