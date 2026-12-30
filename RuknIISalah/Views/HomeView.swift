import SwiftUI

// Rukn II: Salah • Dashboard v0.4
// Shows both obligatory prayers and optional morning prayer windows.

struct HomeView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showTomorrow = false

    var openSettings: () -> Void
    var openTimetable: () -> Void

    private var p: RuknPalette { .init(dark: scheme == .dark) }
    private var prayerColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 9),
              count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let tomorrowDate = store.calendar.date(byAdding: .day, value: 1, to: now) ?? now
            let schedule = store.calculator.schedule(for: showTomorrow ? tomorrowDate : now)
            let next = store.calculator.nextPrayer(after: now)
            let sky = RuknSkyState.make(now: now, calendar: store.calendar, preferences: store.preferences)

            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    header
                    dateHeader(now: now)
                    prayerHero(next: next, now: now, sky: sky)
                    scheduleHeader(schedule: schedule)
                    LazyVGrid(columns: prayerColumns, spacing: 9) {
                        ForEach(schedule.events) { event in
                            prayerTile(event, next: next)
                        }
                    }
                    if schedule.hasUnavailable {
                        Label("Some times are unavailable at this latitude. Check your local mosque timetable.", systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(p.muted)
                    }
                    Text("\(store.preferences.method.name) · \(store.preferences.asrMethod == .hanafi ? "Hanafi" : "Standard") Asr")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(p.muted)
                    Text("Ishraq and Chasht are optional (Nafl) prayers. End times are exclusive; confirm the local zawal buffer with your mosque.")
                        .font(.caption)
                        .foregroundStyle(p.muted)
                    Text("Calculated times may differ from your local mosque.")
                        .font(.caption)
                        .foregroundStyle(p.muted)
                    DedicationFooter()
                }
                .padding(.horizontal, 17)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(p.background.ignoresSafeArea())
            .scrollIndicators(.hidden)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            RuknLogo(color: p.accent).frame(width: 33)
            VStack(alignment: .leading, spacing: 1) {
                Text("RUKN Ⅱ")
                    .font(.system(.title3, design: .serif, weight: .medium))
                    .tracking(1.5)
                Text("S A L A H")
                    .font(.caption2.weight(.medium))
                    .tracking(0.6)
            }
            .foregroundStyle(p.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rukn II Salah")

            Spacer(minLength: 4)
            Button(action: openSettings) {
                HStack(spacing: 5) {
                    Image(systemName: "location.fill")
                        .font(.caption.weight(.semibold))
                    Text(store.preferences.hasConfirmedLocation ? store.preferences.location.name : "Set location")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(p.accent)
                .padding(.horizontal, 11)
                .frame(minHeight: 44)
                .background(p.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(p.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Prayer location: " + store.preferences.location.name)
            .accessibilityHint("Opens location settings")
        }
    }

    private func dateHeader(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(store.format(now, pattern: "EEEE, d MMMM"))
                .font(.system(.title2, design: .serif, weight: .medium))
                .foregroundStyle(p.ink)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(store.hijriDate(now))
                    .font(.subheadline)
                Spacer(minLength: 4)
                if !store.preferences.hasConfirmedLocation {
                    Text("Sample location")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(p.accent)
                }
            }
            .foregroundStyle(p.muted)
        }
    }

    private func prayerHero(next: PrayerEvent?, now: Date, sky: RuknSkyState) -> some View {
        let colors = sky.colors(dark: scheme == .dark)
        let ink = sky.isBright && scheme == .light ? RuknPalette.navy : RuknPalette.beige
        let nextDate = next?.date
        let seconds = max(0, Int(ceil(nextDate?.timeIntervalSince(now) ?? 0)))
        let countdown = String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
        let dayLabel = nextDate.map {
            store.calendar.isDate($0, inSameDayAs: now) ? "Today" : store.format($0, pattern: "EEE")
        } ?? ""

        return VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                prayerIdentity(next: next)
                RuknSkyDial(sky: sky, ink: ink).frame(height: 108)
            } else {
                HStack(alignment: .center, spacing: 9) {
                    prayerIdentity(next: next)
                    Spacer(minLength: 0)
                    RuknSkyDial(sky: sky, ink: ink)
                        .frame(width: 105, height: 100)
                }
            }

            Rectangle().fill(ink.opacity(0.24)).frame(height: 1)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 7) {
                    countdownBlock(countdown: countdown, available: nextDate != nil)
                    if nextDate != nil { Text("\(store.format(nextDate)) · \(dayLabel)").font(.subheadline) }
                }
            } else {
                HStack(alignment: .bottom, spacing: 10) {
                    countdownBlock(countdown: countdown, available: nextDate != nil)
                    Spacer(minLength: 2)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(store.format(nextDate))
                            .font(.headline.weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if nextDate != nil {
                            Text(dayLabel).font(.caption)
                        }
                    }
                }
            }
        }
        .foregroundStyle(ink)
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 25)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.2), value: sky.phase)
        }
        .overlay(RoundedRectangle(cornerRadius: 25).strokeBorder(ink.opacity(0.18), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func prayerIdentity(next: PrayerEvent?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("NEXT PRAYER")
                .font(.caption2.weight(.semibold))
                .tracking(1.6)
            Text(next?.prayer.name ?? "Unavailable")
                .font(.system(.largeTitle, design: .serif, weight: .medium))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.7)
            if let next {
                Text(next.prayer.arabic)
                    .font(.title3.weight(.medium))
            }
        }
    }

    private func countdownBlock(countdown: String, available: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(available ? countdown : "—")
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .minimumScaleFactor(0.55)
                .lineLimit(1)
            Text("Time remaining").font(.caption)
        }
    }

    private func scheduleHeader(schedule: PrayerDay) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Prayer times")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(p.ink)
                Spacer()
                Button(action: openTimetable) {
                    Label("Month", systemImage: "calendar")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(p.accent)
                }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .accessibilityLabel("Open monthly timetable")
            }
            Picker("Prayer day", selection: $showTomorrow) {
                Text("Today").tag(false)
                Text("Tomorrow").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if showTomorrow {
                Text(store.format(schedule.day, pattern: "EEEE, d MMMM"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(p.muted)
            }
        }
    }

    private func prayerTile(_ event: PrayerEvent, next: PrayerEvent?) -> some View {
        let highlighted = event.date != nil && event.date == next?.date && event.prayer == next?.prayer
        let reminder = event.prayer.isReminder && store.preferences.remindersEnabled && store.preferences.enabledPrayers.contains(event.prayer)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: event.prayer.icon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(p.accent)
                    .accessibilityHidden(true)
                Text(event.prayer.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(p.ink)
                Spacer(minLength: 0)
                if reminder {
                    Image(systemName: "bell")
                        .font(.caption2)
                        .foregroundStyle(p.muted)
                        .accessibilityLabel("Reminder enabled")
                }
            }
            if event.prayer.isVoluntary {
                HStack(spacing: 4) {
                    Text("Nafl")
                        .font(.caption2.weight(.medium))
                    Spacer(minLength: 0)
                    Text(event.prayer.arabic)
                        .font(.caption)
                        .lineLimit(1)
                }
                .foregroundStyle(p.muted)
                if let start = event.date, let end = event.endDate {
                    windowTimeRow("Starts", date: start)
                    windowTimeRow("Ends", date: end)
                } else {
                    Text("Unavailable")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(p.muted)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(store.format(event.date))
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(p.ink)
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    Text(event.prayer.arabic)
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(p.muted)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 69, alignment: .leading)
        .background(
            highlighted ? p.accent.opacity(scheme == .dark ? 0.17 : 0.10) : p.surface,
            in: RoundedRectangle(cornerRadius: 15)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .strokeBorder(highlighted ? p.accent : p.line, lineWidth: highlighted ? 1.5 : 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(highlighted ? .isSelected : [])
    }

    private func windowTimeRow(_ label: String, date: Date) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption2).foregroundStyle(p.muted)
            Spacer(minLength: 2)
            Text(store.format(date))
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(p.ink)
                .layoutPriority(1)
        }
    }
}

