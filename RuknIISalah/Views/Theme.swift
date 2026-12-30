import SwiftUI

struct RuknPalette {
    let dark: Bool
    static let navy = Color(red: 16/255, green: 40/255, blue: 73/255)
    static let beige = Color(red: 234/255, green: 216/255, blue: 187/255)
    var background: Color { dark ? Self.navy : Color(red: 247/255, green: 243/255, blue: 235/255) }
    var surface: Color { dark ? Color(red: 29/255, green: 53/255, blue: 86/255) : .white }
    var ink: Color { dark ? Self.beige : Self.navy }
    var muted: Color { dark ? Color(red: 192/255, green: 184/255, blue: 173/255) : Color(red: 107/255, green: 94/255, blue: 78/255) }
    var accent: Color { dark ? Self.beige : Color(red: 128/255, green: 99/255, blue: 61/255) }
    var line: Color { dark ? Self.beige.opacity(0.17) : Self.navy.opacity(0.10) }
}

struct RuknLogo: View {
    var color: Color
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.19, y: h * 0.88))
                    p.addLine(to: CGPoint(x: w * 0.19, y: h * 0.47))
                    p.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.10), control: CGPoint(x: w * 0.19, y: h * 0.29))
                    p.addQuadCurve(to: CGPoint(x: w * 0.81, y: h * 0.47), control: CGPoint(x: w * 0.81, y: h * 0.29))
                    p.addLine(to: CGPoint(x: w * 0.81, y: h * 0.88))
                }.stroke(color, style: StrokeStyle(lineWidth: w * 0.038, lineCap: .round, lineJoin: .round))
                HStack(spacing: w * 0.085) {
                    RoundedRectangle(cornerRadius: w * 0.02).fill(color).frame(width: w * 0.082, height: h * 0.45)
                    RoundedRectangle(cornerRadius: w * 0.02).fill(color).frame(width: w * 0.082, height: h * 0.45)
                }.position(x: w * 0.5, y: h * 0.64)
            }
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
}

struct DedicationFooter: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let palette = RuknPalette(dark: scheme == .dark)
        VStack(spacing: 6) {
            RuknLogo(color: palette.accent).frame(width: 26)
            Text("Developed by Aaquib Umar").font(.footnote.weight(.semibold))
            Text("For the Sadaqah-e-Jariyah of Walidain").font(.caption)
            Text("صدقة جارية للوالدين").font(.subheadline)
        }
        .foregroundStyle(palette.muted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .accessibilityElement(children: .combine)
    }
}

struct SectionCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        let p = RuknPalette(dark: scheme == .dark)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(18)
            .background(p.surface, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(p.line, lineWidth: 1))
    }
}
