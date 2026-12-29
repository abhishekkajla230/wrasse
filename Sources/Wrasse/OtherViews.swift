import SwiftUI
import WrasseCore

struct UninstallView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let unused = Set(m.unusedApps.map(\.id))
        let list = m.apps.filter { !$0.bundleID.hasPrefix("com.apple.") && $0.bundleID != Bundle.main.bundleIdentifier && (m.search.isEmpty || $0.name.localizedCaseInsensitiveContains(m.search)) }
            .sorted { a, b in unused.contains(a.id) != unused.contains(b.id) ? unused.contains(a.id) : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending }
        Page(title: "Uninstall", sub: unused.isEmpty ? "Removes an app together with the files it would leave behind." : "Apps you haven't opened in six months are at the top.") {
            if let n = m.uninstallNote {
                Text(n).font(.system(size: 13)).foregroundStyle(Color.ink).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.wrasse.opacity(0.1), in: RoundedRectangle(cornerRadius: 10)).padding(.bottom, 12)
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 10) {
                    TextField("Find an app", text: $m.search).textFieldStyle(.roundedBorder)
                    if !m.appsLoaded { ProgressView("Finding your apps").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    else if list.isEmpty { Text("No app by that name").foregroundStyle(Color.soft).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    else {
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(list) { a in
                                    Button { m.pick(a) } label: {
                                        HStack(spacing: 10) {
                                            Image(nsImage: NSWorkspace.shared.icon(forFile: a.path)).resizable().frame(width: 28, height: 28)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(a.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.ink).lineLimit(1)
                                                Text(a.lastUsed.map { "Opened \(ago($0))" } ?? "No record of last use").font(.system(size: 11)).foregroundStyle(unused.contains(a.id) ? Color.coral : Color.soft)
                                            }
                                            Spacer(minLength: 0)
                                        }.padding(7).background(m.picked == a ? Color.wrasse.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
                                    }.buttonStyle(.plain).accessibilityAddTraits(m.picked == a ? .isSelected : [])
                                }
                            }
                        }.scrollIndicators(.never)
                    }
                }.frame(width: 250)
                detail.frame(maxWidth: .infinity, alignment: .topLeading)
            }.padding(.bottom, 24)
        }.task { if !m.appsLoaded, !m.demo { await m.loadApps() } }
    }

    @ViewBuilder var detail: some View {
        if let a = m.picked {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text(a.name).font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
                    if let f = m.pickedFiles {
                        Text("The app and \(f.extras.count) related item\(f.extras.count == 1 ? "" : "s"), \(bytes(f.total)) in all.").font(.system(size: 13)).foregroundStyle(Color.soft)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                line("The app itself", f.appSize)
                                ForEach(f.extras, id: \.path) { e in line(nice(e.path), e.size).help(e.path) }
                                if !f.kept.isEmpty { Text("Kept, because it may hold passwords or personal data: \(f.kept.map(nice).joined(separator: ", "))").font(.system(size: 12)).foregroundStyle(Color.coral).fixedSize(horizontal: false, vertical: true) }
                            }
                        }
                        Text("Includes the app's settings and saved data. It goes to the Trash, so you can undo it.").font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                        Button("Uninstall \(a.name)") { m.uninstall() }.buttonStyle(Primary())
                    } else { ProgressView("Finding its files").controlSize(.small).padding(.vertical, 20) }
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "hand.point.left").font(.system(size: 26)).foregroundStyle(Color.soft)
                Text("Pick an app to see everything it keeps on your Mac.").font(.system(size: 13)).foregroundStyle(Color.soft)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    func line(_ t: String, _ s: Int64) -> some View {
        HStack { Text(t).lineLimit(1).truncationMode(.middle); Spacer(); Text(bytes(s)).monospacedDigit().foregroundStyle(Color.soft) }.font(.system(size: 13)).foregroundStyle(Color.ink)
    }
    func nice(_ p: String) -> String {
        let kind = ["Application Support": "Saved data", "Caches": "Cache", "Preferences": "Settings", "Saved Application State": "Window positions", "HTTPStorages": "Web data",
                    "WebKit": "Web data", "Logs": "Logs", "LaunchAgents": "Startup item", "Containers": "Saved data", "Application Scripts": "Scripts"]
        let parts = p.split(separator: "/").map(String.init)
        return "\(kind[parts.dropLast().last ?? ""] ?? "File"): \(parts.last ?? p)"
    }
}

