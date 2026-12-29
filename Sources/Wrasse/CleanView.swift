import SwiftUI
import WrasseCore

struct CleanView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        switch m.stage {
        case .start: start
        case .scanning: scanning
        case .results: results
        case .cleaning: cleaning
        case .done: DoneView()
        }
    }

    var start: some View {
        VStack(spacing: 0) {
            Spacer()
            Fish().frame(width: 250).padding(.bottom, 30)
            Text("Let's see what your Mac can let go of").font(.system(size: 28, weight: .bold)).foregroundStyle(Color.ink)
            Text("Find the clutter, see what it is, and clean it in one click.")
                .font(.system(size: 15)).foregroundStyle(Color.soft).padding(.top, 8)
            Button("Scan my Mac") { m.scan() }.buttonStyle(Primary()).keyboardShortcut(.defaultAction).padding(.top, 26)
            Text(m.expectedTime).font(.system(size: 13)).foregroundStyle(Color.soft).padding(.top, 12)
            Spacer()
            Button { m.screen = .privacy } label: {
                HStack(spacing: 14) {
                    Image(systemName: m.locked ? "lock.shield.fill" : "lock.shield").font(.system(size: 26)).foregroundStyle(Color.kelp)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.locked ? "Offline and private" : "Private by design").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink)
                        Text(m.locked ? "macOS blocks Wrasse from the internet. Your data stays on this Mac." : "Wrasse has no code that goes online. See how it protects your files.")
                            .font(.system(size: 12)).foregroundStyle(Color.soft)
                    }
                    Spacer(minLength: 16)
                    Text("See how").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.kelp)
                }.multilineTextAlignment(.leading).padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: 620)
                    .background(Color.kelp.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.bottom, 32)
        }.multilineTextAlignment(.center).padding(.horizontal, 32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var scanning: some View {
        let all = WrasseCore.Category.allCases, at = m.phase.flatMap(all.firstIndex(of:)) ?? -1
        return Page(title: "Looking around", sub: m.timeLeft.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Working out how long this will take") {
            Bar(value: m.progress).padding(.bottom, 20)
            Card {
                VStack(spacing: 0) {
                    ForEach(Array(all.enumerated()), id: \.element) { i, c in
                        let size = m.items(c).reduce(0) { $0 + $1.size }
                        HStack(spacing: 12) {
                            Group {
                                if i < at { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.kelp) }
                                else if i == at { ProgressView().controlSize(.small) }
                                else { Image(systemName: "circle").foregroundStyle(Color.line) }
                            }.frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title).font(.system(size: 14, weight: .medium)).foregroundStyle(i <= at ? Color.ink : Color.soft)
                                if i == at { Text(m.looking).font(.system(size: 12)).foregroundStyle(Color.soft).lineLimit(1) }
                            }
                            Spacer()
                            if i <= at { Text(size > 0 ? bytes(size) : i < at ? "Nothing" : "").font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.soft) }
                        }.padding(.horizontal, 16).frame(height: 50)
                        if c != all.last { Divider().overlay(Color.line).padding(.leading, 48) }
                    }
                }
            }
            Button("Stop") { m.stop() }.buttonStyle(Quiet()).keyboardShortcut(.cancelAction).padding(.top, 18)
        }
    }

    var results: some View {
        let safe = m.findings.filter(\.preselected).reduce(0) { $0 + $1.size }
        return VStack(spacing: 0) {
            Page(title: safe >= 5_000_000 ? "\(bytes(safe)) is safe to clean" : "Your Mac is already tidy", sub: Advisor.summary(m.findings)) {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(WrasseCore.Category.allCases) { c in if !m.items(c).isEmpty { Group_(c: c) } }
                        if !m.fullAccess { DeepBanner() }
                    }.padding(.bottom, 20)
                }.scrollIndicators(.never)
            }
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.chosen.isEmpty ? "Nothing ticked" : "\(m.chosen.count) ticked").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
                    Text("Goes to the Trash, so you can undo it. \(m.chosen.isEmpty ? "" : "Takes a few seconds.")").font(.system(size: 12)).foregroundStyle(Color.soft)
                }
                Spacer()
                Button("Scan again") { m.scan() }.buttonStyle(Quiet())
                Button(m.chosen.isEmpty ? "Clean" : "Clean \(bytes(m.chosenSize))") { m.clean() }.buttonStyle(Primary()).keyboardShortcut(.defaultAction).disabled(m.chosen.isEmpty)
            }.padding(.horizontal, 32).padding(.vertical, 14).background(Color.card).overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
        }
    }

    var cleaning: some View {
        VStack(spacing: 18) {
            Fish().frame(width: 200)
            Text("Cleaning").font(.system(size: 24, weight: .bold)).foregroundStyle(Color.ink)
            Bar(value: m.progress).frame(width: 300)
            Text(m.looking.isEmpty ? " " : m.looking).font(.system(size: 13)).foregroundStyle(Color.soft).lineLimit(1)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Group_: View {
    @EnvironmentObject var m: AppModel
    var c: WrasseCore.Category
    var body: some View {
        let list = m.items(c), on = list.filter { m.chosen.contains($0.id) }, isOpen = m.open.contains(c)
        let usable = list.filter { $0.safety != .keep && $0.runningApp == nil }
        Card {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button { m.toggleSafe(c) } label: {
                        Image(systemName: on.isEmpty ? "square" : on.count >= usable.count ? "checkmark.square.fill" : "minus.square.fill")
                            .font(.system(size: 17)).foregroundStyle(on.isEmpty ? Color.soft : Color.wrasse).frame(width: 24, height: 24).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(!list.contains(where: \.preselected) && on.isEmpty).accessibilityLabel("Tick what's safe in \(c.title)").accessibilityValue("\(on.count) of \(usable.count) ticked")
                    Button { if isOpen { m.open.remove(c) } else { m.open.insert(c) } } label: {
                        HStack(spacing: 12) {
                            Image(systemName: c.symbol).font(.system(size: 16)).foregroundStyle(Color.wrasse).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink)
                                Text(c.blurb).font(.system(size: 12)).foregroundStyle(Color.soft)
                            }
                            Spacer()
                            Text(bytes(list.reduce(0) { $0 + $1.size })).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(Color.ink)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.soft).rotationEffect(.degrees(isOpen ? 90 : 0))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint(isOpen ? "Hides the list" : "Shows the list")
                }.padding(.horizontal, 14).padding(.vertical, 12)
                if isOpen {
                    if usable.count > 2, on.count < usable.count {
                        HStack {
                            Text("Seen enough?").font(.system(size: 12)).foregroundStyle(Color.soft)
                            Button("Tick all \(usable.count)") { m.tickAll(c) }.buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.wrasse)
                            Spacer()
                        }.padding(.leading, 50).padding(.bottom, 10)
                    }
                    LazyVStack(spacing: 0) { ForEach(list) { f in Divider().overlay(Color.line); Row(f: f) } }
                }
            }
        }
    }
}

