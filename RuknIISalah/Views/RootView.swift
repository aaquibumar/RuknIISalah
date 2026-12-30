import Foundation
import SwiftUI

// Rukn II: Salah v0.5 — Salah & Qaza tracker.
// This is a replacement for Views/RootView.swift; no Xcode target changes.

enum RuknTab: Hashable { case home, timetable, qibla, tracker, settings }

@MainActor
struct RootView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var tab: RuknTab = .home
    @StateObject private var tracker = SalahTrackerStore()

    var body: some View {
        let palette = RuknPalette(dark: scheme == .dark)
        TabView(selection: $tab) {
            HomeView(openSettings: { tab = .settings }, openTimetable: { tab = .timetable })
                .tabItem { Label("Today", systemImage: "sun.horizon") }.tag(RuknTab.home)
            TimetableView()
                .tabItem { Label("Timetable", systemImage: "calendar") }.tag(RuknTab.timetable)
            QiblaView()
                .tabItem { Label("Qibla", systemImage: "location.north.line") }.tag(RuknTab.qibla)
            SalahTrackerView(tracker: tracker)
                .tabItem { Label("Tracker", systemImage: "checkmark.circle") }.tag(RuknTab.tracker)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }.tag(RuknTab.settings)
        }
        .tint(palette.accent)
    }
}

// MARK: - Local tracker model

private let trackedPrayers: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

private enum SalahLogStatus: String, Codable, CaseIterable {
    case unrecorded, offered, jamaat, missed, qazaCompleted, notApplicable

    var label: String {
        switch self {
        case .unrecorded: return "Not recorded"
        case .offered: return "Offered"
        case .jamaat: return "In Jamaat"
        case .missed: return "Qaza pending"
        case .qazaCompleted: return "Qaza completed"
        case .notApplicable: return "Not applicable"
        }
    }

    var icon: String {
        switch self {
        case .unrecorded: return "circle.dashed"
        case .offered: return "checkmark.circle"
        case .jamaat: return "person.2.fill"
        case .missed: return "clock"
        case .qazaCompleted: return "checkmark.circle.fill"
        case .notApplicable: return "minus.circle"
        }
    }

    var isOffered: Bool { self == .offered || self == .jamaat }
}

private struct SalahQazaAction: Codable {
    let prayer: String
    // nil refers to manually imported older Qaza, not a dated record.
    let dateKey: String?
}

private struct SalahTrackerData: Codable {
    // Stable local civil dates in ISO yyyy-MM-dd, never reinterpreted on travel.
    var recordedDays: [String: [String: SalahLogStatus]] = [:]
    var oldPending: [String: Int] = [:]
    var oldCompleted: [String: Int] = [:]
    var lastCompletion: SalahQazaAction? = nil
}

private struct SalahDaySummary {
    var offered = 0
    var jamaat = 0
    var pending = 0
    var madeUp = 0
    var notApplicable = 0
    var unrecorded = 0

    var recordedCount: Int { offered + jamaat + pending + madeUp + notApplicable }
    var fulfilled: Int { offered + jamaat + madeUp }
    var offeredOnDate: Int { offered + jamaat }

    mutating func count(_ status: SalahLogStatus) {
        switch status {
        case .offered: offered += 1
        case .jamaat: jamaat += 1
        case .missed: pending += 1
        case .qazaCompleted: madeUp += 1
        case .notApplicable: notApplicable += 1
        case .unrecorded: unrecorded += 1
        }
    }
}

@MainActor
private final class SalahTrackerStore: ObservableObject {
    private let key = "rukn.salahTracker.v1"
    @Published private(set) var data = SalahTrackerData()
    @Published private(set) var storageMessage: String? = nil
    private(set) var canEdit = true

    init() {
        guard let saved = UserDefaults.standard.data(forKey: key) else { return }
        do {
            data = try JSONDecoder().decode(SalahTrackerData.self, from: saved)
        } catch {
            // Do not overwrite an unreadable previous record.
            canEdit = false
            storageMessage = "Your previous tracker data could not be read. It has been retained; editing is disabled."
        }
    }

