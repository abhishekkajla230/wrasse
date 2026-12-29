import SwiftUI
import WrasseCore

let projectPage = URL(string: "https://github.com/abhishekkajla230/wrasse")!

struct PrivacyView: View {
    @EnvironmentObject var m: AppModel
    @State private var checked = Date()
    var body: some View {
        Page(title: "Privacy", sub: "Your files are your business. Here's how Wrasse keeps it that way.") {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 18) {
                        Image(systemName: m.locked ? "lock.shield.fill" : "exclamationmark.shield").font(.system(size: 40)).foregroundStyle(m.locked ? Color.kelp : Color.coral)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.locked ? "Wrasse can't go online" : "The internet lock isn't on").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
                            Text(m.locked ? "macOS is blocking this app from the internet. Wrasse asks for that block each time it opens and can't lift it."
                                          : "Wrasse has no code that goes online, but macOS isn't enforcing the block right now. Quit and reopen Wrasse to try again.")
                                .font(.system(size: 13)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                            Text("Checked with macOS at \(checked.formatted(date: .omitted, time: .standard))").font(.system(size: 12)).foregroundStyle(Color.soft)
                        }
                        Spacer()
                        Button("Check again") { m.checkLock(); checked = Date() }.buttonStyle(Quiet())
                    }.padding(18).background((m.locked ? Color.kelp : Color.coral).opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Card {
                        VStack(spacing: 0) {
                            line("eye", "What it looks at", "Names, sizes and dates of files, and which apps you have. It doesn't open your documents, photos or messages.")
                            Divider().overlay(Color.line)
                            line("nosign", "What it doesn't have", "No account, no ads, no tracking and no usage reports.")
                            Divider().overlay(Color.line)
                            line("internaldrive", "What it saves", "Only your undo list, kept on this Mac.") {
                                Button("Show file") { m.showUndoFile() }.buttonStyle(Quiet())
                            }
                        }
                    }
                    Text("Don't take our word for it").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink).padding(.top, 8)
                    Card {
                        VStack(spacing: 0) {
                            line("wifi.slash", "Turn off Wi-Fi", "Everything in Wrasse still works.")
                            Divider().overlay(Color.line)
                            line("chevron.left.forwardslash.chevron.right", "Read the code", "All of it is public. This opens in your web browser.") {
                                Button("Open") { NSWorkspace.shared.open(projectPage) }.buttonStyle(Quiet())
                            }
                        }
                    }
                }.padding(.bottom, 24)
            }.scrollIndicators(.never)
        }.onAppear { m.checkLock() }
    }
    func line(_ icon: String, _ t: String, _ d: String, @ViewBuilder _ extra: () -> some View = { EmptyView() }) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(Color.wrasse).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink)
                Text(d).font(.system(size: 13)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            extra()
        }.padding(14)
    }
}