struct Row: View {
    @EnvironmentObject var m: AppModel
    var f: Finding
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button { m.toggle(f) } label: {
                Image(systemName: m.chosen.contains(f.id) ? "checkmark.square.fill" : "square").font(.system(size: 15))
                    .foregroundStyle(m.chosen.contains(f.id) ? Color.wrasse : Color.soft).frame(width: 24, height: 20).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(f.safety == .keep || f.runningApp != nil).opacity(f.safety == .keep || f.runningApp != nil ? 0.4 : 1).accessibilityLabel("Tick \(f.title)")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(f.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle)
                    Label(f.safety.label, systemImage: f.safety.symbol).font(.system(size: 11, weight: .medium)).foregroundStyle(f.safety.color).fixedSize()
                }
                Text(f.runningApp.map { "\($0) is open. Quit it and scan again to clean this." } ?? f.reason).font(.system(size: 12)).foregroundStyle(Color.soft)
                if f.runningApp == nil, !f.after.isEmpty { Text("Afterwards: \(f.after)").font(.system(size: 12)).foregroundStyle(Color.soft) }
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(bytes(f.size)).font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.ink)
                if let d = f.lastChanged { Text("Changed \(ago(d))").font(.system(size: 11)).foregroundStyle(Color.soft) }
            }.fixedSize()
            Button { NSWorkspace.shared.activateFileViewerSelecting(f.paths.map { URL(fileURLWithPath: $0) }) } label: {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.soft).frame(width: 24, height: 20).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Show in Finder").accessibilityLabel("Show \(f.title) in Finder")
        }.padding(.horizontal, 14).padding(.vertical, 10)
    }
}

