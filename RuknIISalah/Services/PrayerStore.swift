import AVFoundation
import AudioToolbox
import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class PrayerStore: ObservableObject {
    @Published var preferences: PrayerPreferences {
        didSet {
            if let data = try? JSONEncoder().encode(preferences) {
                UserDefaults.standard.set(data, forKey: "prayerPreferences.v1")
            }
        }
    }
    @Published var reminderOptions: PrayerReminderOptions {
        didSet {
            if let data = try? JSONEncoder().encode(reminderOptions) {
                UserDefaults.standard.set(data, forKey: "rukn.reminderOptions.v1")
            }
        }
    }
    @Published private(set) var reminderStatus = "Reminders are off."
    @Published private(set) var scheduling = false
    private var revision = 0
    private var queuedRefresh: Task<Void, Never>?
    @Published private(set) var testStatus = ""
    @Published private(set) var importingAdhanProfiles: Set<String> = []
    @Published private(set) var onlineAdhanBusy = false

    init() {
        if let data = UserDefaults.standard.data(forKey: "prayerPreferences.v1"),
           let saved = try? JSONDecoder().decode(PrayerPreferences.self, from: data) {
            preferences = saved
        } else {
            preferences = PrayerPreferences()
        }
        var savedOptions: PrayerReminderOptions
        let previousData = UserDefaults.standard.data(forKey: "rukn.reminderOptions.v1")
        let decodedOptions = previousData.flatMap { try? JSONDecoder().decode(PrayerReminderOptions.self, from: $0) }
        savedOptions = decodedOptions ?? PrayerReminderOptions()
        let migrate = savedOptions.soundLibrary == nil
        if migrate {
            savedOptions.soundLibrary = AdhanSoundLibrary.initial(legacyName: savedOptions.importedRecordingName)
            if savedOptions.adhanSound == .recording,
               savedOptions.soundLibrary?.defaultProfileID == nil {
                savedOptions.adhanSound = .system
            }
        }
        reminderOptions = savedOptions
        // Save the migration once; existing rules and prayer selections remain.
        if migrate, (previousData == nil || decodedOptions != nil),
           let data = try? JSONEncoder().encode(savedOptions) {
            UserDefaults.standard.set(data, forKey: "rukn.reminderOptions.v1")
        }
    }

    var calculator: PrayerCalculator { PrayerCalculator(preferences: preferences) }
    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = preferences.location.timeZone
        return cal
    }
    func format(_ date: Date?, pattern: String = "h:mm a") -> String {
        guard let date else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeZone = preferences.location.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
    func hijriDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .islamicUmmAlQura)
        formatter.timeZone = preferences.location.timeZone
        formatter.locale = Locale(identifier: "en")
        formatter.dateFormat = "d MMMM yyyy"
        return formatter.string(from: date) + " AH"
    }

    func choose(location: PrayerLocation) {
        preferences.location = location
        preferences.hasConfirmedLocation = true
    }

    func setReminders(_ enabled: Bool) async {
        queuedRefresh?.cancel()
        preferences.remindersEnabled = enabled
        await refreshReminders(requestPermission: enabled)
    }

    // Coalesce rapid Stepper/DatePicker edits. Global app observation invokes
    // this whenever calculation settings or prayer reminder rules change.
    func enqueueReminderRefresh() {
        queuedRefresh?.cancel()
        guard preferences.remindersEnabled else { return }
        reminderStatus = "Updating reminder schedule…"
        queuedRefresh = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 450_000_000) } catch { return }
            guard let self, self.preferences.remindersEnabled else { return }
            await self.refreshReminders()
        }
    }

    func congregation(for prayer: Prayer, day: PrayerDay) -> CongregationTimes {
        PrayerReminderPlanner.congregation(prayer: prayer, day: day,
                                           preferences: preferences, options: reminderOptions)
    }

    func rule(for prayer: Prayer) -> CongregationRule {
        reminderOptions.rules[prayer.rawValue] ?? CongregationRule()
    }

    func setRule(_ rule: CongregationRule, for prayer: Prayer) {
        guard prayer.isObligatory else { return }
        reminderOptions.rules[prayer.rawValue] = rule
    }

    var nextConfiguredReminder: PlannedPrayerReminder? {
        guard preferences.hasConfirmedLocation else { return nil }
        return PrayerReminderPlanner.plan(after: Date(), preferences: preferences,
                                          options: reminderOptions).first
    }

    /// Schedule the earliest upcoming alerts, always below the app's 60-request
    /// budget (and leave several slots for iOS/test reminders).
    func refreshReminders(requestPermission: Bool = false) async {
        revision += 1
        let currentRevision = revision
        scheduling = true
        defer { if revision == currentRevision { scheduling = false } }
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard revision == currentRevision else { return }

        // Remove only Rukn prayer notifications, including pre-v0.7 ones.
        center.removePendingNotificationRequests(withIdentifiers: pending.filter {
            $0.identifier.hasPrefix("rukn.prayer.")
        }.map(\.identifier))
        if !preferences.remindersEnabled {
            reminderStatus = "Reminders are off."
            return
        }
        guard preferences.hasConfirmedLocation else {
            reminderStatus = "Choose or confirm your location first."
            return
        }

        do {
            var settings = await center.notificationSettings()
            guard revision == currentRevision else { return }
            // A permission request may overlap a location change/foreground
            // refresh. Request if not yet determined rather than losing it.
            if requestPermission || settings.authorizationStatus == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                settings = await center.notificationSettings()
            }
            guard revision == currentRevision else { return }
            guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else {
                reminderStatus = "Notifications are not permitted. Open iOS Settings to allow them."
                return
            }

            let now = Date()
            let snapshot = preferences
            let rules = reminderOptions
            let otherCount = pending.filter { !$0.identifier.hasPrefix("rukn.prayer.") }.count
            let budget = max(0, 60 - otherCount)
            let events = PrayerReminderPlanner.plan(after: now, preferences: snapshot, options: rules)
            let batch = UUID().uuidString
            var scheduled = [Date]()
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(secondsFromGMT: 0)!

            for event in events {
                guard revision == currentRevision else { return }
                guard scheduled.count < budget else { break }
                guard event.date > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = event.title
                content.body = event.message
                content.threadIdentifier = "rukn.salah"
                content.sound = Self.sound(for: event.kinds, prayer: event.prayer, options: rules)

                var components = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: event.date)
                components.timeZone = utc.timeZone
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let id = "rukn.prayer.\(event.prayer.rawValue).\(Int(event.date.timeIntervalSince1970)).\(batch)"
                try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                // If another refresh began during the asynchronous add, remove
                // this outdated request even if it wasn't visible to its query.
                if revision != currentRevision {
                    center.removePendingNotificationRequests(withIdentifiers: [id])
                    return
                }
                scheduled.append(event.date)
            }
            if revision == currentRevision {
                if let last = scheduled.last {
                    reminderStatus = "\(scheduled.count) upcoming alerts scheduled through \(format(last, pattern: "d MMM, h:mm a"))."
                    if settings.soundSetting == .disabled {
                        reminderStatus += " Notification sounds are off in iOS."
                    }
                } else if budget == 0 {
                    reminderStatus = "Notification queue is full. Try again later."
                } else {
                    reminderStatus = "No valid upcoming reminders selected."
                }
            }
        } catch {
            if revision == currentRevision {
                reminderStatus = "Could not finish scheduling: \(error.localizedDescription). Open the app to retry."
            }
        }
    }

    private static func sound(for kinds: [PrayerReminderKind], prayer: Prayer,
                              options: PrayerReminderOptions) -> UNNotificationSound? {
        if kinds.contains(.adhan) {
            let choice = options.adhanChoice(for: prayer)
            if choice == AdhanSoundChoice.silent {
                return kinds.contains(.jamaat) || kinds.contains(.iqamah)
                    ? (options.quietCongregation ? nil : .default) : nil
            }
            if let profileID = AdhanSoundChoice.profileID(choice),
               let recording = options.soundLibrary?.profiles.first(where: { $0.id == profileID })?.recording,
               let filename = AdhanAudioFile.clipFilename(recording),
               AdhanAudioFile.hasClip(recording) {
                return UNNotificationSound(named: UNNotificationSoundName(rawValue: filename))
            }
            // Missing recording: a standard notification rather than silence.
            return .default
        }
        if kinds.contains(.nafl) { return .default }
        return options.quietCongregation ? nil : .default
    }

    func sendTestAdhan(for prayer: Prayer = .fajr) async {
        let center = UNUserNotificationCenter.current()
        do {
            let allowed = try await center.requestAuthorization(options: [.alert, .sound])
            guard allowed else {
                testStatus = "Notifications are not permitted. Open iOS Settings."
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Rukn II · " + prayer.name + " Adhan test"
            content.body = "This is a test notification, not a prayer time."
            content.sound = Self.sound(for: [.adhan], prayer: prayer, options: reminderOptions)
            let id = "rukn.test.adhan"
            center.removePendingNotificationRequests(withIdentifiers: [id])
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
            try await center.add(.init(identifier: id, content: content, trigger: trigger))
            testStatus = "Test scheduled in 5 seconds. Lock your iPhone to test background delivery."
        } catch {
            testStatus = "Could not schedule test: \(error.localizedDescription)"
        }
    }
}

