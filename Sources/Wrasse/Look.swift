import SwiftUI
import WrasseCore

extension Color {
    static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }
    static let water = pair(0xF3F7F8, 0x0E1A20)     // window
    static let shallow = pair(0xE6EEF1, 0x0A1419)   // sidebar
    static let card = pair(0xFFFFFF, 0x16262E)
    static let line = pair(0xD6E1E5, 0x253841)
    static let ink = pair(0x10242D, 0xE8F1F4)
    static let soft = pair(0x51666F, 0x9DB3BC)
    static let wrasse = pair(0x0A6FB8, 0x4DB2F2)    // the fish's blue
    static let onWrasse = pair(0xFFFFFF, 0x07202F)
    static let kelp = pair(0x1D7A4F, 0x5CCB94)
    static let coral = pair(0xB4500F, 0xF5A067)
}
extension Safety {
    var color: Color { self == .safe ? .kelp : self == .check ? .coral : .soft }
    var symbol: String { self == .safe ? "checkmark.circle.fill" : self == .check ? "eye.fill" : "hand.raised.fill" }
}

/// The cleaner wrasse: slim, pale at the head, blue at the tail, one dark stripe.
struct Fish: View {
    var body: some View {
        Canvas { g, s in
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * s.width, y: y * s.height) }
            var body = Path()
            body.move(to: p(0.03, 0.52))
            body.addCurve(to: p(0.80, 0.36), control1: p(0.10, 0.02), control2: p(0.52, 0.06))
            body.addCurve(to: p(0.985, 0.17), control1: p(0.87, 0.38), control2: p(0.93, 0.22))
            body.addQuadCurve(to: p(0.985, 0.83), control: p(0.93, 0.50))
            body.addCurve(to: p(0.80, 0.64), control1: p(0.93, 0.78), control2: p(0.87, 0.62))
            body.addCurve(to: p(0.03, 0.52), control1: p(0.52, 0.96), control2: p(0.10, 1.00))
            var fin = Path()
            fin.move(to: p(0.30, 0.20)); fin.addCurve(to: p(0.77, 0.36), control1: p(0.42, -0.06), control2: p(0.70, 0.02)); fin.closeSubpath()
            let blue = Color(red: 0.13, green: 0.56, blue: 0.93)
            g.fill(fin, with: .color(blue))
            g.fill(body, with: .linearGradient(Gradient(colors: [Color(red: 0.98, green: 0.95, blue: 0.80), Color(red: 0.66, green: 0.88, blue: 0.98), blue]), startPoint: p(0, 0.5), endPoint: p(0.95, 0.5)))
            var stripe = Path()
            stripe.move(to: p(0.03, 0.51))
            stripe.addCurve(to: p(0.90, 0.43), control1: p(0.30, 0.41), control2: p(0.62, 0.40))
            stripe.addQuadCurve(to: p(0.90, 0.57), control: p(0.945, 0.50))
            stripe.addCurve(to: p(0.03, 0.53), control1: p(0.62, 0.61), control2: p(0.30, 0.54))
            g.fill(stripe, with: .color(Color(red: 0.04, green: 0.10, blue: 0.15)))
            let r = s.height * 0.075, c = p(0.135, 0.455)
            g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.white))
            let q = r * 0.55
            g.fill(Path(ellipseIn: CGRect(x: c.x - q, y: c.y - q, width: q * 2, height: q * 2)), with: .color(Color(red: 0.04, green: 0.10, blue: 0.15)))
        }
        .aspectRatio(2.4, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct IconArt: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.05, green: 0.36, blue: 0.50), Color(red: 0.02, green: 0.13, blue: 0.22)], startPoint: .top, endPoint: .bottom))
            Fish().frame(width: 690).rotationEffect(.degrees(14))
        }
        .frame(width: 824, height: 824).frame(width: 1024, height: 1024)
    }
}

struct Primary: ButtonStyle {
    @Environment(\.isEnabled) var on
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 14, weight: .semibold)).padding(.horizontal, 20).padding(.vertical, 10)
            .foregroundStyle(Color.onWrasse).background(Color.wrasse.opacity(c.isPressed ? 0.8 : 1), in: Capsule()).opacity(on ? 1 : 0.4).contentShape(Capsule())
    }
}
struct Quiet: ButtonStyle {
    @Environment(\.isEnabled) var on
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 13, weight: .medium)).padding(.horizontal, 14).padding(.vertical, 7)
            .foregroundStyle(Color.wrasse).background(Color.wrasse.opacity(c.isPressed ? 0.22 : 0.12), in: Capsule()).opacity(on ? 1 : 0.4).contentShape(Capsule())
    }
}
struct Card<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        content.background(Color.card).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.line))
    }
}
struct Bar: View {
    var value: Double, color: Color = .wrasse
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.line)
                Capsule().fill(color).frame(width: max(value > 0 ? 4 : 0, g.size.width * min(1, max(0, value))))
            }
        }.frame(height: 6).accessibilityHidden(true)
    }
}
struct Page<C: View>: View {
    var title: String, sub: String
    @ViewBuilder var content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 26, weight: .bold)).foregroundStyle(Color.ink)
            Text(sub).font(.system(size: 14)).foregroundStyle(Color.soft).padding(.top, 4).padding(.bottom, 18).fixedSize(horizontal: false, vertical: true)
            content
        }
        .padding(.horizontal, 32).padding(.top, 34).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
func ago(_ d: Date?) -> String {
    guard let d else { return "" }
    let f = RelativeDateTimeFormatter(); f.dateTimeStyle = .named
    return f.localizedString(for: d, relativeTo: Date())
}