    func dateKey(_ date: Date, calendar: Calendar) -> String {
        let pieces = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", pieces.year ?? 0, pieces.month ?? 0, pieces.day ?? 0)
    }

    func status(_ prayer: Prayer, on key: String) -> SalahLogStatus {
        data.recordedDays[key]?[prayer.rawValue] ?? .unrecorded
    }

    func setStatus(_ value: SalahLogStatus, for prayer: Prayer, on key: String) {
        guard canEdit, trackedPrayers.contains(prayer) else { return }
        var next = data
        let existing = status(prayer, on: key)
        guard value != existing else { return }

        // Clear any undo action whose source record is being altered.
        if next.lastCompletion?.dateKey == key && next.lastCompletion?.prayer == prayer.rawValue {
            next.lastCompletion = nil
        }
        if value == .unrecorded {
            next.recordedDays[key]?.removeValue(forKey: prayer.rawValue)
            if next.recordedDays[key]?.isEmpty == true { next.recordedDays.removeValue(forKey: key) }
        } else {
            next.recordedDays[key, default: [:]][prayer.rawValue] = value
        }

        if value == .qazaCompleted && existing == .missed {
            next.lastCompletion = .init(prayer: prayer.rawValue, dateKey: key)
        }
        save(next)
    }

    func summary(for keys: [String]) -> SalahDaySummary {
        var result = SalahDaySummary()
        for key in keys {
            for prayer in trackedPrayers {
                result.count(status(prayer, on: key))
            }
        }
        return result
    }

    func totalLoggedPending(_ prayer: Prayer) -> Int {
        data.recordedDays.values.reduce(0) { result, day in
            result + (day[prayer.rawValue] == .missed ? 1 : 0)
        }
    }

    func totalLoggedMadeUp(_ prayer: Prayer) -> Int {
        data.recordedDays.values.reduce(0) { result, day in
            result + (day[prayer.rawValue] == .qazaCompleted ? 1 : 0)
        }
    }

    func oldPending(_ prayer: Prayer) -> Int { data.oldPending[prayer.rawValue] ?? 0 }
    func oldCompleted(_ prayer: Prayer) -> Int { data.oldCompleted[prayer.rawValue] ?? 0 }

    func pending(_ prayer: Prayer) -> Int { totalLoggedPending(prayer) + oldPending(prayer) }
    func completed(_ prayer: Prayer) -> Int { totalLoggedMadeUp(prayer) + oldCompleted(prayer) }

    var totalPending: Int { trackedPrayers.reduce(0) { $0 + pending($1) } }
    var totalCompleted: Int { trackedPrayers.reduce(0) { $0 + completed($1) } }

    // Edit explicitly imported historical debt without creating artificial daily records.
    @discardableResult
    func setOlderBalance(_ balance: Int, prayer: Prayer) -> Bool {
        guard canEdit, trackedPrayers.contains(prayer), (0...100_000).contains(balance) else { return false }
        var next = data
        next.oldPending[prayer.rawValue] = balance
        if next.lastCompletion?.prayer == prayer.rawValue && next.lastCompletion?.dateKey == nil {
            next.lastCompletion = nil
        }
        return save(next)
    }

    // When both sources have pending Qaza, the user can choose which
    // balance to reduce. A logged completion uses the earliest dated record.
    func completeOne(_ prayer: Prayer, olderOnly: Bool = false) {
        guard canEdit, pending(prayer) > 0 else { return }
        let oldest = data.recordedDays.keys.sorted().first {
            data.recordedDays[$0]?[prayer.rawValue] == .missed
        }
        if !olderOnly, let oldest {
            setStatus(.qazaCompleted, for: prayer, on: oldest)
            return
        }

        var next = data
        guard (next.oldPending[prayer.rawValue] ?? 0) > 0 else { return }
        next.oldPending[prayer.rawValue, default: 0] -= 1
        next.oldCompleted[prayer.rawValue, default: 0] += 1
        next.lastCompletion = .init(prayer: prayer.rawValue, dateKey: nil)
        save(next)
    }