// MARK: - Reminder configuration (stored separately; the widget model is unchanged)

enum AdhanSoundMode: String, Codable, CaseIterable, Identifiable {
    case system, recording, silent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System sound"
        case .recording: return "My Adhan recording"
        case .silent: return "Silent notification"
        }
    }
}

enum CongregationTimingMode: String, Codable, CaseIterable, Identifiable {
    case afterAdhan, fixedClock, beforeJamaat
    var id: String { rawValue }
    var title: String {
        switch self {
        case .afterAdhan: return "After Adhan"
        case .fixedClock: return "Fixed mosque time"
        case .beforeJamaat: return "Before Jamaat"
        }
    }
}

struct CongregationTiming: Codable, Equatable {
    var enabled = false
    var mode: CongregationTimingMode = .afterAdhan
    var minutes = 20
    var clockMinute = 12 * 60

    static var iqamahDefault: Self {
        .init(enabled: false, mode: .beforeJamaat, minutes: 0, clockMinute: 12 * 60)
    }
}

struct CongregationRule: Codable, Equatable {
    var jamaat = CongregationTiming()
    var iqamah = CongregationTiming.iqamahDefault
}

struct PrayerReminderOptions: Codable, Equatable {
    var rules: [String: CongregationRule] = [:]
    var adhanSound: AdhanSoundMode = .system
    var importedRecordingName: String? = nil
    var quietCongregation = false
    // Optional for compatibility with all saved v0.7 reminder options.
    var soundLibrary: AdhanSoundLibrary? = nil

    var defaultAdhanChoice: String {
        switch adhanSound {
        case .system: return AdhanSoundChoice.system
        case .silent: return AdhanSoundChoice.silent
        case .recording:
            if let id = soundLibrary?.defaultProfileID { return AdhanSoundChoice.profile(id) }
            return AdhanSoundChoice.system
        }
    }

    func adhanChoice(for prayer: Prayer) -> String {
        let choice = soundLibrary?.overrides[prayer.rawValue] ?? defaultAdhanChoice
        if let id = AdhanSoundChoice.profileID(choice),
           let profile = soundLibrary?.profiles.first(where: { $0.id == id }),
           !profile.supports(prayer) {
            return AdhanSoundChoice.system
        }
        return choice
    }
}