// Local sunrise and sunset drive the daily visual. This is an illustration,
// not an astronomical moon tracker. Prayer offsets do not alter the sky.
private struct RuknSkyState {
    enum Phase: String {
        case dawn = "Dawn"
        case daylight = "Daylight"
        case dusk = "Dusk"
        case night = "Night"
        case unavailable = "Sky unavailable"
    }

    let phase: Phase
    let progress: Double
    var isBright: Bool { phase == .daylight }
    var showsSun: Bool { phase == .daylight || phase == .dawn || phase == .dusk }
    var showsMoon: Bool { phase == .night }

    static func make(now: Date, calendar: Calendar, preferences: PrayerPreferences) -> RuknSkyState {
        var natural = preferences
        natural.offsets = [:]
        let calculator = PrayerCalculator(preferences: natural)
        let today = calculator.schedule(for: now)
        func event(_ prayer: Prayer, in day: PrayerDay) -> Date? {
            day.events.first { $0.prayer == prayer }?.date
        }
        func fraction(from start: Date, to end: Date) -> Double {
            let duration = end.timeIntervalSince(start)
            guard duration > 0 else { return 0.5 }
            return min(1, max(0, now.timeIntervalSince(start) / duration))
        }

        guard let sunrise = event(.sunrise, in: today),
              let sunset = event(.maghrib, in: today), sunrise < sunset else {
            return .init(phase: .unavailable, progress: 0.5)
        }
        let dawn = sunrise.addingTimeInterval(-40 * 60)
        let dusk = sunset.addingTimeInterval(40 * 60)
        if now >= dawn && now < sunrise {
            return .init(phase: .dawn, progress: fraction(from: dawn, to: sunrise))
        }
        if now >= sunrise && now < sunset {
            return .init(phase: .daylight, progress: fraction(from: sunrise, to: sunset))
        }
        if now >= sunset && now < dusk {
            return .init(phase: .dusk, progress: fraction(from: sunset, to: dusk))
        }
        // A stylized night indicator moves between sunset and sunrise.
        if now < dawn, let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           let previousSunset = event(.maghrib, in: calculator.schedule(for: yesterday)) {
            return .init(phase: .night, progress: fraction(from: previousSunset, to: sunrise))
        }
        if now >= dusk, let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           let nextSunrise = event(.sunrise, in: calculator.schedule(for: tomorrow)) {
            return .init(phase: .night, progress: fraction(from: sunset, to: nextSunrise))
        }
        return .init(phase: .unavailable, progress: 0.5)
    }