    var canUndoCompletion: Bool { data.lastCompletion != nil && canEdit }

    func undoCompletion() {
        guard canEdit, let action = data.lastCompletion else { return }
        var next = data
        if let dayKey = action.dateKey {
            guard next.recordedDays[dayKey]?[action.prayer] == .qazaCompleted else { return }
            next.recordedDays[dayKey]?[action.prayer] = .missed
        } else {
            guard (next.oldCompleted[action.prayer] ?? 0) > 0 else { return }
            next.oldCompleted[action.prayer, default: 0] -= 1
            next.oldPending[action.prayer, default: 0] += 1
        }
        next.lastCompletion = nil
        save(next)
    }

    @discardableResult
    private func save(_ next: SalahTrackerData) -> Bool {
        guard canEdit else { return false }
        do {
            let encoded = try JSONEncoder().encode(next)
            UserDefaults.standard.set(encoded, forKey: key)
            data = next
            storageMessage = nil
            return true
        } catch {
            storageMessage = "The tracker could not save that change. Please try again."
            return false
        }
    }
}

// MARK: - Tracker screen

private enum SalahTrackerPage: String, CaseIterable, Identifiable {
    case daily = "Daily"
    case history = "History"
    case qaza = "Qaza"
    var id: String { rawValue }
}

