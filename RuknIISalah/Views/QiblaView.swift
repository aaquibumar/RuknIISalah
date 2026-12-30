import SwiftUI

// Rukn II: Salah • Qibla compass v0.4.1
// The Kaaba marker and the arrow use the same live bearing.
struct QiblaView: View {
    @EnvironmentObject private var store: PrayerStore
    @EnvironmentObject private var location: LocationService
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let p = RuknPalette(dark: scheme == .dark)
        let place = store.preferences.location
        let bearing = PrayerCalculator.qiblaBearing(latitude: place.latitude, longitude: place.longitude)
        let heading = location.heading
        let rotation = normalizedAngle(bearing - (heading ?? 0))
        let liveHeading = heading != nil && location.headingIsTrue && store.preferences.hasConfirmedLocation
        let aligned = liveHeading && abs(rotation) <= 5

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Qibla")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(p.ink)
                Label(place.name, systemImage: "location.fill")
                    .font(.subheadline)
                    .foregroundStyle(p.muted)

                SectionCard {
                    VStack(spacing: 19) {
                        HStack(spacing: 7) {
                            KaabaSymbol().frame(width: 22, height: 22)
                            Text("Kaaba Shareef • Makkah")
                                .font(.headline)
                                .foregroundStyle(p.ink)
                        }
                        .accessibilityElement(children: .combine)

                        QiblaDial(
                            bearing: bearing,
                            heading: heading ?? 0,
                            rotation: rotation,
                            palette: p,
                            aligned: aligned
                        )
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 300)
                        .frame(maxWidth: .infinity)

                        VStack(spacing: 3) {
                            Text("\(Int(bearing.rounded()) % 360)°")
                                .font(.system(size: 43, weight: .light, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(p.ink)
                            Text("Bearing from true north")
                                .font(.subheadline)
                                .foregroundStyle(p.muted)
                        }

                        if liveHeading {
                            if aligned {
                                Label("Approximately aligned with Kaaba Shareef", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(p.accent)
                                    .multilineTextAlignment(.center)
                            } else {
                                Label(
                                    "Turn \(rotation > 0 ? "right" : "left") \(Int(abs(rotation).rounded()))°",
                                    systemImage: rotation > 0 ? "arrow.turn.up.right" : "arrow.turn.up.left"
                                )
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(p.accent)
                            }
                        }

                        Text(heading == nil
                            ? "Compass unavailable. The Kaaba marker shows the bearing relative to north."
                            : (location.headingIsTrue
                               ? "Hold your iPhone flat and point its top edge towards the Kaaba marker. Keep away from metal objects."
                               : "Magnetic heading only. The displayed direction may differ from true north."))
                            .font(.footnote)
                            .foregroundStyle(p.muted)
                            .multilineTextAlignment(.center)

                        if !store.preferences.hasConfirmedLocation {
                            Text("Confirm your location in Settings before relying on this bearing.")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(p.accent)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }

                Text("اتجاه القبلة")
                    .font(.headline)
                    .foregroundStyle(p.ink)
                    .frame(maxWidth: .infinity, alignment: .center)

                DedicationFooter()
            }
            .padding(20)
        }
        .background(p.background.ignoresSafeArea())
        .onAppear { location.startHeading() }
        .onDisappear { location.stopHeading() }
    }

    private func normalizedAngle(_ angle: Double) -> Double {
        let positive = (angle.truncatingRemainder(dividingBy: 360) + 360)
            .truncatingRemainder(dividingBy: 360)
        return positive > 180 ? positive - 360 : positive
    }
}

private struct QiblaDial: View {
    let bearing: Double
    let heading: Double
    let rotation: Double
    let palette: RuknPalette
    let aligned: Bool

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let accent = palette.accent
            let cardinalRadius = side * 0.395
            let markerRadius = side * 0.285
            let markerSize = side * 0.165
            let marker = polarPoint(rotation, center: center, radius: markerRadius)

            ZStack {
                Circle()
                    .fill(accent.opacity(0.025))
                    .overlay(Circle().strokeBorder(palette.line, lineWidth: 1))
                    .frame(width: side, height: side)
                    .position(center)

                ForEach(0..<60) { tick in
                    let major = tick % 5 == 0
                    Capsule()
                        .fill(accent.opacity(major ? 0.55 : 0.20))
                        .frame(width: major ? 1.6 : 1, height: major ? 8 : 4)
                        .offset(y: -side * 0.455)
                        .rotationEffect(.degrees(Double(tick) * 6 - heading))
                        .position(center)
                }
                .accessibilityHidden(true)

                // Cardinal labels rotate around the ring but remain upright.
                ForEach(0..<4) { index in
                    let cardinal = ["N", "E", "S", "W"][index]
                    Text(cardinal)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.muted)
                        .position(polarPoint(
                            Double(index) * 90 - heading,
                            center: center,
                            radius: cardinalRadius
                        ))
                }
                .accessibilityHidden(true)