    func colors(dark: Bool) -> [Color] {
        switch phase {
        case .daylight:
            if dark {
                return [Color(red: 0.11, green: 0.27, blue: 0.44), Color(red: 0.24, green: 0.43, blue: 0.55)]
            }
            return [Color(red: 0.98, green: 0.94, blue: 0.85), Color(red: 0.82, green: 0.90, blue: 0.91)]
        case .dawn:
            return [Color(red: 0.13, green: 0.20, blue: 0.37), Color(red: 0.43, green: 0.31, blue: 0.37)]
        case .dusk:
            return [Color(red: 0.12, green: 0.21, blue: 0.35), Color(red: 0.42, green: 0.29, blue: 0.28)]
        case .night, .unavailable:
            return [Color(red: 0.055, green: 0.13, blue: 0.24), Color(red: 0.13, green: 0.27, blue: 0.43)]
        }
    }
}

private struct RuknSkyDial: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let sky: RuknSkyState
    let ink: Color

    private var markerX: CGFloat {
        switch sky.phase {
        case .dawn: return 0.18
        case .dusk: return 0.82
        default: return 0.21 + 0.58 * CGFloat(sky.progress)
        }
    }
    private var markerY: CGFloat {
        switch sky.phase {
        case .dawn: return 0.70 - 0.13 * CGFloat(sky.progress)
        case .dusk: return 0.57 + 0.13 * CGFloat(sky.progress)
        default: return CGFloat(0.60 - 0.37 * sin(.pi * sky.progress))
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                ZStack {
                    Circle().fill(ink.opacity(0.07))
                    Circle().strokeBorder(ink.opacity(0.28), lineWidth: 1)

                    // Layered horizon, original abstract artwork.
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: h * 0.71))
                        path.addQuadCurve(to: CGPoint(x: w, y: h * 0.61),
                                          control: CGPoint(x: w * 0.62, y: h * 0.46))
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h))
                        path.closeSubpath()
                    }
                    .fill(ink.opacity(0.13))
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: h * 0.79))
                        path.addQuadCurve(to: CGPoint(x: w, y: h * 0.76),
                                          control: CGPoint(x: w * 0.4, y: h * 0.67))
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h))
                        path.closeSubpath()
                    }
                    .fill(ink.opacity(0.14))

                    if sky.showsMoon {
                        Circle().fill(ink.opacity(0.8)).frame(width: 2, height: 2)
                            .position(x: w * 0.24, y: h * 0.29)
                        Circle().fill(ink.opacity(0.6)).frame(width: 3, height: 3)
                            .position(x: w * 0.72, y: h * 0.24)
                        Circle().fill(ink.opacity(0.45)).frame(width: 2, height: 2)
                            .position(x: w * 0.85, y: h * 0.47)
                    }

                    if sky.showsSun || sky.showsMoon {
                        ZStack {
                            Circle()
                                .fill(ink.opacity(0.10))
                                .frame(width: 33, height: 33)
                            Image(systemName: sky.showsSun ? "sun.max.fill" : "moon.stars.fill")
                                .font(.system(size: 18, weight: .light))
                                .foregroundStyle(ink)
                        }
                        .position(x: w * markerX, y: h * markerY)
                        .animation(reduceMotion ? nil : .linear(duration: 1), value: markerX)
                        .animation(reduceMotion ? nil : .linear(duration: 1), value: markerY)
                    } else {
                        Image(systemName: "cloud")
                            .font(.title2)
                            .foregroundStyle(ink.opacity(0.7))
                    }
                }
                .clipShape(Circle())
            }
            .aspectRatio(1, contentMode: .fit)
            Text(sky.phase.rawValue)
                .font(.caption2.weight(.medium))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Illustrative local sky: \(sky.phase.rawValue)")
    }
}