enum PrayerReminderKind: String, CaseIterable {
    case adhan, nafl, iqamah, jamaat
    var title: String {
        switch self {
        case .adhan: return "Adhan"
        case .nafl: return "Nafl"
        case .iqamah: return "Iqamah"
        case .jamaat: return "Jamaat"
        }
    }
}

struct PlannedPrayerReminder {
    let prayer: Prayer
    let date: Date
    var kinds: [PrayerReminderKind]

    var title: String {
        if kinds == [.nafl] { return "\(prayer.name) window begins" }
        return prayer.name + " · " + kinds.map(\.title).joined(separator: " & ")
    }

    var message: String {
        if kinds == [.nafl] { return "Optional Nafl prayer reminder." }
        if kinds == [.adhan] { return "It is time for \(prayer.name) Salah." }
        return "Your configured \(kinds.map(\.title).joined(separator: " / ")) reminder. Confirm local mosque timings."
    }
}

struct CongregationTimes {
    let start: Date?
    let end: Date?
    let jamaat: Date?
    let iqamah: Date?
    let jamaatIssue: String?
    let iqamahIssue: String?
}

// MARK: - Offline reminder planner

enum PrayerReminderPlanner {
    static func congregation(prayer: Prayer, day: PrayerDay,
                             preferences: PrayerPreferences,
                             options: PrayerReminderOptions) -> CongregationTimes {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = preferences.location.timeZone
        func onDay(_ prayer: Prayer, _ day: PrayerDay) -> Date? {
            day.events.first { $0.prayer == prayer }?.date
        }
        let start = onDay(prayer, day)
        let end: Date?
        switch prayer {
        case .fajr: end = onDay(.sunrise, day)
        case .dhuhr: end = onDay(.asr, day)
        case .asr: end = onDay(.maghrib, day)
        case .maghrib: end = onDay(.isha, day)
        case .isha:
            end = cal.date(byAdding: .day, value: 1, to: day.day).flatMap {
                onDay(.fajr, PrayerCalculator(preferences: preferences).schedule(for: $0))
            }
        default: end = nil
        }
        guard let start, let end, start < end else {
            return .init(start: start, end: end, jamaat: nil, iqamah: nil,
                         jamaatIssue: "Prayer window unavailable.",
                         iqamahIssue: "Prayer window unavailable.")
        }
        let rule = options.rules[prayer.rawValue] ?? CongregationRule()

        func resolve(_ timing: CongregationTiming, jamaat: Date?) -> Date? {
            var candidate: Date?
            switch timing.mode {
            case .afterAdhan:
                guard (0...240).contains(timing.minutes) else { return nil }
                candidate = start.addingTimeInterval(Double(timing.minutes) * 60)
            case .beforeJamaat:
                guard let jamaat, (0...120).contains(timing.minutes) else { return nil }
                candidate = jamaat.addingTimeInterval(-Double(timing.minutes) * 60)
            case .fixedClock:
                guard (0..<1440).contains(timing.clockMinute) else { return nil }
                let hour = timing.clockMinute / 60, minute = timing.clockMinute % 60
                // Treat an after-midnight Isha time as the following day, not
                // as an already passed clock time. No other prayer rolls over.
                let base = cal.startOfDay(for: start)
                candidate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: base)
                if prayer == .isha, let current = candidate, current < start,
                   let nextDay = cal.date(byAdding: .day, value: 1, to: base) {
                    candidate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: nextDay)
                }
                // Do not silently shift nonexistent local times at DST changes.
                if let candidate {
                    guard cal.component(.hour, from: candidate) == hour,
                          cal.component(.minute, from: candidate) == minute else { return nil }
                }
            }
            guard let candidate, candidate >= start, candidate < end else { return nil }
            return candidate
        }

        let jamaat = resolve(rule.jamaat, jamaat: nil)
        var iqamah = resolve(rule.iqamah, jamaat: jamaat)
        var iqamahIssue = iqamah == nil
            ? (rule.iqamah.mode == .beforeJamaat && jamaat == nil
               ? "Set a valid Jamaat time first." : "Outside the prayer window.") : nil
        if let i = iqamah, let j = jamaat,
           (rule.jamaat.enabled || rule.iqamah.mode == .beforeJamaat), i > j {
            iqamah = nil
            iqamahIssue = "Iqamah cannot be later than Jamaat."
        }
        return .init(start: start, end: end, jamaat: jamaat, iqamah: iqamah,
                     jamaatIssue: jamaat == nil ? "Outside the prayer window." : nil,
                     iqamahIssue: iqamahIssue)
    }

    static func plan(after now: Date, preferences: PrayerPreferences,
                     options: PrayerReminderOptions) -> [PlannedPrayerReminder] {
        guard preferences.hasConfirmedLocation else { return [] }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = preferences.location.timeZone
        let start = cal.date(byAdding: .day, value: -1, to: now) ?? now
        let cutoff = cal.date(byAdding: .day, value: 14, to: now) ?? now.addingTimeInterval(14 * 86400)
        let calculator = PrayerCalculator(preferences: preferences)
        var result: [String: PlannedPrayerReminder] = [:]

        func append(_ prayer: Prayer, _ date: Date?, _ kind: PrayerReminderKind) {
            guard let date, date > now, date <= cutoff else { return }
            // Identical prayer + instant gets one notification, not three.
            let key = "\(prayer.rawValue).\(Int(date.timeIntervalSince1970))"
            if var current = result[key] {
                if !current.kinds.contains(kind) { current.kinds.append(kind) }
                result[key] = current
            } else {
                result[key] = .init(prayer: prayer, date: date, kinds: [kind])
            }
        }

        for day in calculator.days(starting: start, count: 16) {
            for event in day.events where event.prayer.isReminder {
                if preferences.enabledPrayers.contains(event.prayer) {
                    append(event.prayer, event.date, event.prayer.isVoluntary ? .nafl : .adhan)
                }
                guard event.prayer.isObligatory else { continue }
                let rule = options.rules[event.prayer.rawValue] ?? CongregationRule()
                guard rule.jamaat.enabled || rule.iqamah.enabled else { continue }
                let times = congregation(prayer: event.prayer, day: day, preferences: preferences, options: options)
                if rule.iqamah.enabled { append(event.prayer, times.iqamah, .iqamah) }
                if rule.jamaat.enabled { append(event.prayer, times.jamaat, .jamaat) }
            }
        }
        return result.values.sorted {
            if $0.date == $1.date { return $0.prayer.rawValue < $1.prayer.rawValue }
            return $0.date < $1.date
        }
    }
}

