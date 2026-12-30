import SwiftUI

struct TimetableView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme
    @State private var monthOffset = 0
    @State private var useHijriMonth = true

    private var p: RuknPalette { .init(dark: scheme == .dark) }

    private var monthCalendar: Calendar {
        if useHijriMonth {
            var calendar = Calendar(identifier: .islamicUmmAlQura)
            calendar.timeZone = store.preferences.location.timeZone
            return calendar
        }
        return store.calendar
    }

    private func monthTitle(_ date: Date) -> String {
        if !useHijriMonth { return store.format(date, pattern: "MMMM yyyy") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en")
        formatter.calendar = monthCalendar
        formatter.timeZone = store.preferences.location.timeZone
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: date) + " AH"
    }

    var body: some View {
        let cal = monthCalendar
        let current = cal.date(byAdding: .month, value: monthOffset, to: Date()) ?? Date()
        let monthStart = cal.dateInterval(of: .month, for: current)?.start ?? current
        let count = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let days = store.calculator.days(starting: monthStart, count: count)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Prayer timetable").font(.largeTitle.weight(.semibold)).foregroundStyle(p.ink)
                Text(store.preferences.location.name).font(.subheadline).foregroundStyle(p.muted)
                Picker("Calendar", selection: $useHijriMonth) {
                    Text("Hijri").tag(true)
                    Text("Gregorian").tag(false)
                }
                .pickerStyle(.segmented)
                .onChange(of: useHijriMonth) { _ in monthOffset = 0 }
                HStack {
                    Button { monthOffset -= 1 } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }.accessibilityLabel("Previous month")
                    Spacer()
                    Text(monthTitle(monthStart)).font(.headline).foregroundStyle(p.ink)
                    Spacer()
                    Button { monthOffset += 1 } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 44)
                    }.accessibilityLabel("Next month")
                }.foregroundStyle(p.accent)

                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            VStack(spacing: 3) {
                                Text("Date").font(.caption.weight(.semibold))
                                Text("Hijri").font(.caption2)
                            }
                            .foregroundStyle(p.ink)
                            .frame(width: 132, height: 49)
                            ForEach(Prayer.allCases) { prayer in
                                VStack(spacing: 3) {
                                    Text(prayer.name).font(.caption.weight(.semibold)).foregroundStyle(p.ink)
                                    if prayer.isVoluntary {
                                        Text("Start – end").font(.caption2).foregroundStyle(p.muted)
                                    }
                                }
                                .frame(width: columnWidth(prayer), height: 49)
                            }
                        }
                        .background(p.accent.opacity(0.12))

                        ForEach(days) { day in
                            let isToday = store.calendar.isDateInToday(day.day)
                            Divider()
                            HStack(spacing: 0) {
                                VStack(spacing: 4) {
                                    Text(store.format(day.day, pattern: "d EEE"))
                                        .font(.caption.weight(isToday ? .semibold : .regular))
                                        .foregroundStyle(p.ink)
                                    Text(store.hijriDate(day.day))
                                        .font(.caption2)
                                        .foregroundStyle(p.muted)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                }
                                .padding(.horizontal, 5)
                                .frame(width: 132, height: 56)

                                ForEach(day.events) { event in
                                    eventCell(event, bold: isToday)
                                }
                            }
                            .background(isToday ? p.accent.opacity(0.13) : p.surface)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(p.line))
                }

                Text("Swipe horizontally for all eight entries. Ishraq and Chasht show their prayer windows; a dash means unavailable.")
                    .font(.caption).foregroundStyle(p.muted)
                Text("Hijri dates are calculated. End times are exclusive; check your local mosque's zawal guidance.")
                    .font(.caption).foregroundStyle(p.muted)
                DedicationFooter()
            }.padding(20)
        }.background(p.background.ignoresSafeArea())
    }

    private func columnWidth(_ prayer: Prayer) -> CGFloat {
        prayer.isVoluntary ? 108 : 84
    }

    private func eventCell(_ event: PrayerEvent, bold: Bool) -> some View {
        VStack(spacing: 3) {
            if event.prayer.isVoluntary {
                if let start = event.date, let end = event.endDate {
                    Text("From " + store.format(start))
                    Text("To " + store.format(end))
                } else {
                    Text("—")
                }
            } else {
                Text(store.format(event.date))
            }
        }
        .font(.system(.caption, design: .monospaced))
        .fontWeight(bold ? .semibold : .regular)
        .foregroundStyle(p.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(width: columnWidth(event.prayer), height: 56)
        .accessibilityElement(children: .combine)
    }
}