                Circle()
                    .strokeBorder(accent.opacity(0.13), lineWidth: 1)
                    .frame(width: markerRadius * 2, height: markerRadius * 2)
                    .position(center)

                // The line terminates at the Kaaba marker on the same bearing.
                Path { path in
                    path.move(to: center)
                    path.addLine(to: marker)
                }
                .stroke(accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))

                // The arrow's point always faces the Kaaba marker.
                Image(systemName: "location.north.fill")
                    .font(.system(size: side * 0.23, weight: .light))
                    .foregroundStyle(accent)
                    .rotationEffect(.degrees(rotation))
                    .position(center)

                // The Kaaba icon itself remains upright on the moving dial.
                ZStack {
                    Circle()
                        .fill(RuknPalette.beige)
                    Circle()
                        .strokeBorder(aligned ? accent : Color(red: 0.64, green: 0.47, blue: 0.25), lineWidth: 2)
                    KaabaSymbol()
                        .frame(width: markerSize * 0.67, height: markerSize * 0.67)
                }
                .frame(width: markerSize, height: markerSize)
                .shadow(color: .black.opacity(0.12), radius: 4, x: 0, y: 2)
                .position(marker)

                // Fixed top-edge reference for the phone's forward direction.
                Image(systemName: "triangle.fill")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(accent)
                    .rotationEffect(.degrees(180))
                    .position(x: center.x, y: center.y - side * 0.488)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kaaba Shareef direction")
        .accessibilityValue("\(Int(bearing.rounded()) % 360) degrees from true north")
    }

    private func polarPoint(_ degrees: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        let radians = degrees * .pi / 180
        return CGPoint(
            x: center.x + radius * CGFloat(sin(radians)),
            y: center.y - radius * CGFloat(cos(radians))
        )
    }
}

// Small original vector-style Kaaba illustration: black cloth, gold band,
// and a minimal door. No external image assets required.
private struct KaabaSymbol: View {
    private let gold = Color(red: 0.77, green: 0.59, blue: 0.28)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: w * 0.08, y: h * 0.20))
                    path.addLine(to: CGPoint(x: w * 0.62, y: h * 0.12))
                    path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.25))
                    path.addLine(to: CGPoint(x: w * 0.39, y: h * 0.33))
                    path.closeSubpath()
                }.fill(Color(white: 0.22))

                Path { path in
                    path.move(to: CGPoint(x: w * 0.08, y: h * 0.20))
                    path.addLine(to: CGPoint(x: w * 0.39, y: h * 0.33))
                    path.addLine(to: CGPoint(x: w * 0.39, y: h * 0.91))
                    path.addLine(to: CGPoint(x: w * 0.08, y: h * 0.77))
                    path.closeSubpath()
                }.fill(Color(white: 0.11))

                Path { path in
                    path.move(to: CGPoint(x: w * 0.39, y: h * 0.33))
                    path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.25))
                    path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.83))
                    path.addLine(to: CGPoint(x: w * 0.39, y: h * 0.91))
                    path.closeSubpath()
                }.fill(Color(white: 0.04))

                Path { path in
                    path.move(to: CGPoint(x: w * 0.08, y: h * 0.38))
                    path.addLine(to: CGPoint(x: w * 0.39, y: h * 0.51))
                    path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.43))
                    path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.51))
                    path.addLine(to: CGPoint(x: w * 0.39, y: h * 0.59))
                    path.addLine(to: CGPoint(x: w * 0.08, y: h * 0.46))
                    path.closeSubpath()
                }.fill(gold)

                Path { path in
                    path.move(to: CGPoint(x: w * 0.65, y: h * 0.63))
                    path.addLine(to: CGPoint(x: w * 0.79, y: h * 0.61))
                    path.addLine(to: CGPoint(x: w * 0.79, y: h * 0.84))
                    path.addLine(to: CGPoint(x: w * 0.65, y: h * 0.86))
                    path.closeSubpath()
                }.fill(gold.opacity(0.85))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