// MARK: - Adhan sound library (local and opt-in online audio)

enum OnlineAdhanVariant: String, Codable, Sendable {
    case fajr, standard, unclassified
    var title: String {
        switch self {
        case .fajr: return "Fajr"
        case .standard: return "Other four prayers"
        case .unclassified: return "Version not labelled by source"
        }
    }
}

struct OnlineAdhanEntry: Identifiable, Sendable {
    let id: String
    let title: String
    let region: String
    let flag: String
    let variant: OnlineAdhanVariant
    let address: String
    let sourcePage: String
    let credit: String

    var profileID: String { "online." + id }
    var url: URL? { URL(string: address) }
    var sourceURL: URL? { URL(string: sourcePage) }
    var isSaudi: Bool { region.hasSuffix("Saudi Arabia") }
    var licenseURL: URL? {
        isSaudi ? URL(string: "https://creativecommons.org/licenses/by/3.0/") : nil
    }
    // The source's Maghrib video includes a wait before the actual call.
    // An approximate segment is trimmed from that specific video only.
    var callSegment: CMTimeRange? {
        guard id == "makkah-maghrib" else { return nil }
        return CMTimeRange(start: CMTime(seconds: 113, preferredTimescale: 600),
                           duration: CMTime(seconds: 183, preferredTimescale: 600))
    }
}

enum OnlineAdhanCatalogue {
    private static let archivePage = "https://archive.org/details/adhan.recordings.from.doha.qatar"
    private static let aladhanPage = "https://aladhan.com/download-adhans"
    private static func doha(_ id: String, _ title: String, _ file: String, _ variant: OnlineAdhanVariant) -> OnlineAdhanEntry {
        .init(id: id, title: title, region: "Doha, Qatar", flag: "🇶🇦", variant: variant,
              address: "https://archive.org/download/adhan.recordings.from.doha.qatar/" + file + ".mp3",
              sourcePage: archivePage,
              credit: "Adhan Recordings from Doha, Qatar · Internet Archive. Marked Public Domain Mark 1.0 by the uploader; original recordist and rights have not been independently verified.")
    }
    private static func aladhan(_ id: String, _ title: String, _ region: String, _ flag: String, _ file: String) -> OnlineAdhanEntry {
        .init(id: id, title: title, region: region, flag: flag, variant: .unclassified,
              address: "https://cdn.aladhan.com/audio/adhans/" + file + ".mp3",
              sourcePage: aladhanPage,
              credit: "AlAdhan public Adhan collection. The source provides the audio free of charge and its operator permits use in free apps. Individual recording rights and prayer versions are not independently verified.")
    }
    static let fajr = doha("doha-fajr", "Doha · Fajr", "Adhan_Doha_Qatar_01_Fajr_Adhan", .fajr)
    static let standard = doha("doha-dhuhr", "Doha · Standard", "Adhan_Doha_Qatar_02_Dhuhr_Adhan", .standard)
    static let saudiEntries: [OnlineAdhanEntry] = [
        .init(id: "makkah-2013", title: "Makkah · Masjid al-Haram", region: "Makkah, Saudi Arabia", flag: "🇸🇦",
              variant: .unclassified,
              address: "https://upload.wikimedia.org/wikipedia/commons/transcoded/a/a7/Adhan%2C_Great_Mosque_of_Mecca_-_Jan_21%2C_2013.webm/Adhan%2C_Great_Mosque_of_Mecca_-_Jan_21%2C_2013.webm.360p.mpeg4.mov",
              sourcePage: "https://commons.wikimedia.org/wiki/File:Adhan%2C_Great_Mosque_of_Mecca_-_Jan_21%2C_2013.webm",
              credit: "Seyfula Islam, 21 January 2013. Audio extracted from Wikimedia’s QuickTime transcode; notification excerpt shortened. Licensed CC BY 3.0 via Wikimedia Commons. See original source and licence below."),
        .init(id: "makkah-maghrib", title: "Makkah · Maghrib", region: "Makkah, Saudi Arabia", flag: "🇸🇦",
              variant: .standard,
              address: "https://upload.wikimedia.org/wikipedia/commons/transcoded/6/6d/Maghrib_Adhan_at_the_Masjid_al_Haram%2C_Mecca_-_25_Feb%2C_2012.webm/Maghrib_Adhan_at_the_Masjid_al_Haram%2C_Mecca_-_25_Feb%2C_2012.webm.360p.mpeg4.mov",
              sourcePage: "https://commons.wikimedia.org/wiki/File:Maghrib_Adhan_at_the_Masjid_al_Haram%2C_Mecca_-_25_Feb%2C_2012.webm",
              credit: "3omar Faruq, 25 February 2012. Audio extracted from Wikimedia’s QuickTime transcode, trimmed approximately to the call (1:53–4:56); notification excerpt shortened. Preview before assigning. Licensed CC BY 3.0 via Wikimedia Commons. See original source and licence below."),
        .init(id: "madinah-nabawi", title: "Madinah · Masjid an-Nabawi", region: "Madinah, Saudi Arabia", flag: "🇸🇦",
              variant: .unclassified,
              address: "https://upload.wikimedia.org/wikipedia/commons/transcoded/7/7c/33937_ejaz215_call-to-prayer-from-the-prophet-s-mo.ogg/33937_ejaz215_call-to-prayer-from-the-prophet-s-mo.ogg.mp3",
              sourcePage: "https://commons.wikimedia.org/wiki/File:33937_ejaz215_call-to-prayer-from-the-prophet-s-mo.ogg",
              credit: "ejaz215 (Freesound #33937). Wikimedia MP3 transcode; notification excerpt shortened. Licensed CC BY 3.0 via Wikimedia Commons. See original source and licence below.")
    ]
    static let entries: [OnlineAdhanEntry] = [
        fajr, standard,
        doha("doha-asr", "Doha · Asr", "Adhan_Doha_Qatar_03_Asr_Adhan", .standard),
        doha("doha-maghrib", "Doha · Maghrib", "Adhan_Doha_Qatar_04_Maghrib_Adhan", .standard),
        doha("doha-isha", "Doha · Isha", "Adhan_Doha_Qatar_05_Isha_Adhan", .standard),
        aladhan("aladhan-ozcan", "Hafiz Mustafa Özcan", "Türkiye", "🇹🇷", "a2"),
        aladhan("aladhan-dubai", "Mishary Alafasy · Dubai One TV", "UAE", "🇦🇪", "a4"),
        aladhan("aladhan-alafasy", "Mishary Rashid Alafasy", "AlAdhan collection", "🎧", "a9"),
        aladhan("aladhan-nafees", "Ahmad al-Nafees", "AlAdhan collection", "🎧", "a1"),
        aladhan("aladhan-zahrani", "Mansour Al-Zahrani", "AlAdhan collection", "🎧", "a11-mansour-al-zahrani")
    ] + saudiEntries
    static func entry(_ id: String?) -> OnlineAdhanEntry? {
        entries.first { $0.id == id }
    }
}


