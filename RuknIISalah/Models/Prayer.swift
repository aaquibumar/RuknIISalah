import Foundation

enum Prayer: String, CaseIterable, Codable, Identifiable {
    case fajr, sunrise, ishraq, chasht, dhuhr, asr, maghrib, isha
    var id: String { rawValue }
    var name: String {
        switch self {
        case .fajr: return "Fajr"
        case .sunrise: return "Sunrise"
        case .ishraq: return "Ishraq"
        case .chasht: return "Chasht"
        case .dhuhr: return "Dhuhr"
        case .asr: return "Asr"
        case .maghrib: return "Maghrib"
        case .isha: return "Isha"
        }
    }
    var arabic: String {
        switch self {
        case .fajr: return "الفجر"
        case .sunrise: return "الشروق"
        case .ishraq: return "الإشراق"
        case .chasht: return "الضحى"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }
    var icon: String {
        switch self {
        case .fajr: return "sun.horizon"
        case .sunrise: return "sunrise"
        case .ishraq: return "sun.horizon"
        case .chasht: return "sun.max"
        case .dhuhr: return "sun.max"
        case .asr: return "sun.min"
        case .maghrib: return "sunset"
        case .isha: return "moon.stars"
        }
    }
    var isVoluntary: Bool { self == .ishraq || self == .chasht }
    var isObligatory: Bool {
        switch self {
        case .fajr, .dhuhr, .asr, .maghrib, .isha: return true
        default: return false
        }
    }
    // Both voluntary prayers can have reminders, but only when opted in.
    var isReminder: Bool { self != .sunrise }
}

enum CalculationMethod: String, CaseIterable, Codable, Identifiable {
    case karachi, muslimWorldLeague, isna, ummAlQura
    var id: String { rawValue }
    var name: String {
        switch self {
        case .karachi: return "Karachi"
        case .muslimWorldLeague: return "Muslim World League"
        case .isna: return "ISNA"
        case .ummAlQura: return "Umm al-Qura"
        }
    }
    var fajrAngle: Double {
        switch self {
        case .karachi, .muslimWorldLeague: return 18
        case .isna: return 15
        case .ummAlQura: return 18.5
        }
    }
    var ishaAngle: Double? {
        switch self {
        case .karachi: return 18
        case .muslimWorldLeague: return 17
        case .isna: return 15
        case .ummAlQura: return nil
        }
    }
}

enum AsrMethod: String, CaseIterable, Codable, Identifiable {
    case hanafi, standard
    var id: String { rawValue }
    var name: String { self == .hanafi ? "Hanafi (2 shadows)" : "Standard (1 shadow)" }
    var factor: Double { self == .hanafi ? 2 : 1 }
}

enum IshraqSeasonMode: String, CaseIterable, Codable, Identifiable {
    case automatic, summer, winter
    var id: String { rawValue }
    var name: String {
        switch self {
        case .automatic: return "Automatic"
        case .summer: return "Summer (9:00 AM)"
        case .winter: return "Winter (10:00 AM)"
        }
    }
}

enum Appearance: String, CaseIterable, Codable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

struct PrayerLocation: Codable, Hashable, Identifiable {
    var name: String
    var latitude: Double
    var longitude: Double
    var timeZoneID: String
    var id: String { "\(name)-\(latitude)-\(longitude)" }
    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
    static let presets: [PrayerLocation] = [
        .init(name: "Hyderabad, India", latitude: 17.385, longitude: 78.4867, timeZoneID: "Asia/Kolkata"),
        .init(name: "Mumbai, India", latitude: 19.076, longitude: 72.8777, timeZoneID: "Asia/Kolkata"),
        .init(name: "Delhi, India", latitude: 28.6139, longitude: 77.2090, timeZoneID: "Asia/Kolkata"),
        .init(name: "Kolkata, India", latitude: 22.5726, longitude: 88.3639, timeZoneID: "Asia/Kolkata"),
        .init(name: "Bengaluru, India", latitude: 12.9716, longitude: 77.5946, timeZoneID: "Asia/Kolkata"),
        .init(name: "Makkah, Saudi Arabia", latitude: 21.4225, longitude: 39.8262, timeZoneID: "Asia/Riyadh"),
        .init(name: "Dubai, UAE", latitude: 25.2048, longitude: 55.2708, timeZoneID: "Asia/Dubai"),
        .init(name: "London, UK", latitude: 51.5072, longitude: -0.1276, timeZoneID: "Europe/London"),
        .init(name: "New York, USA", latitude: 40.7128, longitude: -74.0060, timeZoneID: "America/New_York")
    ]
}

struct PrayerEvent: Identifiable {
    let prayer: Prayer
    let date: Date?
    let endDate: Date?
    var id: Prayer { prayer }

    init(prayer: Prayer, date: Date?, endDate: Date? = nil) {
        self.prayer = prayer
        self.date = date
        self.endDate = endDate
    }
}

struct PrayerDay: Identifiable {
    let day: Date
    let events: [PrayerEvent]
    var id: Date { day }
    var hasUnavailable: Bool { events.contains { $0.date == nil } }
}

struct PrayerPreferences: Codable {
    var location = PrayerLocation.presets[0]
    var method: CalculationMethod = .karachi
    var asrMethod: AsrMethod = .hanafi
    var appearance: Appearance = .system
    var offsets: [String: Int] = [:]
    var enabledPrayers: Set<Prayer> = Set(Prayer.allCases.filter(\.isObligatory))
    var hasConfirmedLocation = false
    var remindersEnabled = false
    // Optional to preserve decoding of all pre-v0.4 saved preferences.
    var ishraqSeasonMode: IshraqSeasonMode? = nil
    var chashtEndBufferMinutes: Int? = nil
}