struct DeepBanner: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.open").font(.system(size: 18)).foregroundStyle(Color.wrasse)
            VStack(alignment: .leading, spacing: 2) {
                Text("Wrasse can look deeper").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
                Text(m.downloadsBlocked ? "macOS didn't let me see your Downloads folder. Turning on Full Disk Access once fixes that." : "Turn on Full Disk Access once and it won't need to ask for folders one by one.").font(.system(size: 12)).foregroundStyle(Color.soft)
            }
            Spacer()
            Button("Turn on") { m.askFullAccess() }.buttonStyle(Quiet())
        }.padding(14).background(Color.wrasse.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct DoneView: View {
    @EnvironmentObject var m: AppModel
    @State private var asking = false
    var body: some View {
        let s = m.report?.session.map(m.current), skipped = m.report?.skipped ?? []
        let head = s.map { $0.state == .freed ? "\(bytes($0.size)) freed" : "\(bytes($0.size)) moved to the Trash" } ?? "Nothing was moved"
        let sub = s.map { $0.state == .freed ? "It's gone for good, and the space is yours again." : "You'll get the space back once it's emptied. You can do that now, or keep it a few days to be sure." } ?? "Your files are just as they were."
        Page(title: head, sub: sub) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let s, s.state == .inTrash {
                        HStack(spacing: 10) {
                            Button("Free the space now") { asking = true }.buttonStyle(Primary())
                            Button("Undo") { m.undo(s) }.buttonStyle(Quiet())
                        }.padding(.bottom, 10)
                        .confirmationDialog("Permanently delete \(bytes(s.size))?", isPresented: $asking) {
                            Button("Delete for good", role: .destructive) { m.free(s) }
                        } message: { Text("This deletes only what Wrasse just moved, not the rest of your Trash. You can't undo it.") }
                    }
                    if !skipped.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Left where they were").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
                                ForEach(Array(skipped.prefix(6).enumerated()), id: \.offset) { _, x in
                                    Text("\(x.title): \(x.why)").font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                                }
                                if skipped.count > 6 { Text("And \(skipped.count - 6) more.").font(.system(size: 12)).foregroundStyle(Color.soft) }
                            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        }.padding(.bottom, 10)
                    }
                    Text("What I'd do next").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
                    ForEach(Array(m.advice.prefix(4).enumerated()), id: \.element.id) { i, a in AdviceRow(a: a, first: i == 0) }
                }.padding(.bottom, 24)
            }.scrollIndicators(.never)
        }
    }
}

struct AdviceRow: View {
    @EnvironmentObject var m: AppModel
    var a: Advice, first: Bool
    var body: some View {
        Card {
            HStack(spacing: 14) {
                Image(systemName: a.symbol).font(.system(size: 18)).foregroundStyle(Color.wrasse).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink)
                    Text(a.detail).font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if first { Button(a.button) { m.act(a.action) }.buttonStyle(Primary()) } else { Button(a.button) { m.act(a.action) }.buttonStyle(Quiet()) }
            }.padding(14)
        }
    }
}