enum AdhanSoundChoice {
    static let system = "system"
    static let silent = "silent"
    static let inherit = "inherit"
    static func profile(_ id: String) -> String { "profile:" + id }
    static func profileID(_ choice: String) -> String? {
        guard choice.hasPrefix("profile:") else { return nil }
        return String(choice.dropFirst("profile:".count))
    }
}

struct AdhanRecording: Codable, Equatable, Sendable {
    let assetID: String
    let originalName: String
    let fullExtension: String?
    let fullDuration: Double?
    let clipDuration: Double
    var sourceID: String? = nil
    var confirmedVariant: OnlineAdhanVariant? = nil
}

struct AdhanProfile: Codable, Equatable, Identifiable {
    let id: String
    var title: String
    var country: String
    var flag: String
    var recording: AdhanRecording? = nil

    var label: String { flag + " " + title }
    var ready: Bool { recording.map { AdhanAudioFile.hasClip($0) } ?? false }
    var onlineEntry: OnlineAdhanEntry? { OnlineAdhanCatalogue.entry(recording?.sourceID) }
    var variant: OnlineAdhanVariant? {
        guard let entry = onlineEntry else { return nil }
        return entry.variant == .unclassified ? (recording?.confirmedVariant ?? .unclassified) : entry.variant
    }
    func supports(_ prayer: Prayer?) -> Bool {
        switch variant {
        case .fajr?: return prayer == .fajr
        case .standard?: return prayer != .fajr
        case .unclassified?: return false
        case nil: return true
        }
    }
}

struct AdhanSoundLibrary: Codable, Equatable {
    var profiles: [AdhanProfile]
    var defaultProfileID: String? = nil
    var overrides: [String: String] = [:]

    static func initial(legacyName: String?) -> Self {
        var profiles: [AdhanProfile] = [
            .init(id: "makkah", title: "Makkah", country: "Saudi Arabia", flag: "🇸🇦"),
            .init(id: "madinah", title: "Madinah", country: "Saudi Arabia", flag: "🇸🇦"),
            .init(id: "cairo", title: "Cairo", country: "Egypt", flag: "🇪🇬"),
            .init(id: "istanbul", title: "Istanbul", country: "Türkiye", flag: "🇹🇷"),
            .init(id: "india", title: "India", country: "India", flag: "🇮🇳"),
            .init(id: "morocco", title: "Morocco", country: "Morocco", flag: "🇲🇦"),
            .init(id: "indonesia", title: "Indonesia", country: "Indonesia", flag: "🇮🇩"),
            .init(id: "uae", title: "United Arab Emirates", country: "UAE", flag: "🇦🇪")
        ]
        var defaultID: String?
        if let legacy = AdhanAudioFile.legacyRecording(originalName: legacyName) {
            // The older app saved only the notification excerpt. Preserve it
            // and its selection; never claim to have the missing full audio.
            profiles.insert(.init(id: "legacy", title: "My existing Adhan",
                                  country: "Previously imported", flag: "🎧", recording: legacy), at: 0)
            defaultID = "legacy"
        }
        return .init(profiles: profiles, defaultProfileID: defaultID)
    }
}

@MainActor
extension PrayerStore {
    var adhanLibrary: AdhanSoundLibrary {
        reminderOptions.soundLibrary ?? AdhanSoundLibrary.initial(legacyName: reminderOptions.importedRecordingName)
    }

    var readyAdhanProfiles: [AdhanProfile] { adhanLibrary.profiles.filter(\.ready) }

    func adhanProfile(_ id: String) -> AdhanProfile? {
        adhanLibrary.profiles.first { $0.id == id }
    }