@MainActor
private struct SalahTrackerView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var tracker: SalahTrackerStore
    @State private var page: SalahTrackerPage = .daily
    @State private var selectedDate = Date()
    @State private var historyLength = 7
    @State private var editingOlderPrayer: Prayer?

    private var p: RuknPalette { .init(dark: scheme == .dark) }
    private var cal: Calendar { store.calendar }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Salah tracker")
                            .font(.largeTitle.weight(.semibold))
                            .foregroundStyle(p.ink)
                        Text("Your private prayer journal")
                            .font(.subheadline)
                            .foregroundStyle(p.muted)
                    }
                    Spacer(minLength: 6)
                    RuknLogo(color: p.accent).frame(width: 37)
                }

                Picker("Tracker section", selection: $page) {
                    ForEach(SalahTrackerPage.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                if let message = tracker.storageMessage {
                    Label(message, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(p.muted)
                        .padding(12)
                        .background(p.surface, in: RoundedRectangle(cornerRadius: 12))
                }

                switch page {
                case .daily: dailyPage
                case .history: historyPage
                case .qaza: qazaPage
                }

                DedicationFooter()
            }
            .padding(18)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(p.background.ignoresSafeArea())
        .tint(p.accent)
        .sheet(item: $editingOlderPrayer) { prayer in
            OlderQazaEditor(tracker: tracker, prayer: prayer)
                .tint(p.accent)
                .preferredColorScheme(scheme)
        }
    }

    private var chosenDay: Date {
        min(cal.startOfDay(for: selectedDate), cal.startOfDay(for: Date()))
    }

    private func dayKey(_ date: Date) -> String {
        tracker.dateKey(date, calendar: cal)
    }

    private var dailyPage: some View {
        // A timeline refreshes the "upcoming" restriction while this tab is open.
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let today = cal.startOfDay(for: context.date)
            let day = min(chosenDay, today)
            let key = dayKey(day)
            let summary = tracker.summary(for: [key])
            let isToday = cal.isDate(day, inSameDayAs: context.date)
            let schedule = store.calculator.schedule(for: day)

            VStack(alignment: .leading, spacing: 13) {
                dateControls(day: day, today: today)

                SectionCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Offered")
                                .font(.headline)
                                .foregroundStyle(p.ink)
                            Spacer()
                            Text("\(summary.offeredOnDate)/5")
                                .font(.system(.title2, design: .rounded, weight: .semibold))
                                .foregroundStyle(p.ink)
                                .monospacedDigit()
                        }
                        HStack(spacing: 5) {
                            ForEach(trackedPrayers) { prayer in
                                let status = tracker.status(prayer, on: key)
                                Capsule()
                                    .fill(status.isOffered ? p.accent : p.line)
                                    .frame(height: 6)
                                    .accessibilityHidden(true)
                            }
                        }
                        HStack {
                            Text("\(summary.jamaat) Jamaat")
                            Spacer(minLength: 2)
                            Text("\(summary.pending) Qaza pending")
                            Spacer(minLength: 2)
                            Text("\(summary.unrecorded) unrecorded")
                        }
                        .font(.caption)
                        .foregroundStyle(p.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }
                }

                SectionCard {
                    ForEach(trackedPrayers) { prayer in
                        let status = tracker.status(prayer, on: key)
                        let time = schedule.events.first { $0.prayer == prayer }?.date
                        // Past dates are editable. Today's future prayer is not.
                        let upcoming = isToday && store.preferences.hasConfirmedLocation
                            && (time.map { $0 > context.date } ?? false)
                        dailyRow(prayer, time: time, status: status, key: key, upcoming: upcoming)
                        if prayer != trackedPrayers.last { Divider().overlay(p.line) }
                    }
                }
                Text("Tap a status to record a prayer. Only prayers you mark as missed become Qaza; unrecorded prayers are never counted as missed.")
                    .font(.caption)
                    .foregroundStyle(p.muted)
            }
        }
    }

    private func dateControls(day: Date, today: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Button {
                    selectedDate = cal.date(byAdding: .day, value: -1, to: day) ?? day
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 40, height: 40)
                        .background(p.surface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous day")

                VStack(spacing: 3) {
                    Text(store.format(day, pattern: "EEEE, d MMM"))
                        .font(.headline)
                        .foregroundStyle(p.ink)
                    Text(store.hijriDate(day))
                        .font(.caption)
                        .foregroundStyle(p.muted)
                }
                .frame(maxWidth: .infinity)

                Button {
                    selectedDate = min(cal.date(byAdding: .day, value: 1, to: day) ?? day, today)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 40, height: 40)
                        .background(p.surface, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(day >= today)
                .opacity(day >= today ? 0.4 : 1)
                .accessibilityLabel("Next day")
            }
            HStack(spacing: 8) {
                DatePicker(
                    "Choose date",
                    selection: $selectedDate,
                    in: (cal.date(byAdding: .year, value: -100, to: today) ?? today)...Date(),
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.calendar, cal)
                .environment(\.timeZone, store.preferences.location.timeZone)

                Spacer()
                Button("Today") { selectedDate = Date() }
                    .font(.subheadline.weight(.semibold))
                    .disabled(cal.isDate(day, inSameDayAs: today))
            }
        }
        .foregroundStyle(p.accent)
    }

    private func dailyRow(_ prayer: Prayer, time: Date?, status: SalahLogStatus,
                          key: String, upcoming: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: prayer.icon)
                .font(.system(size: 19))
                .foregroundStyle(p.accent)
                .frame(width: 36, height: 36)
                .background(p.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(prayer.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(p.ink)
                Text(store.format(time))
                    .font(.caption)
                    .foregroundStyle(p.muted)
                    .monospacedDigit()
            }
            Spacer(minLength: 5)

            if upcoming && status == .unrecorded {
                Text("Upcoming")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(p.muted)
                    .padding(.vertical, 8)
            } else {
                Menu {
                    Button {
                        tracker.setStatus(.offered, for: prayer, on: key)
                    } label: { Label("Offered", systemImage: "checkmark.circle") }
                    Button {
                        tracker.setStatus(.jamaat, for: prayer, on: key)
                    } label: { Label("In Jamaat", systemImage: "person.2.fill") }
                    Button {
                        tracker.setStatus(.missed, for: prayer, on: key)
                    } label: { Label("Missed — Qaza pending", systemImage: "clock") }
                    if status == .missed || status == .qazaCompleted {
                        Button {
                            tracker.setStatus(.qazaCompleted, for: prayer, on: key)
                        } label: { Label("Qaza completed", systemImage: "checkmark.circle.fill") }
                    }
                    Button {
                        tracker.setStatus(.notApplicable, for: prayer, on: key)
                    } label: { Label("Not applicable", systemImage: "minus.circle") }
                    if status != .unrecorded {
                        Button(role: .destructive) {
                            tracker.setStatus(.unrecorded, for: prayer, on: key)
                        } label: { Label("Clear record", systemImage: "arrow.uturn.backward") }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: status.icon)
                            .accessibilityHidden(true)
                        Text(status.label)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8, weight: .medium))
                            .accessibilityHidden(true)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(status == .unrecorded ? p.muted : p.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 10)
                    .background(p.accent.opacity(status == .unrecorded ? 0.045 : 0.10), in: RoundedRectangle(cornerRadius: 10))
                }
                .disabled(!tracker.canEdit)
                .accessibilityLabel("Record " + prayer.name)
                .accessibilityValue(status.label)
            }
        }
        .padding(.vertical, 9)
    }

    private var historyDays: [Date] {
        let today = cal.startOfDay(for: Date())
        return (0..<historyLength).compactMap {
            cal.date(byAdding: .day, value: -$0, to: today)
        }
    }

    private var historyPage: some View {
        let dates = historyDays
        let totals = tracker.summary(for: dates.map(dayKey))

        return VStack(alignment: .leading, spacing: 13) {
            Picker("History period", selection: $historyLength) {
                Text("Last 7 days").tag(7)
                Text("Last 30 days").tag(30)
            }.pickerStyle(.segmented)

            SectionCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Prayer history").font(.headline).foregroundStyle(p.ink)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        historyMetric("Offered", value: totals.offeredOnDate, icon: "checkmark.circle")
                        historyMetric("In Jamaat", value: totals.jamaat, icon: "person.2.fill")
                        historyMetric("Qaza pending", value: totals.pending, icon: "clock")
                        historyMetric("Qaza completed", value: totals.madeUp, icon: "checkmark.circle.fill")
                    }
                    Text("\(totals.unrecorded) not recorded · \(totals.notApplicable) not applicable")
                        .font(.caption)
                        .foregroundStyle(p.muted)
                }
            }

            SectionCard {
                ForEach(dates, id: \.self) { day in
                    let summary = tracker.summary(for: [dayKey(day)])
                    Button {
                        selectedDate = day
                        page = .daily
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.format(day, pattern: "EEE, d MMM"))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(p.ink)
                                    Text(store.hijriDate(day))
                                        .font(.caption2)
                                        .foregroundStyle(p.muted)
                                }
                                Spacer()
                                Text("\(summary.recordedCount)/5 recorded")
                                    .font(.caption)
                                    .foregroundStyle(p.muted)
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(p.accent)
                            }
                            HStack(spacing: 5) {
                                ForEach(trackedPrayers) { prayer in
                                    let status = tracker.status(prayer, on: dayKey(day))
                                    HStack(spacing: 3) {
                                        Image(systemName: status.icon)
                                            .font(.caption2)
                                        Text(String(prayer.name.prefix(1)))
                                            .font(.caption2.weight(.medium))
                                    }
                                    .foregroundStyle(status == .unrecorded ? p.muted : p.accent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .background(p.accent.opacity(status == .unrecorded ? 0.035 : 0.10), in: RoundedRectangle(cornerRadius: 6))
                                    .accessibilityLabel(prayer.name + ": " + status.label)
                                }
                            }
                        }
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    if day != dates.last { Divider().overlay(p.line) }
                }
            }
        }
    }

    private func historyMetric(_ label: String, value: Int, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(p.accent)
                .accessibilityHidden(true)
            Text("\(value)")
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(p.ink)
            Text(label)
                .font(.caption)
                .foregroundStyle(p.muted)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.accent.opacity(0.045), in: RoundedRectangle(cornerRadius: 11))
    }

    private var qazaPage: some View {
        VStack(alignment: .leading, spacing: 13) {
            SectionCard {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Qaza remaining").font(.subheadline.weight(.semibold)).foregroundStyle(p.muted)
                    Text("\(tracker.totalPending)")
                        .font(.system(size: 43, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(p.ink)
                    Text("\(tracker.totalCompleted) made up")
                        .font(.subheadline)
                        .foregroundStyle(p.accent)
                    if tracker.canUndoCompletion {
                        Button {
                            tracker.undoCompletion()
                        } label: {
                            Label("Undo last completion", systemImage: "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.top, 4)
                    }
                }
            }

            SectionCard {
                ForEach(trackedPrayers) { prayer in
                    qazaRow(prayer)
                    if prayer != trackedPrayers.last { Divider().overlay(p.line) }
                }
            }

            Text("Qaza balance includes dated prayers you explicitly marked missed, plus any older balance you enter. Logged completions go to the oldest outstanding date. Mark a completion only after offering the prayer.")
                .font(.caption)
                .foregroundStyle(p.muted)
        }
    }

    private func qazaRow(_ prayer: Prayer) -> some View {
        let pending = tracker.pending(prayer)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(prayer.name).font(.headline).foregroundStyle(p.ink)
                    Text("\(tracker.totalLoggedPending(prayer)) logged · \(tracker.oldPending(prayer)) older")
                        .font(.caption)
                        .foregroundStyle(p.muted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(pending)")
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(p.ink)
                    Text("Remaining")
                        .font(.caption2)
                        .foregroundStyle(p.muted)
                }
            }
            HStack(spacing: 9) {
                Button {
                    editingOlderPrayer = prayer
                } label: {
                    Label("Older balance", systemImage: "pencil")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .disabled(!tracker.canEdit)

                Spacer(minLength: 2)

                if tracker.totalLoggedPending(prayer) > 0 && tracker.oldPending(prayer) > 0 {
                    Menu {
                        Button("Complete oldest logged prayer") { tracker.completeOne(prayer) }
                        Button("Complete one from older balance") { tracker.completeOne(prayer, olderOnly: true) }
                    } label: {
                        completionLabel
                    }
                    .disabled(!tracker.canEdit)
                } else {
                    Button {
                        tracker.completeOne(prayer)
                    } label: {
                        completionLabel
                    }
                    .buttonStyle(.plain)
                    .disabled(pending == 0 || !tracker.canEdit)
                    .opacity(pending == 0 ? 0.45 : 1)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private var completionLabel: some View {
        Label("Mark complete", systemImage: "checkmark")
            .font(.caption.weight(.semibold))
            .foregroundStyle(scheme == .dark ? RuknPalette.navy : Color.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(p.accent, in: RoundedRectangle(cornerRadius: 9))
    }
}

@MainActor
private struct OlderQazaEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var tracker: SalahTrackerStore
    let prayer: Prayer
    @State private var balance = ""

    private var p: RuknPalette { .init(dark: scheme == .dark) }

    private var parsed: Int? {
        guard let value = Int(balance), (0...100_000).contains(value) else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Older outstanding prayers", text: $balance)
                        .keyboardType(.numberPad)
                    LabeledContent("Already logged as missed", value: "\(tracker.totalLoggedPending(prayer))")
                    LabeledContent("Older prayers made up", value: "\(tracker.oldCompleted(prayer))")
                } header: {
                    Text(prayer.name + " Qaza")
                } footer: {
                    Text("Enter only the number of older outstanding prayers not already recorded in your daily journal. This updates the pending older balance rather than adding it a second time.")
                }
            }
            .navigationTitle("Older Qaza")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(p.background.ignoresSafeArea())
            .onAppear { balance = String(tracker.oldPending(prayer)) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let value = parsed, tracker.setOlderBalance(value, prayer: prayer) {
                            dismiss()
                        }
                    }
                    .disabled(parsed == nil || !tracker.canEdit)
                }
            }
        }
    }
}