struct SpaceView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let top = max(1, m.folderItems.first?.size ?? 1), isHome = m.folder == m.home.path
        Page(title: "Space", sub: "What takes up room in your home folder. Click a folder to look inside.") {
            HStack(spacing: 10) {
                Button { m.look(at: (m.folder as NSString).deletingLastPathComponent) } label: { Label("Back", systemImage: "chevron.left") }.buttonStyle(Quiet()).disabled(isHome)
                Text(isHome ? "Home" : "Home" + m.folder.dropFirst(m.home.path.count).replacingOccurrences(of: "/", with: "  ›  ")).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.head)
                Spacer()
                if m.folderBusy { ProgressView().controlSize(.small); Text("Measuring").font(.system(size: 12)).foregroundStyle(Color.soft) }
            }.padding(.bottom, 12)
            ScrollView {
                Card {
                    LazyVStack(spacing: 0) {
                        if m.folderItems.isEmpty, !m.folderBusy { Text("This folder is empty").foregroundStyle(Color.soft).padding(24) }
                        ForEach(m.folderItems.prefix(80)) { f in
                            Button { if f.locked { m.askFullAccess() } else if f.isFolder { m.look(at: f.path) } else { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: f.path)]) } } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: f.locked ? "lock" : f.isFolder ? "folder.fill" : "doc").foregroundStyle(f.locked ? Color.soft : Color.wrasse).frame(width: 22)
                                    Text(f.name).font(.system(size: 13)).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle).frame(width: 210, alignment: .leading)
                                    if f.locked { Text("Needs Full Disk Access").font(.system(size: 12)).foregroundStyle(Color.soft); Spacer() }
                                    else {
                                        Bar(value: Double(f.size) / Double(top))
                                        Text(bytes(f.size)).font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.ink).frame(width: 80, alignment: .trailing)
                                    }
                                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.soft).opacity(f.isFolder && !f.locked ? 1 : 0)
                                }.padding(.horizontal, 14).frame(height: 38).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Divider().overlay(Color.line)
                        }
                    }
                }.padding(.bottom, 24)
            }.scrollIndicators(.never)
        }.task { if m.folderItems.isEmpty, !m.folderBusy { m.look(at: m.folder) } }
    }
}

struct StatusView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let v = m.vitals ?? Vitals()
        Page(title: "Live status", sub: m.vitals == nil ? "Taking a reading" : v.verdict) {
            HStack(spacing: 12) {
                tile("Processor", "\(Int(v.cpu * 100))%", "in use now", v.cpu, 0.8)
                tile("Memory", memory(v.memoryUsed), "of \(memory(v.memoryTotal))", v.memory, 0.88)
                tile("Disk", bytes(v.diskFree), "free of \(bytes(v.diskTotal))", v.disk, 0.9)
            }.padding(.bottom, 20)
            Text("Busiest right now").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink).padding(.bottom, 8)
            Card {
                VStack(spacing: 0) {
                    HStack { Text("Name"); Spacer(); Text("Processor").frame(width: 90, alignment: .trailing); Text("Memory").frame(width: 90, alignment: .trailing) }
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.soft).padding(.horizontal, 14).frame(height: 28)
                    ForEach(Array(v.busiest.prefix(7).enumerated()), id: \.offset) { _, p in
                        Divider().overlay(Color.line)
                        HStack { Text(p.name).lineLimit(1); Spacer(); Text("\(Int(p.cpu))%").frame(width: 90, alignment: .trailing); Text(memory(p.memory)).frame(width: 90, alignment: .trailing) }
                            .font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.ink).padding(.horizontal, 14).frame(height: 32)
                    }
                }
            }
            Text("100% means one processor core is fully busy, so an app can go above it.").font(.system(size: 12)).foregroundStyle(Color.soft).padding(.top, 8)
        }.task { await m.watchStatus() }
    }
    func tile(_ t: String, _ big: String, _ small: String, _ x: Double, _ limit: Double) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(t).font(.system(size: 13)).foregroundStyle(Color.soft)
                Text(big).font(.system(size: 22, weight: .bold)).monospacedDigit().foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                Bar(value: x, color: x > limit ? .coral : .wrasse)
                Text(small).font(.system(size: 12)).foregroundStyle(Color.soft)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
        }.accessibilityElement(children: .combine)
    }
}

struct HistoryView: View {
    @EnvironmentObject var m: AppModel
    @State private var asking: Session?
    var body: some View {
        Page(title: "Undo & history", sub: "Everything Wrasse moved, and a way back while it's still in the Trash.") {
            if m.sessions.isEmpty {
                VStack(spacing: 14) {
                    Text("Nothing here yet. After your first clean, you can undo it from this page.").font(.system(size: 14)).foregroundStyle(Color.soft)
                    Button("Scan my Mac") { m.scan() }.buttonStyle(Quiet())
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(m.sessions) { s in
                            Card {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(s.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink)
                                        Text("\(bytes(s.size)), \(ago(s.date))").font(.system(size: 12)).foregroundStyle(Color.soft)
                                    }
                                    Spacer()
                                    switch s.state {
                                    case .inTrash:
                                        Button("Free the space") { asking = s }.buttonStyle(Quiet())
                                        Button("Undo") { m.undo(s) }.buttonStyle(Quiet())
                                    case .restored: Label("Put back", systemImage: "arrow.uturn.backward").font(.system(size: 12)).foregroundStyle(Color.soft)
                                    case .freed: Label("Deleted for good", systemImage: "checkmark").font(.system(size: 12)).foregroundStyle(Color.soft)
                                    }
                                }.padding(14)
                            }
                        }
                    }.padding(.bottom, 24)
                }.scrollIndicators(.never)
            }
        }
        .confirmationDialog("Permanently delete \(bytes(asking?.size ?? 0))?", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { s in
            Button("Delete for good", role: .destructive) { m.free(s) }
        } message: { _ in Text("This deletes only what Wrasse moved, not the rest of your Trash. You can't undo it.") }
    }
}