    func adhanChoiceTitle(_ choice: String) -> String {
        switch choice {
        case AdhanSoundChoice.system: return "System sound"
        case AdhanSoundChoice.silent: return "Silent notification"
        case AdhanSoundChoice.inherit: return "Use default"
        default:
            if let id = AdhanSoundChoice.profileID(choice), let profile = adhanProfile(id) {
                return profile.title + (profile.ready ? "" : " (unavailable)")
            }
            return "System sound"
        }
    }

    func setDefaultAdhan(_ choice: String) {
        var options = reminderOptions
        var library = adhanLibrary
        if choice == AdhanSoundChoice.system {
            options.adhanSound = .system
        } else if choice == AdhanSoundChoice.silent {
            options.adhanSound = .silent
        } else if let id = AdhanSoundChoice.profileID(choice), let profile = adhanProfile(id), profile.ready, profile.supports(nil) {
            options.adhanSound = .recording
            library.defaultProfileID = id
        } else { return }
        options.soundLibrary = library
        reminderOptions = options
    }

    func adhanOverride(for prayer: Prayer) -> String {
        adhanLibrary.overrides[prayer.rawValue] ?? AdhanSoundChoice.inherit
    }

    func setAdhanOverride(_ choice: String, prayer: Prayer) {
        guard prayer.isObligatory else { return }
        var library = adhanLibrary
        if choice == AdhanSoundChoice.inherit {
            library.overrides.removeValue(forKey: prayer.rawValue)
        } else if choice == AdhanSoundChoice.system || choice == AdhanSoundChoice.silent {
            library.overrides[prayer.rawValue] = choice
        } else if let id = AdhanSoundChoice.profileID(choice), let profile = adhanProfile(id), profile.ready, profile.supports(prayer) {
            library.overrides[prayer.rawValue] = choice
        } else { return }
        reminderOptions.soundLibrary = library
    }

    func addAdhanProfile(title: String, country: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let region = country.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var library = adhanLibrary
        library.profiles.append(.init(id: UUID().uuidString, title: String(name.prefix(80)),
                                      country: region.isEmpty ? "Personal recording" : String(region.prefix(80)), flag: "🎧"))
        reminderOptions.soundLibrary = library
    }

    func onlineRecordingReady(_ entry: OnlineAdhanEntry) -> Bool {
        guard let profile = adhanProfile(entry.profileID), let recording = profile.recording,
              recording.sourceID == entry.id else { return false }
        return profile.ready && AdhanAudioFile.hasFull(recording)
    }

    // Runs on the main actor for consistent profile/settings updates. Networking
    // and audio conversion suspend rather than block the settings UI.
    private func cacheOnlineAdhan(_ entry: OnlineAdhanEntry) async throws {
        if onlineRecordingReady(entry) { return }
        let recording = try await AdhanAudioFile.download(entry)
        var library = adhanLibrary
        let profile = AdhanProfile(id: entry.profileID, title: entry.title, country: entry.region,
                                   flag: entry.flag, recording: recording)
        let old = library.profiles.first(where: { $0.id == profile.id })?.recording
        if let index = library.profiles.firstIndex(where: { $0.id == profile.id }) {
            library.profiles[index] = profile
        } else {
            library.profiles.append(profile)
        }
        reminderOptions.soundLibrary = library
        if let old, !library.profiles.contains(where: { $0.recording?.assetID == old.assetID }) {
            AdhanAudioFile.remove(old)
        }
        enqueueReminderRefresh()
    }

    func downloadOnlineAdhan(_ entry: OnlineAdhanEntry) async throws {
        guard !onlineAdhanBusy else { throw AdhanAudioFile.OnlineError.busy }
        onlineAdhanBusy = true
        defer { onlineAdhanBusy = false }
        try await cacheOnlineAdhan(entry)
    }

    func downloadAndUseDohaPair() async throws {
        guard !onlineAdhanBusy else { throw AdhanAudioFile.OnlineError.busy }
        onlineAdhanBusy = true
        defer { onlineAdhanBusy = false }
        try await cacheOnlineAdhan(OnlineAdhanCatalogue.fajr)
        try await cacheOnlineAdhan(OnlineAdhanCatalogue.standard)
        // Apply both at once only after both recordings are verified locally.
        var library = adhanLibrary
        var options = reminderOptions
        library.defaultProfileID = OnlineAdhanCatalogue.standard.profileID
        for prayer in Prayer.allCases where prayer.isObligatory {
            library.overrides.removeValue(forKey: prayer.rawValue)
        }
        library.overrides[Prayer.fajr.rawValue] = AdhanSoundChoice.profile(OnlineAdhanCatalogue.fajr.profileID)
        options.adhanSound = .recording
        options.soundLibrary = library
        reminderOptions = options
        enqueueReminderRefresh()
    }

    func confirmOnlineVariant(_ entry: OnlineAdhanEntry, as variant: OnlineAdhanVariant) {
        guard !onlineAdhanBusy, entry.variant == .unclassified, variant != .unclassified,
              onlineRecordingReady(entry) else { return }
        var library = adhanLibrary
        guard let index = library.profiles.firstIndex(where: { $0.id == entry.profileID }) else { return }
        library.profiles[index].recording?.confirmedVariant = variant
        // Remove assignments that would become incompatible upon reclassification.
        var options = reminderOptions
        let choice = AdhanSoundChoice.profile(entry.profileID)
        if variant == .fajr, library.defaultProfileID == entry.profileID {
            library.defaultProfileID = nil
            if options.adhanSound == .recording { options.adhanSound = .system }
        }
        for prayer in Prayer.allCases where prayer.isObligatory {
            if library.overrides[prayer.rawValue] == choice, !library.profiles[index].supports(prayer) {
                library.overrides[prayer.rawValue] = AdhanSoundChoice.system
            }
        }
        options.soundLibrary = library
        reminderOptions = options
        enqueueReminderRefresh()
    }

