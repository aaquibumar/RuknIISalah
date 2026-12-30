import Foundation

/// Offline solar approximation; local mosque timetables can differ.
/// Twilight events at extreme latitudes may be unavailable instead of invented.
struct PrayerCalculator {
    let preferences: PrayerPreferences
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = preferences.location.timeZone
        return cal
    }
    private func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
    private func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    // Hijri dates are displayed in the app; the lunar Hijri calendar does not
    // track summer/winter. Use an explicit local civil-date seasonal convention.
    // India / north: April through October; south: October through April.
    func ishraqCutoffHour(for date: Date) -> Int {
        switch preferences.ishraqSeasonMode ?? .automatic {
        case .summer: return 9
        case .winter: return 10
        case .automatic:
            let month = calendar.component(.month, from: date)
            let summer = preferences.location.latitude >= 0
                ? (4...10).contains(month)
                : (month >= 10 || month <= 4)
            return summer ? 9 : 10
        }
    }

    func schedule(for date: Date) -> PrayerDay {
        let cal = calendar
        let day = cal.startOfDay(for: date)
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? date
        let dayNumber = Double(cal.ordinality(of: .day, in: .year, for: day) ?? 1)
        let yearDays = Double(cal.range(of: .day, in: .year, for: day)?.count ?? 365)
        let gamma = 2 * Double.pi / yearDays * (dayNumber - 1)
        let dayTerms = 0.000075 + 0.001868 * cos(gamma) - 0.032077 * sin(gamma)
        let doubleTerms = -0.014615 * cos(2 * gamma) - 0.040849 * sin(2 * gamma)
        let equationOfTime = 229.18 * (dayTerms + doubleTerms)
        let declination1 = 0.006918 - 0.399912 * cos(gamma) + 0.070257 * sin(gamma)
        let declination2 = -0.006758 * cos(2 * gamma) + 0.000907 * sin(2 * gamma)
        let declination3 = -0.002697 * cos(3 * gamma) + 0.00148 * sin(3 * gamma)
        let declination = declination1 + declination2 + declination3
        let latitude = radians(preferences.location.latitude)
        let offsetMinutes = Double(preferences.location.timeZone.secondsFromGMT(for: noon)) / 60
        let solarNoon = 720 - 4 * preferences.location.longitude - equationOfTime + offsetMinutes

        func hourAngle(altitude: Double) -> Double? {
            let denominator = cos(latitude) * cos(declination)
            guard abs(denominator) > 1e-10 else { return nil }
            let value = (sin(radians(altitude)) - sin(latitude) * sin(declination)) / denominator
            guard value.isFinite, (-1...1).contains(value) else { return nil }
            return degrees(acos(value)) * 4
        }
        let sunriseDelta = hourAngle(altitude: -0.833)
        let fajrDelta = hourAngle(altitude: -preferences.method.fajrAngle)
        let asrAltitude = degrees(atan(1 / (preferences.asrMethod.factor + tan(abs(latitude - declination)))))
        let asrDelta = abs(latitude - declination) < .pi / 2 ? hourAngle(altitude: asrAltitude) : nil
        let maghrib = sunriseDelta.map { solarNoon + $0 }
        var isha: Double?
        if let angle = preferences.method.ishaAngle {
            isha = hourAngle(altitude: -angle).map { solarNoon + $0 }
        } else {
            // Umm al-Qura uses an interval after sunset, longer in Ramadan.
            var hijri = Calendar(identifier: .islamicUmmAlQura)
            hijri.timeZone = preferences.location.timeZone
            let evening = cal.date(byAdding: .day, value: 1, to: day) ?? day
            let interval = hijri.component(.month, from: evening) == 9 ? 120.0 : 90.0
            isha = maghrib.map { $0 + interval }
        }
        let rawMinutes: [Prayer: Double?] = [
            .fajr: fajrDelta.map { solarNoon - $0 },
            .sunrise: sunriseDelta.map { solarNoon - $0 },
            .dhuhr: solarNoon,
            .asr: asrDelta.map { solarNoon + $0 },
            .maghrib: maghrib,
            .isha: isha
        ]
        let minutes = rawMinutes.compactMapValues { $0 }

        let baseEvents = Prayer.allCases.filter { !$0.isVoluntary }.map { prayer -> PrayerEvent in
            guard let raw = minutes[prayer], raw.isFinite else { return .init(prayer: prayer, date: nil) }
            let minute = Int(raw.rounded()) + (preferences.offsets[prayer.rawValue] ?? 0)
            // Build a wall-clock time so the calendar handles the location time zone.
            let dayShift = Int(floor(Double(minute) / 1440))
            let clockMinute = (minute % 1440 + 1440) % 1440
            guard let target = cal.date(byAdding: .day, value: dayShift, to: day) else {
                return .init(prayer: prayer, date: nil)
            }
            let result = cal.date(bySettingHour: clockMinute / 60, minute: clockMinute % 60, second: 0, of: target)
            return .init(prayer: prayer, date: result)
        }
        let sunrise = baseEvents.first { $0.prayer == .sunrise }?.date
        let dhuhr = baseEvents.first { $0.prayer == .dhuhr }?.date
        let voluntary = morningWindows(on: day, sunrise: sunrise, dhuhr: dhuhr)
        // Case declaration order is the daily and monthly schedule order.
        let events = Prayer.allCases.map { prayer in
            (baseEvents + voluntary).first { $0.prayer == prayer }
                ?? PrayerEvent(prayer: prayer, date: nil)
        }
        return PrayerDay(day: day, events: events)
    }

    /// Custom local prayer windows, with their end times exclusive.
    /// Return unavailable rather than creating invalid windows at extreme latitudes.
    private func morningWindows(on day: Date, sunrise: Date?, dhuhr: Date?) -> [PrayerEvent] {
        let unavailable = [PrayerEvent(prayer: .ishraq, date: nil),
                           PrayerEvent(prayer: .chasht, date: nil)]
        let cal = calendar
        guard let sunrise, let dhuhr,
              cal.isDate(sunrise, inSameDayAs: day),
              cal.isDate(dhuhr, inSameDayAs: day),
              let cutoff = cal.date(bySettingHour: ishraqCutoffHour(for: day), minute: 0, second: 0, of: day)
        else { return unavailable }

        let firstStart = sunrise.addingTimeInterval(20 * 60)
        let buffer = min(30, max(0, preferences.chashtEndBufferMinutes ?? 0))
        let lastEnd = dhuhr.addingTimeInterval(-Double(buffer) * 60)
        guard firstStart < lastEnd else { return unavailable }

        let ishraqEnd = min(cutoff, lastEnd)
        let ishraq = firstStart < ishraqEnd
            ? PrayerEvent(prayer: .ishraq, date: firstStart, endDate: ishraqEnd)
            : PrayerEvent(prayer: .ishraq, date: nil)

        // Never start a morning prayer before Sunrise + 20 or after its end.
        let chashtStart = max(cutoff, firstStart)
        let chasht = chashtStart < lastEnd
            ? PrayerEvent(prayer: .chasht, date: chashtStart, endDate: lastEnd)
            : PrayerEvent(prayer: .chasht, date: nil)
        return [ishraq, chasht]
    }

    func days(starting date: Date, count: Int) -> [PrayerDay] {
        (0..<count).compactMap { index in
            calendar.date(byAdding: .day, value: index, to: calendar.startOfDay(for: date)).map { schedule(for: $0) }
        }
    }

    func nextPrayer(after date: Date) -> PrayerEvent? {
        days(starting: calendar.date(byAdding: .day, value: -1, to: date) ?? date, count: 4).flatMap(\.events)
            .filter { $0.prayer.isObligatory && ($0.date.map { $0 > date } ?? false) }
            .sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }.first
    }

    static func qiblaBearing(latitude: Double, longitude: Double) -> Double {
        let phi = latitude * .pi / 180
        let destination = 21.4225 * .pi / 180
        let delta = (39.8262 - longitude) * .pi / 180
        let y = sin(delta)
        let x = cos(phi) * tan(destination) - sin(phi) * cos(delta)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}