    func useOnlineForStandard(_ entry: OnlineAdhanEntry) {
        guard !onlineAdhanBusy, let profile = adhanProfile(entry.profileID),
              profile.ready, profile.variant == .standard else { return }
        var library = adhanLibrary
        var options = reminderOptions
        library.defaultProfileID = profile.id
        for prayer in Prayer.allCases where prayer.isObligatory && prayer != .fajr {
            library.overrides.removeValue(forKey: prayer.rawValue)
        }
        // An existing separate Fajr selection is preserved. With no Fajr
        // selection, adhanChoice(for:) uses the system sound, never standard.
        options.adhanSound = .recording
        options.soundLibrary = library
        reminderOptions = options
        enqueueReminderRefresh()
    }

    func beginAdhanImport(for id: String) -> Bool {
        guard !id.hasPrefix("online."), !importingAdhanProfiles.contains(id), adhanProfile(id) != nil else { return false }
        importingAdhanProfiles.insert(id)
        return true
    }

    func endAdhanImport(for id: String) {
        importingAdhanProfiles.remove(id)
    }

    func installAdhanRecording(_ recording: AdhanRecording, for id: String) {
        var library = adhanLibrary
        guard let index = library.profiles.firstIndex(where: { $0.id == id }) else {
            AdhanAudioFile.remove(recording)
            return
        }
        let old = library.profiles[index].recording
        library.profiles[index].recording = recording
        reminderOptions.soundLibrary = library
        // Old settings remain assigned to this profile, so rescheduling uses
        // the new clip. Remove only its superseded app-owned copy.
        if let old, !library.profiles.contains(where: { $0.recording?.assetID == old.assetID }) {
            AdhanAudioFile.remove(old)
        }
        enqueueReminderRefresh()
    }

    func clearAdhanRecording(for id: String) {
        guard !importingAdhanProfiles.contains(id), !(id.hasPrefix("online.") && onlineAdhanBusy) else { return }
        var library = adhanLibrary
        guard let index = library.profiles.firstIndex(where: { $0.id == id }),
              let old = library.profiles[index].recording else { return }
        library.profiles[index].recording = nil
        var options = reminderOptions
        if library.defaultProfileID == id {
            library.defaultProfileID = nil
            if options.adhanSound == .recording { options.adhanSound = .system }
        }
        // Explicitly fall back to the system sound for removed per-prayer
        // choices, rather than unexpectedly switching to another recording.
        for key in Array(library.overrides.keys) where library.overrides[key] == AdhanSoundChoice.profile(id) {
            library.overrides[key] = AdhanSoundChoice.system
        }
        options.soundLibrary = library
        reminderOptions = options
        if !library.profiles.contains(where: { $0.recording?.assetID == old.assetID }) {
            AdhanAudioFile.remove(old)
        }
        enqueueReminderRefresh()
    }
}

// MARK: - Private audio storage

enum AdhanAudioFile {
    private static let legacyFilename = "rukn-adhan.caf"
    private static let maxBytes = 100 * 1024 * 1024

    private static var soundsFolder: URL? {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Sounds", isDirectory: true)
    }

    private static var archiveFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("RuknAdhan", isDirectory: true)
    }

    private static func validID(_ id: String) -> Bool { UUID(uuidString: id) != nil }

    private static func safeExtension(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 12 && value.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber)
        }
    }

    static func clipFilename(_ recording: AdhanRecording) -> String? {
        if recording.assetID == "legacy" { return legacyFilename }
        guard validID(recording.assetID) else { return nil }
        return "rukn-adhan-" + recording.assetID + ".caf"
    }

    static func clipLocation(_ recording: AdhanRecording) -> URL? {
        guard let filename = clipFilename(recording) else { return nil }
        return soundsFolder?.appendingPathComponent(filename)
    }

    static func fullLocation(_ recording: AdhanRecording) -> URL? {
        guard validID(recording.assetID), let ext = recording.fullExtension, safeExtension(ext) else { return nil }
        return archiveFolder?.appendingPathComponent(recording.assetID, isDirectory: true)
            .appendingPathComponent("recording." + ext)
    }

    static func hasClip(_ recording: AdhanRecording) -> Bool {
        guard let url = clipLocation(recording) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func hasFull(_ recording: AdhanRecording) -> Bool {
        guard let url = fullLocation(recording) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func legacyRecording(originalName: String?) -> AdhanRecording? {
        guard let url = soundsFolder?.appendingPathComponent(legacyFilename),
              let file = try? AVAudioFile(forReading: url) else { return nil }
        let duration = Double(file.length) / file.processingFormat.sampleRate
        guard duration.isFinite, duration > 0, duration < 30 else { return nil }
        return .init(assetID: "legacy", originalName: originalName ?? "Previously imported Adhan",
                     fullExtension: nil, fullDuration: nil, clipDuration: duration)
    }

    enum ImportError: LocalizedError {
        case unavailable, unsupported, empty, tooLarge
        var errorDescription: String? {
            switch self {
            case .unavailable: return "Could not access the app's sound folder."
            case .unsupported: return "Choose a supported mono or stereo audio file."
            case .empty: return "This recording has no playable audio."
            case .tooLarge: return "Choose a recording smaller than 100 MB."
            }
        }
    }

    enum OnlineError: LocalizedError {
        case busy, badResponse, rateLimited
        var errorDescription: String? {
            switch self {
            case .busy: return "Another online Adhan download is in progress."
            case .rateLimited: return "The recording source is temporarily rate-limiting requests. Please try again later."
            case .badResponse: return "The source did not return a valid audio download. Try again later."
            }
        }
    }

    static func download(_ entry: OnlineAdhanEntry) async throws -> AdhanRecording {
        guard let url = entry.url, url.scheme == "https",
              let originalHost = url.host,
              ["archive.org", "cdn.aladhan.com", "upload.wikimedia.org"].contains(originalHost) else { throw OnlineError.badResponse }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 180
        config.urlCache = nil
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let video = originalHost == "upload.wikimedia.org" && url.pathExtension.lowercased() == "mov"
        var request = URLRequest(url: url)
        if originalHost == "upload.wikimedia.org" {
            request.setValue("RuknIISalah/0.7.3 (iOS prayer-reminder app; user-selected CC Adhan recordings)", forHTTPHeaderField: "User-Agent")
        }
        let (temp, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: temp) }
        if (response as? HTTPURLResponse)?.statusCode == 429 { throw OnlineError.rateLimited }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              http.url?.scheme == "https", let host = http.url?.host,
              (originalHost == "archive.org" ? (host == "archive.org" || host.hasSuffix(".archive.org")) : host == originalHost),
              let mime = http.mimeType?.lowercased(),
              mime.hasPrefix("audio/") || (video && mime.hasPrefix("video/")) || mime == "application/octet-stream" else { throw OnlineError.badResponse }
        let fm = FileManager.default
        let size = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0 else { throw ImportError.empty }
        guard size <= maxBytes else { throw ImportError.tooLarge }
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: folder) }
        let file = folder.appendingPathComponent(url.lastPathComponent)
        try fm.moveItem(at: temp, to: file)
        let audio: URL
        if video {
            audio = folder.appendingPathComponent("adhan.m4a")
            try await extractAudio(from: file, to: audio, segment: entry.callSegment)
        } else {
            audio = file
        }
        var recording = try await Task.detached(priority: .userInitiated) {
            try importRecording(from: audio)
        }.value
        recording.sourceID = entry.id
        return recording
    }

    // Wikimedia supplies iOS-compatible QuickTime derivatives with audio.
    // Export the audio only; do not retain the video in the app's library.
    private static func extractAudio(from source: URL, to output: URL, segment: CMTimeRange?) async throws {
        let asset = AVURLAsset(url: source)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard !tracks.isEmpty else { throw ImportError.empty }
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ImportError.unsupported
        }
        exporter.outputURL = output
        exporter.outputFileType = .m4a
        if let segment {
            let duration = try await asset.load(.duration)
            let end = CMTimeMinimum(segment.end, duration)
            guard CMTimeCompare(end, segment.start) > 0 else { throw ImportError.empty }
            exporter.timeRange = CMTimeRange(start: segment.start, end: end)
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            exporter.exportAsynchronously { continuation.resume() }
        }
        guard exporter.status == .completed else {
            if let error = exporter.error { throw error }
            throw ImportError.unsupported
        }
    }

    /// Save the original, unmodified recording for optional foreground playback,
    /// plus a system-compatible alert using its first 29 seconds. Each import
    /// has unique filenames so another region's sound is never overwritten.
    static func importRecording(from url: URL) throws -> AdhanRecording {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > maxBytes {
            throw ImportError.tooLarge
        }
        let ext = url.pathExtension.lowercased()
        guard safeExtension(ext), let base = archiveFolder, let sounds = soundsFolder else {
            throw ImportError.unsupported
        }
        let id = UUID().uuidString
        let folder = base.appendingPathComponent(id, isDirectory: true)
        let full = folder.appendingPathComponent("recording." + ext)
        let clip = sounds.appendingPathComponent("rukn-adhan-" + id + ".caf")
        var completed = false
        defer {
            if !completed {
                try? fm.removeItem(at: folder)
                try? fm.removeItem(at: clip)
            }
        }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try fm.createDirectory(at: sounds, withIntermediateDirectories: true)
        try fm.copyItem(at: url, to: full)
        if let size = try full.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > maxBytes {
            throw ImportError.tooLarge
        }
        let input = try AVAudioFile(forReading: full)
        let format = input.processingFormat
        guard format.sampleRate.isFinite, (8_000...96_000).contains(format.sampleRate),
              (1...2).contains(format.channelCount) else { throw ImportError.unsupported }
        let duration = Double(input.length) / format.sampleRate
        guard duration.isFinite, duration > 0 else { throw ImportError.empty }

        let maxFrames = AVAudioFramePosition(floor(29 * format.sampleRate))
        let frames = min(input.length, maxFrames)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else {
            throw ImportError.empty
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        var remaining = frames
        do {
            let output = try AVAudioFile(forWriting: clip, settings: settings,
                                         commonFormat: format.commonFormat, interleaved: format.isInterleaved)
            while remaining > 0 {
                buffer.frameLength = 0
                try input.read(into: buffer, frameCount: AVAudioFrameCount(min(remaining, 8192)))
                guard buffer.frameLength > 0 else { break }
                try output.write(from: buffer)
                remaining -= AVAudioFramePosition(buffer.frameLength)
            }
        }
        let verified = try AVAudioFile(forReading: clip)
        let clipDuration = Double(verified.length) / verified.processingFormat.sampleRate
        guard clipDuration.isFinite, clipDuration > 0, clipDuration < 30,
              verified.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM else {
            throw ImportError.unsupported
        }
        // Validate that the original recording can also be played manually.
        _ = try AVAudioPlayer(contentsOf: full)
        completed = true
        return .init(assetID: id, originalName: url.lastPathComponent,
                     fullExtension: ext, fullDuration: duration, clipDuration: clipDuration)
    }

    /// Delete only app-owned files, never the external original.
    static func remove(_ recording: AdhanRecording) {
        if let full = fullLocation(recording) {
            try? FileManager.default.removeItem(at: full.deletingLastPathComponent())
        }
        if let clip = clipLocation(recording) {
            try? FileManager.default.removeItem(at: clip)
        }
    }
}
