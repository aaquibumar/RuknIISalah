import SwiftUI
import UIKit
import ActivityKit
import AVFoundation
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: PrayerStore
    @EnvironmentObject private var location: LocationService
    @EnvironmentObject private var liveActivity: PrayerLiveActivityController
    @Environment(\.colorScheme) private var scheme
    @State private var showCityPicker = false
    private var p: RuknPalette { .init(dark: scheme == .dark) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Selected", value: store.preferences.location.name)
                    Toggle("Automatic location", isOn: Binding(
                        get: { location.automaticEnabled },
                        set: { enabled in
                            if enabled { refreshLocation() }
                            else { location.useFixedLocation() }
                        }
                    ))
                    if location.automaticEnabled {
                        Button(action: refreshLocation) {
                            Label("Refresh GPS location", systemImage: "location")
                        }.disabled(location.locating)
                    }
                    Button { showCityPicker = true } label: {
                        Label("Search city, PIN code or landmark", systemImage: "magnifyingglass")
                    }
                    if location.locating { ProgressView("Finding your location…") }
                    else if !location.status.isEmpty {
                        Text(location.status).font(.caption).foregroundStyle(.secondary)
                    }
                    if !store.preferences.hasConfirmedLocation {
                        Text("Prayer times use a sample city until you choose a place or allow GPS.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Time zone: \(store.preferences.location.timeZoneID)")
                        .font(.caption).foregroundStyle(.secondary)
                } header: {
                    Text("Location")
                } footer: {
                    Text("Automatic location updates while the app is open. City names and place search use Apple location services and may need internet access. Your saved prayer times work offline.")
                }.listRowBackground(p.surface)
                Section {
                    Picker("Calculation method", selection: $store.preferences.method) {
                        ForEach(CalculationMethod.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Asr method", selection: $store.preferences.asrMethod) {
                        ForEach(AsrMethod.allCases) { Text($0.name).tag($0) }
                    }
                    NavigationLink("Prayer time adjustments") {
                        adjustments
                    }
                } header: { Text("Prayer calculation") } footer: {
                    Text("Times are calculated offline. Verify against your local mosque, especially at high latitudes.")
                }.listRowBackground(p.surface)
                Section {
                    Picker("Ishraq season", selection: Binding(
                        get: { store.preferences.ishraqSeasonMode ?? .automatic },
                        set: { store.preferences.ishraqSeasonMode = $0 }
                    )) {
                        ForEach(IshraqSeasonMode.allCases) { mode in
                            Text(mode.name).tag(mode)
                        }
                    }
                    LabeledContent("Today’s Ishraq cutoff", value: store.calculator.ishraqCutoffHour(for: Date()) == 9 ? "9:00 AM" : "10:00 AM")
                    Stepper(value: Binding(
                        get: { store.preferences.chashtEndBufferMinutes ?? 0 },
                        set: { store.preferences.chashtEndBufferMinutes = $0 }
                    ), in: 0...30, step: 1) {
                        LabeledContent("Chasht end buffer", value: "\(store.preferences.chashtEndBufferMinutes ?? 0) min")
                    }
                } header: {
                    Text("Ishraq & Chasht")
                } footer: {
                    Text("Ishraq begins 20 minutes after sunrise. Automatic summer uses April–October in the north and October–April in the south; choose Summer or Winter to override. Chasht ends before Dhuhr; set a buffer according to your local mosque’s zawal guidance. Hijri dates remain visible in the app.")
                }.listRowBackground(p.surface)
                Section {
                    Toggle("Prayer reminders", isOn: Binding(
                        get: { store.preferences.remindersEnabled },
                        set: { value in Task { await store.setReminders(value) } }
                    )).disabled(!store.preferences.hasConfirmedLocation)
                    NavigationLink {
                        PrayerReminderSettingsView()
                    } label: {
                        Label("Adhan, Jamaat & Iqamah", systemImage: "bell.badge")
                    }
                    if store.scheduling { ProgressView("Updating reminders…") }
                    else { Text(store.reminderStatus).font(.caption).foregroundStyle(.secondary) }
                } header: { Text("Notifications") } footer: {
                    Text(store.preferences.hasConfirmedLocation ? "Configure each prayer separately. Open the app regularly to renew scheduled alerts." : "Confirm your prayer location first.")
                }.listRowBackground(p.surface)
                Section {
                    Toggle("Dynamic Island countdown", isOn: Binding(
                        get: { liveActivity.enabled },
                        set: { enabled in
                            liveActivity.setEnabled(enabled)
                            Task { await liveActivity.sync(store: store) }
                        }
                    ))
                    if liveActivity.enabled {
                        Button("Stop Live Activity") {
                            liveActivity.setEnabled(false)
                            Task { await liveActivity.stop() }
                        }
                    }
                    if !liveActivity.status.isEmpty {
                        Text(liveActivity.status).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Live Activity")
                } footer: {
                    Text("The countdown appears on supported iPhones when you leave the app. It may remain if you force-quit, because iOS controls Live Activities. Tap Stop here or in the expanded Live Activity to dismiss it.")
                }.listRowBackground(p.surface)
                Section("Appearance") {
                    Picker("Theme", selection: $store.preferences.appearance) {
                        ForEach(Appearance.allCases) { Text($0.name).tag($0) }
                    }
                }.listRowBackground(p.surface)
                Section("About") {
                    VStack(spacing: 8) {
                        RuknLogo(color: p.accent).frame(width: 70)
                        Text("RUKN Ⅱ : SALAH").font(.title2.weight(.medium)).foregroundStyle(p.ink)
                        Text("الركن الثاني — الصلاة").font(.title3).foregroundStyle(p.accent)
                        Text("The Second Pillar of Islam").font(.subheadline).foregroundStyle(p.muted)
                        DedicationFooter()
                        Text("Free · No ads · No account").font(.caption).foregroundStyle(p.muted)
                    }.frame(maxWidth: .infinity).padding(.vertical, 16)
                }.listRowBackground(p.surface)
            }
            .scrollContentBackground(.hidden)
            .background(p.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .tint(p.accent)
            .sheet(isPresented: $showCityPicker) {
                LocationSearchView()
                    .tint(p.accent)
            }
        }
    }

    private func refreshLocation() {
        location.useAutomaticLocation(saved: store.preferences.location, confirmed: store.preferences.hasConfirmedLocation)
    }

    private var adjustments: some View {
        Form {
            Section {
                ForEach(Prayer.allCases.filter { !$0.isVoluntary }) { prayer in
                    Stepper(value: Binding(
                        get: { store.preferences.offsets[prayer.rawValue] ?? 0 },
                        set: { store.preferences.offsets[prayer.rawValue] = $0 }
                    ), in: -30...30) {
                        HStack {
                            Text(prayer.name)
                            Spacer()
                            Text(String(format: "%+d min", store.preferences.offsets[prayer.rawValue] ?? 0))
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                Button("Reset adjustments") { store.preferences.offsets = [:] }
            } footer: { Text("Adjust each calculated time by up to 30 minutes to match your local timetable.") }
        }.navigationTitle("Adjustments")
    }
}

struct LocationSearchView: View {
    @EnvironmentObject private var store: PrayerStore
    @EnvironmentObject private var location: LocationService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @StateObject private var search = PlaceSearchService()
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var p: RuknPalette { .init(dark: scheme == .dark) }

    private func choose(_ place: PrayerLocation) {
        location.useFixedLocation()
        store.choose(location: place)
        dismiss()
    }

    private func submit() {
        searchFocused = false
        Task {
            await search.search(query, near: store.preferences.hasConfirmedLocation ? store.preferences.location : nil)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        location.useAutomaticLocation(saved: store.preferences.location, confirmed: store.preferences.hasConfirmedLocation)
                        dismiss()
                    } label: {
                        Label("Use my iPhone’s location", systemImage: "location.fill")
                    }
                    if store.preferences.hasConfirmedLocation {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Selected location").font(.caption).foregroundStyle(.secondary)
                                Text(store.preferences.location.name).foregroundStyle(p.ink)
                            }
                            Spacer()
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(p.accent)
                        }
                    }
                }
                Section("Find a place") {
                    HStack {
                        TextField("City, PIN code, landmark", text: $query)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.search)
                            .focused($searchFocused)
                            .onSubmit { submit() }
                            .onChange(of: query) { _ in search.clear() }
                        Button(action: submit) {
                            Image(systemName: "magnifyingglass").frame(width: 35, height: 35)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(p.accent)
                        .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || search.searching)
                        .accessibilityLabel("Search places")
                    }
                    if search.searching { ProgressView("Looking up places…") }
                    if !search.message.isEmpty {
                        Text(search.message).font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(search.results) { place in
                        Button {
                            Task {
                                if let found = await search.resolve(place) {
                                    choose(found)
                                }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(place.title).foregroundStyle(p.ink)
                                if !place.details.isEmpty && place.details != place.title {
                                    Text(place.details).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(search.searching)
                    }
                }
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section("Offline cities") {
                        ForEach(PrayerLocation.presets) { preset in
                            Button { choose(preset) } label: {
                                Text(preset.name).foregroundStyle(p.ink)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(p.background.ignoresSafeArea())
            .navigationTitle("Choose location")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onDisappear { search.cancel() }
        }
    }
}

// MARK: - v0.7 Reminder settings

private struct PrayerReminderSettingsView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme

    private var p: RuknPalette { .init(dark: scheme == .dark) }

    var body: some View {
        Form {
            Section {
                Toggle("Prayer reminders", isOn: Binding(
                    get: { store.preferences.remindersEnabled },
                    set: { value in Task { await store.setReminders(value) } }
                )).disabled(!store.preferences.hasConfirmedLocation)
                if store.scheduling {
                    ProgressView("Updating reminders…")
                } else {
                    Text(store.reminderStatus).font(.caption).foregroundStyle(.secondary)
                }
                if store.preferences.remindersEnabled, let next = store.nextConfiguredReminder {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Next configured alert").font(.caption).foregroundStyle(p.muted)
                        Text(next.title).font(.headline).foregroundStyle(p.ink)
                        Text(store.format(next.date, pattern: "EEE, d MMM · h:mm a"))
                            .font(.subheadline).foregroundStyle(p.accent)
                    }
                }
            } header: { Text("Schedule") } footer: {
                Text("Reminders work offline after scheduling. iOS controls delivery, silent mode and Focus. Open the app regularly to extend the rolling schedule.")
            }.listRowBackground(p.surface)

            Section {
                ForEach(Prayer.allCases.filter(\.isObligatory)) { prayer in
                    Toggle(prayer.name, isOn: adhanBinding(prayer))
                }
            } header: { Text("Adhan at prayer start") } footer: {
                Text("Adhan alerts use the calculated prayer start time for your selected location. They do not change your prayer times.")
            }.listRowBackground(p.surface)

            Section {
                NavigationLink {
                    AdhanLibraryView()
                } label: {
                    HStack {
                        Label("Adhan Sound Library", systemImage: "waveform")
                        Spacer(minLength: 6)
                        Text(store.adhanChoiceTitle(store.reminderOptions.defaultAdhanChoice))
                            .font(.caption).foregroundStyle(p.muted).multilineTextAlignment(.trailing)
                    }
                }
            } header: { Text("Adhan sound") } footer: {
                Text("Select a recording for all prayers or choose an individual sound for Fajr and each other Farz prayer.")
            }.listRowBackground(p.surface)

            Section {
                ForEach(Prayer.allCases.filter(\.isObligatory)) { prayer in
                    NavigationLink {
                        CongregationSettingsView(prayer: prayer)
                    } label: {
                        HStack {
                            Label(prayer.name, systemImage: prayer.icon)
                                .foregroundStyle(p.ink)
                            Spacer(minLength: 8)
                            Text(congregationSummary(prayer))
                                .font(.caption)
                                .foregroundStyle(p.muted)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                Toggle("Silent Jamaat & Iqamah alerts", isOn: $store.reminderOptions.quietCongregation)
            } header: { Text("Jamaat & Iqamah") } footer: {
                Text("Enter your own mosque's congregation time or an offset from Adhan. Iqamah can also be set relative to Jamaat. Both are off by default; simultaneous alerts for the same prayer are combined.")
            }.listRowBackground(p.surface)

            Section {
                ForEach(Prayer.allCases.filter(\.isVoluntary)) { prayer in
                    Toggle(prayer.name, isOn: adhanBinding(prayer))
                }
            } header: { Text("Optional Nafl reminders") } footer: {
                Text("Ishraq and Chasht reminders still use their calculated window start and the standard notification sound.")
            }.listRowBackground(p.surface)

            Section {
                Button("Refresh reminders") { Task { await store.refreshReminders(requestPermission: true) } }
                    .disabled(!store.preferences.remindersEnabled || store.scheduling)
                Button("Open iOS notification settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }.listRowBackground(p.surface)
        }
        .scrollContentBackground(.hidden)
        .background(p.background.ignoresSafeArea())
        .navigationTitle("Prayer reminders")
        .navigationBarTitleDisplayMode(.inline)
        .tint(p.accent)
    }

    private func adhanBinding(_ prayer: Prayer) -> Binding<Bool> {
        Binding(get: { store.preferences.enabledPrayers.contains(prayer) }, set: { enabled in
            if enabled { store.preferences.enabledPrayers.insert(prayer) }
            else { store.preferences.enabledPrayers.remove(prayer) }
        })
    }

    private func congregationSummary(_ prayer: Prayer) -> String {
        let rule = store.rule(for: prayer)
        switch (rule.jamaat.enabled, rule.iqamah.enabled) {
        case (true, true): return "Jamaat + Iqamah"
        case (true, false): return "Jamaat"
        case (false, true): return "Iqamah"
        case (false, false): return "Off"
        }
    }

}

private struct CongregationSettingsView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme

    let prayer: Prayer
    private var p: RuknPalette { .init(dark: scheme == .dark) }

    private func binding(_ path: WritableKeyPath<CongregationRule, CongregationTiming>) -> Binding<CongregationTiming> {
        Binding(get: { store.rule(for: prayer)[keyPath: path] }, set: { timing in
            var current = store.rule(for: prayer)
            current[keyPath: path] = timing
            store.setRule(current, for: prayer)
        })
    }

    var body: some View {
        let day = store.calculator.schedule(for: Date())
        let times = store.congregation(for: prayer, day: day)
        let rule = store.rule(for: prayer)

        Form {
            Section {
                LabeledContent("Calculated Adhan", value: display(times.start, day: day.day))
                LabeledContent("Jamaat time", value: display(times.jamaat, day: day.day))
                LabeledContent("Iqamah time", value: display(times.iqamah, day: day.day))
                if let end = times.end {
                    LabeledContent("Schedule boundary", value: display(end, day: day.day))
                }
            } header: { Text("Today's preview") } footer: {
                Text("Times are in \(store.preferences.location.name). This is a preview of your chosen schedule, not mosque-provided timings. Invalid custom times outside the calculated window are not scheduled.")
            }.listRowBackground(p.surface)

            Section {
                CongregationTimingEditor(timing: binding(\.jamaat), isIqamah: false,
                                         preview: times.jamaat)
                if rule.jamaat.enabled, let issue = times.jamaatIssue {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: { Text("Jamaat") } footer: {
                Text("Set the actual local congregation time. You can set this time even with its separate alert off, so Iqamah can use it as a reference.")
            }.listRowBackground(p.surface)

            Section {
                CongregationTimingEditor(timing: binding(\.iqamah), isIqamah: true,
                                         preview: times.iqamah)
                if rule.iqamah.enabled, let issue = times.iqamahIssue {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: { Text("Iqamah") } footer: {
                Text("Use 0 minutes before Jamaat to match its time. When both alerts coincide, they are delivered as a single notification. If your mosque uses a different Friday or seasonal time, adjust the fixed time accordingly.")
            }.listRowBackground(p.surface)
        }
        .scrollContentBackground(.hidden)
        .background(p.background.ignoresSafeArea())
        .navigationTitle(prayer.name + " reminders")
        .navigationBarTitleDisplayMode(.inline)
        .tint(p.accent)
    }

    private func display(_ date: Date?, day: Date) -> String {
        guard let date else { return "Unavailable" }
        return store.format(date) + (store.calendar.isDate(date, inSameDayAs: day)
                                     ? "" : " (" + store.format(date, pattern: "EEE") + ")")
    }
}

private struct CongregationTimingEditor: View {
    @EnvironmentObject private var store: PrayerStore
    @Binding var timing: CongregationTiming
    let isIqamah: Bool
    let preview: Date?

    var body: some View {
        Toggle(isIqamah ? "Iqamah reminder" : "Jamaat reminder", isOn: $timing.enabled)
        Picker("Timing", selection: Binding(
            get: { timing.mode },
            set: { mode in
                var edited = timing
                if mode == .fixedClock, let preview {
                    edited.clockMinute = store.calendar.component(.hour, from: preview) * 60
                        + store.calendar.component(.minute, from: preview)
                }
                if mode == .beforeJamaat { edited.minutes = 0 }
                else if mode == .afterAdhan { edited.minutes = min(240, max(0, edited.minutes)) }
                edited.mode = mode
                timing = edited
            }
        )) {
            Text(CongregationTimingMode.afterAdhan.title).tag(CongregationTimingMode.afterAdhan)
            Text(CongregationTimingMode.fixedClock.title).tag(CongregationTimingMode.fixedClock)
            if isIqamah {
                Text(CongregationTimingMode.beforeJamaat.title).tag(CongregationTimingMode.beforeJamaat)
            }
        }
        if timing.mode == .fixedClock {
            DatePicker("Mosque time", selection: clockBinding, displayedComponents: [.hourAndMinute])
                .environment(\.timeZone, store.preferences.location.timeZone)
                .environment(\.calendar, store.calendar)
        } else {
            Stepper(value: $timing.minutes,
                    in: 0...(timing.mode == .beforeJamaat ? 120 : 240), step: 1) {
                LabeledContent(timing.mode == .beforeJamaat ? "Before Jamaat" : "After Adhan",
                               value: "\(timing.minutes) min")
            }
        }
    }

    private var clockBinding: Binding<Date> {
        Binding(get: {
            let cal = store.calendar
            // Anchor the clock editor on an ordinary civil date in this zone;
            // actual schedule resolution is done for each prayer day.
            let day = cal.date(from: DateComponents(year: 2020, month: 1, day: 15)) ?? Date()
            let minute = min(1439, max(0, timing.clockMinute))
            return cal.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day) ?? day
        }, set: { date in
            let cal = store.calendar
            timing.clockMinute = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        })
    }
}

// MARK: - Adhan library

private struct AdhanLibraryView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme
    @State private var testPrayer: Prayer = .fajr
    @State private var testing = false
    @State private var showAddProfile = false
    @State private var newTitle = ""
    @State private var newCountry = ""

    private var p: RuknPalette { .init(dark: scheme == .dark) }

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    OnlineAdhanLibraryView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "globe").font(.title2).foregroundStyle(p.accent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Online Adhan Library").font(.headline).foregroundStyle(p.ink)
                            Text("Download a Fajr + standard pair, or choose individual recordings.")
                                .font(.caption).foregroundStyle(p.muted)
                        }
                    }.padding(.vertical, 5)
                }
            } footer: {
                Text("Download once over the internet, then use the recording offline.")
            }.listRowBackground(p.surface)
            Section {
                Picker("Default Adhan", selection: Binding(
                    get: { store.reminderOptions.defaultAdhanChoice },
                    set: { store.setDefaultAdhan($0) }
                )) {
                    soundOptions(current: store.reminderOptions.defaultAdhanChoice, prayer: nil)
                }
                Text("Default sound: " + store.adhanChoiceTitle(store.reminderOptions.defaultAdhanChoice))
                    .font(.caption).foregroundStyle(p.muted)
            } header: { Text("Default sound") } footer: {
                Text("The default applies unless a prayer has its own sound. A source-labelled standard recording is never used for Fajr; without a dedicated choice, Fajr uses the system sound.")
            }.listRowBackground(p.surface)

            Section {
                ForEach(Prayer.allCases.filter(\.isObligatory)) { prayer in
                    Picker(prayer.name, selection: Binding(
                        get: { store.adhanOverride(for: prayer) },
                        set: { store.setAdhanOverride($0, prayer: prayer) }
                    )) {
                        soundOptions(current: store.adhanOverride(for: prayer), prayer: prayer)
                    }
                }
            } header: { Text("Individual prayer sounds") } footer: {
                Text("Fajr uses a separate recording with الصلاة خير من النوم. Choose the automatic pair in the online library or import your own Fajr recording. Existing reminder toggles still control whether alerts are scheduled.")
            }.listRowBackground(p.surface)

            Section {
                ForEach(store.adhanLibrary.profiles.filter { !$0.id.hasPrefix("online.") }) { profile in
                    NavigationLink {
                        AdhanProfileView(profileID: profile.id)
                    } label: {
                        HStack(alignment: .center, spacing: 11) {
                            Text(profile.flag).font(.title2)
                                .frame(width: 36)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.title).font(.body.weight(.medium)).foregroundStyle(p.ink)
                                Text(profile.country)
                                    .font(.caption).foregroundStyle(p.muted)
                            }
                            Spacer(minLength: 5)
                            VStack(alignment: .trailing, spacing: 4) {
                                Image(systemName: profile.ready ? "play.circle" : "arrow.down.circle")
                                    .font(.title3).foregroundStyle(p.accent)
                                Text(profile.ready ? "Ready" : "Import")
                                    .font(.caption2).foregroundStyle(p.muted)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
                Button {
                    newTitle = ""
                    newCountry = ""
                    showAddProfile = true
                } label: {
                    Label("Add recording profile", systemImage: "plus.circle")
                }
            } header: { Text("Regional & personal recordings") } footer: {
                Text("Regional profiles are empty until you import a recording you own or have permission to use. Imported files are stored privately on this iPhone. Online downloads are managed separately in the Online Adhan Library.")
            }.listRowBackground(p.surface)

            Section {
                Picker("Test prayer", selection: $testPrayer) {
                    ForEach(Prayer.allCases.filter(\.isObligatory)) { prayer in
                        Text(prayer.name).tag(prayer)
                    }
                }
                Text("Sound: " + store.adhanChoiceTitle(store.reminderOptions.adhanChoice(for: testPrayer)))
                    .font(.caption).foregroundStyle(p.muted)
                Button {
                    testing = true
                    let prayer = testPrayer
                    Task {
                        await store.sendTestAdhan(for: prayer)
                        testing = false
                    }
                } label: {
                    Label("Test Adhan notification", systemImage: "bell")
                }.disabled(testing)
                if !store.testStatus.isEmpty {
                    Text(store.testStatus).font(.caption).foregroundStyle(.secondary)
                }
            } header: { Text("Test notification") } footer: {
                Text("Normal notifications play up to 29 seconds. Full-length playback is manual, inside the app. Silent mode, Focus and notification permissions still apply.")
            }.listRowBackground(p.surface)
        }
        .scrollContentBackground(.hidden)
        .background(p.background.ignoresSafeArea())
        .navigationTitle("Adhan Sound Library")
        .navigationBarTitleDisplayMode(.inline)
        .tint(p.accent)
        .alert("Add recording profile", isPresented: $showAddProfile) {
            TextField("Name (e.g. Fajr Adhan)", text: $newTitle)
            TextField("Country or region", text: $newCountry)
            Button("Add") { store.addAdhanProfile(title: newTitle, country: newCountry) }
                .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Create a profile, then open it to import your audio.")
        }
    }

    @ViewBuilder
    private func soundOptions(current: String, prayer: Prayer?) -> some View {
        let profiles = store.readyAdhanProfiles.filter { $0.supports(prayer) }
        if prayer != nil { Text("Use default").tag(AdhanSoundChoice.inherit) }
        Text("System sound").tag(AdhanSoundChoice.system)
        Text("Silent notification").tag(AdhanSoundChoice.silent)
        // Keep a missing selected profile visible (with an explicit warning)
        // rather than making the Picker's selection invalid.
        if let id = AdhanSoundChoice.profileID(current),
           !profiles.contains(where: { $0.id == id }) {
            Text(store.adhanChoiceTitle(current) + " · system fallback").tag(current)
        }
        ForEach(profiles) { profile in
            Text(profile.label).tag(AdhanSoundChoice.profile(profile.id))
        }
    }
}

private struct AdhanProfileView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var showImporter = false
    @State private var player: AVAudioPlayer?
    @State private var message = ""
    @State private var confirmRemove = false

    let profileID: String
    private var importing: Bool { store.importingAdhanProfiles.contains(profileID) }
    private var p: RuknPalette { .init(dark: scheme == .dark) }

    var body: some View {
        if let profile = store.adhanProfile(profileID) {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Text(profile.flag).font(.system(size: 38)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(profile.title).font(.title2.weight(.semibold)).foregroundStyle(p.ink)
                            Text(profile.country).font(.subheadline).foregroundStyle(p.muted)
                        }
                    }.padding(.vertical, 6)
                    if let recording = profile.recording, profile.ready {
                        LabeledContent("Recording", value: recording.originalName)
                        if let duration = recording.fullDuration, AdhanAudioFile.hasFull(recording) {
                            LabeledContent("Full Adhan", value: durationLabel(duration))
                        } else {
                            Text("Only the alert excerpt is available. Import the full recording to enable full playback.")
                                .font(.caption).foregroundStyle(p.muted)
                        }
                        LabeledContent("Notification excerpt", value: durationLabel(recording.clipDuration))
                    } else {
                        Text("No recording installed. Import a recording to enable playback and selection.")
                            .font(.subheadline).foregroundStyle(p.muted)
                    }
                }.listRowBackground(p.surface)

                Section {
                    Button {
                        stop()
                        showImporter = true
                    } label: {
                        Label(profile.ready ? "Replace recording" : "Import Adhan recording", systemImage: "square.and.arrow.down")
                    }.disabled(importing)
                    if importing { ProgressView("Preparing recording & alert…") }
                    if let recording = profile.recording, profile.ready {
                        if AdhanAudioFile.hasFull(recording) {
                            Button { play(AdhanAudioFile.fullLocation(recording)) } label: {
                                Label("Play full Adhan", systemImage: "play.circle")
                            }.disabled(importing)
                        }
                        Button { play(AdhanAudioFile.clipLocation(recording)) } label: {
                            Label("Preview notification sound", systemImage: "speaker.wave.2")
                        }.disabled(importing)
                        Button { stop() } label: {
                            Label("Stop playback", systemImage: "stop.circle")
                        }
                    }
                    if !message.isEmpty {
                        Text(message).font(.caption).foregroundStyle(.secondary)
                    }
                } header: { Text("Recording") } footer: {
                    Text("Choose an audio file up to 100 MB from Files that you have permission to use. The original stays in the app for manual playback. Its first 29 seconds are used as the notification sound.")
                }.listRowBackground(p.surface)

                if profile.ready {
                    Section {
                        Button {
                            store.setDefaultAdhan(AdhanSoundChoice.profile(profile.id))
                            message = "Selected as the default Adhan."
                        } label: {
                            Label("Use as default Adhan", systemImage: "checkmark.circle")
                        }.disabled(importing)
                        Button {
                            store.setAdhanOverride(AdhanSoundChoice.profile(profile.id), prayer: .fajr)
                            message = "Selected for Fajr."
                        } label: {
                            Label("Use for Fajr", systemImage: "sun.horizon")
                        }.disabled(importing)
                        Button(role: .destructive) {
                            confirmRemove = true
                        } label: {
                            Label("Remove imported recording", systemImage: "trash")
                        }.disabled(importing)
                    } header: { Text("Selection") } footer: {
                        Text("Other individual prayer selections are available in the sound library.")
                    }.listRowBackground(p.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(p.background.ignoresSafeArea())
            .navigationTitle(profile.title)
            .navigationBarTitleDisplayMode(.inline)
            .tint(p.accent)
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { importRecording(url) }
                case .failure(let error):
                    message = "Could not select recording: \(error.localizedDescription)"
                }
            }
            .confirmationDialog("Remove this app's copy?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove recording", role: .destructive) {
                    stop()
                    store.clearAdhanRecording(for: profileID)
                    message = "Recording removed. Its assigned alerts now use the system sound."
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The original audio in Files will not be deleted.")
            }
            .onDisappear { stop() }
            .onChange(of: scenePhase) { phase in
                if phase != .active { stop() }
            }
        } else {
            Text("Profile unavailable.").foregroundStyle(.secondary)
        }
    }

    private func importRecording(_ url: URL) {
        guard store.beginAdhanImport(for: profileID) else { return }
        message = ""
        stop()
        Task {
            defer { store.endAdhanImport(for: profileID) }
            do {
                let recording = try await Task.detached(priority: .userInitiated) {
                    try AdhanAudioFile.importRecording(from: url)
                }.value
                store.installAdhanRecording(recording, for: profileID)
                message = "Recording imported. Choose it as the default or for an individual prayer."
            } catch {
                message = "Import failed: \(error.localizedDescription)"
            }
        }
    }

    private func durationLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func play(_ url: URL?) {
        guard let url else { return }
        stop()
        do {
            let next = try AVAudioPlayer(contentsOf: url)
            player = next
            next.prepareToPlay()
            if !next.play() { message = "Playback could not start." }
        } catch {
            message = "Playback failed: \(error.localizedDescription)"
        }
    }

    private func stop() {
        player?.stop()
        player = nil
    }
}


private struct OnlineAdhanLibraryView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme
    @State private var status = ""
    @State private var confirmPair = false
    private var p: RuknPalette { .init(dark: scheme == .dark) }

    private var pairSelected: Bool {
        let fajr = AdhanSoundChoice.profile(OnlineAdhanCatalogue.fajr.profileID)
        let standard = AdhanSoundChoice.profile(OnlineAdhanCatalogue.standard.profileID)
        return store.onlineRecordingReady(OnlineAdhanCatalogue.fajr)
            && store.onlineRecordingReady(OnlineAdhanCatalogue.standard)
            && store.reminderOptions.adhanChoice(for: .fajr) == fajr
            && Prayer.allCases.filter { $0.isObligatory && $0 != .fajr }.allSatisfy {
                store.reminderOptions.adhanChoice(for: $0) == standard
            }
    }

    var body: some View {
        Form {
            Section {
                ForEach(OnlineAdhanCatalogue.saudiEntries) { entry in
                    row(entry)
                }
                if let url = URL(string: "https://www.masmaa.org/en/audio/fajr-adhan-prophets-mosque") {
                    Link(destination: url) {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Madinah · Fajr (source preview)", systemImage: "arrow.up.right.square")
                            Text("Masmaa · Hiba Shihab · CC BY. Opens source website; no verified direct downloadable file yet.")
                                .font(.caption).foregroundStyle(p.muted)
                        }
                    }
                }
            } header: { Text("🇸🇦 Saudi Arabia · Haramain") } footer: {
                Text("Makkah and Madinah recordings from Wikimedia Commons (CC BY 3.0). Listen to the full call and notification excerpt before assigning. Unlabelled versions require confirmation; the Fajr choice stays separate.")
            }.listRowBackground(p.surface)
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 9) {
                        Text("🇶🇦").font(.title2)
                        Text("Doha · Fajr + standard").font(.headline).foregroundStyle(p.ink)
                        Spacer()
                        if pairSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(p.accent) }
                    }
                    Text("Fajr").font(.subheadline.weight(.semibold)).foregroundStyle(p.ink)
                    Text("الصلاة خير من النوم").font(.title3).foregroundStyle(p.ink)
                    Text("The dedicated Fajr call, labelled by the source. For Dhuhr, Asr, Maghrib and Isha, the standard Dhuhr recording is used.")
                        .font(.caption).foregroundStyle(p.muted)
                    Button {
                        confirmPair = true
                    } label: {
                        Label(pairSelected ? "Automatic pair selected" : "Download & use for all five",
                              systemImage: pairSelected ? "checkmark.circle" : "arrow.down.circle.fill")
                            .frame(maxWidth: .infinity).padding(.vertical, 5)
                    }.buttonStyle(.borderedProminent)
                        .disabled(store.onlineAdhanBusy || pairSelected)
                    if store.onlineAdhanBusy { ProgressView("Preparing online recording…") }
                    if !status.isEmpty { Text(status).font(.caption).foregroundStyle(p.muted) }
                }.padding(.vertical, 6)
                if let url = OnlineAdhanCatalogue.fajr.sourceURL {
                    Link("Source and rights information", destination: url)
                }
            } header: { Text("Automatic Fajr & standard Adhan") } footer: {
                Text("Downloads are opt-in and saved on this iPhone. Doha's uploader labels these as public domain, but recording rights and audio content have not been independently verified. Preview to confirm the Fajr call contains the extra words twice.")
            }.listRowBackground(p.surface)

            Section {
                ForEach(OnlineAdhanCatalogue.entries.filter { !$0.isSaudi && $0.variant != .unclassified }) { entry in
                    row(entry)
                }
            } header: { Text("Prayer-labelled recordings") }.listRowBackground(p.surface)
            Section {
                ForEach(OnlineAdhanCatalogue.entries.filter { !$0.isSaudi && $0.variant == .unclassified }) { entry in
                    row(entry)
                }
            } header: { Text("More voices") } footer: {
                Text("These AlAdhan recordings aren't labelled Fajr or standard. Listen and confirm the version before assigning them. Free availability does not independently establish all recording rights.")
            }.listRowBackground(p.surface)
            Section {
                Text("Full Adhan: play inside the app. iOS notification: first 29 seconds at prayer time, subject to notification settings. The short Fajr excerpt may end before the extra words.")
                    .font(.footnote).foregroundStyle(p.muted)
            }.listRowBackground(p.surface)
        }
        .scrollContentBackground(.hidden)
        .background(p.background.ignoresSafeArea())
        .navigationTitle("Online Adhan")
        .navigationBarTitleDisplayMode(.inline)
        .tint(p.accent)
        .confirmationDialog("Use the Doha pair?", isPresented: $confirmPair, titleVisibility: .visible) {
            Button("Download & apply") {
                status = ""
                Task {
                    do {
                        try await store.downloadAndUseDohaPair()
                        status = "Ready offline. Fajr and the other four prayers now have separate sounds."
                    } catch { status = "Download not completed: " + error.localizedDescription }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This replaces the Adhan sound choices for all five Farz prayers after both files finish preparing. It does not turn reminders on or change Jamaat, Iqamah, or prayer times.")
        }
    }

    private func row(_ entry: OnlineAdhanEntry) -> some View {
        NavigationLink {
            OnlineAdhanDetailView(entry: entry)
        } label: {
            HStack(spacing: 11) {
                Text(entry.flag).font(.title2).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title).font(.body.weight(.medium)).foregroundStyle(p.ink)
                    Text(entry.region + " · " + entry.variant.title).font(.caption).foregroundStyle(p.muted)
                }
                Spacer(minLength: 5)
                Image(systemName: store.onlineRecordingReady(entry) ? "checkmark.circle" : "arrow.down.circle")
                    .font(.title3).foregroundStyle(p.accent)
            }.padding(.vertical, 4)
        }
    }
}

private struct OnlineAdhanDetailView: View {
    @EnvironmentObject private var store: PrayerStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var player: AVAudioPlayer?
    @State private var message = ""
    @State private var confirmStandard = false
    @State private var confirmRemove = false
    @State private var confirmVariant = false
    @State private var listened = false
    let entry: OnlineAdhanEntry

    private var p: RuknPalette { .init(dark: scheme == .dark) }
    private var profile: AdhanProfile? { store.adhanProfile(entry.profileID) }
    private var ready: Bool { store.onlineRecordingReady(entry) }
    private var variant: OnlineAdhanVariant { profile?.variant ?? entry.variant }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Text(entry.flag).font(.largeTitle).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.title).font(.title3.weight(.semibold)).foregroundStyle(p.ink)
                        Text(entry.region).font(.subheadline).foregroundStyle(p.muted)
                    }
                }.padding(.vertical, 5)
                LabeledContent("Version", value: variant.title)
                LabeledContent("Storage", value: ready ? "Available offline" : "Not downloaded")
                if ready, let duration = profile?.recording?.fullDuration {
                    LabeledContent("Full length", value: String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60))
                }
                if !ready {
                    Button {
                        message = ""
                        Task {
                            do {
                                try await store.downloadOnlineAdhan(entry)
                                message = "Saved offline. Preview before selecting."
                            } catch { message = "Download failed: " + error.localizedDescription }
                        }
                    } label: { Label("Download recording", systemImage: "arrow.down.circle") }
                        .disabled(store.onlineAdhanBusy)
                }
                if store.onlineAdhanBusy { ProgressView("Preparing online recording…") }
            }.listRowBackground(p.surface)
            if ready, let recording = profile?.recording {
                Section {
                    Button { play(AdhanAudioFile.fullLocation(recording), full: true) } label: {
                        Label("Play full Adhan", systemImage: "play.circle")
                    }
                    Button { play(AdhanAudioFile.clipLocation(recording), full: false) } label: {
                        Label("Preview notification sound", systemImage: "speaker.wave.2")
                    }
                    Button { stop() } label: { Label("Stop playback", systemImage: "stop.circle") }
                } header: { Text("Preview") }.listRowBackground(p.surface)
                Section {
                    if entry.variant == .unclassified {
                        Button { confirmVariant = true } label: {
                            Label(variant == .unclassified ? "Confirm Fajr or standard version" : "Change confirmed version",
                                  systemImage: "checkmark.shield")
                        }.disabled(!listened || store.onlineAdhanBusy)
                        if !listened {
                            Text("Play the full recording first, then confirm whether it includes the two extra Fajr lines.")
                                .font(.caption).foregroundStyle(p.muted)
                        }
                    }
                    if variant == .fajr {
                        Button {
                            store.setAdhanOverride(AdhanSoundChoice.profile(entry.profileID), prayer: .fajr)
                            message = "Selected for Fajr only."
                        } label: { Label("Use for Fajr only", systemImage: "sun.horizon") }
                            .disabled(store.onlineAdhanBusy)
                    }
                    if variant == .standard {
                        Button { confirmStandard = true } label: {
                            Label("Use for the other four prayers", systemImage: "checkmark.circle")
                        }.disabled(store.onlineAdhanBusy)
                    }
                    Button(role: .destructive) { confirmRemove = true } label: {
                        Label("Remove downloaded copy", systemImage: "trash")
                    }.disabled(store.onlineAdhanBusy)
                } footer: {
                    Text("An online standard recording never becomes the Fajr sound. If no separate Fajr choice is set, Fajr uses the system notification.")
                }.listRowBackground(p.surface)
            }
            if !message.isEmpty {
                Section { Text(message).font(.footnote).foregroundStyle(p.muted) }.listRowBackground(p.surface)
            }
            Section {
                Text(entry.credit).font(.footnote).foregroundStyle(p.muted)
                if let url = entry.sourceURL { Link("View original source", destination: url) }
                if let url = entry.licenseURL { Link("Creative Commons Attribution 3.0", destination: url) }
            } header: { Text("Source & credit") }.listRowBackground(p.surface)
        }
        .scrollContentBackground(.hidden)
        .background(p.background.ignoresSafeArea())
        .navigationTitle("Adhan recording")
        .navigationBarTitleDisplayMode(.inline)
        .tint(p.accent)
        .onDisappear { stop() }
        .onChange(of: scenePhase) { phase in if phase != .active { stop() } }
        .confirmationDialog("Confirm this recording's version", isPresented: $confirmVariant, titleVisibility: .visible) {
            Button("Fajr · extra lines twice") {
                store.confirmOnlineVariant(entry, as: .fajr)
                message = "Marked as Fajr. You can now select it for Fajr only."
            }
            Button("Standard · no extra Fajr lines") {
                store.confirmOnlineVariant(entry, as: .standard)
                message = "Marked as standard. You can now select it for the other prayers."
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Fajr includes الصلاة خير من النوم twice. Confirm only after hearing the full recording.")
        }
        .confirmationDialog("Use for the four non-Fajr prayers?", isPresented: $confirmStandard, titleVisibility: .visible) {
            Button("Apply to Dhuhr, Asr, Maghrib & Isha") {
                store.useOnlineForStandard(entry)
                message = "Selected for the other four prayers. Any separate Fajr selection was kept."
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Replaces the current sound choices for Dhuhr, Asr, Maghrib and Isha only.")
        }
        .confirmationDialog("Remove downloaded audio?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                stop()
                store.clearAdhanRecording(for: entry.profileID)
                listened = false
                message = "Local copy removed. Assigned alerts now use the system sound."
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("You can download it again later.") }
    }

    private func play(_ url: URL?, full: Bool) {
        guard let url else { return }
        stop()
        do {
            let next = try AVAudioPlayer(contentsOf: url)
            player = next
            next.prepareToPlay()
            if next.play() {
                if full { listened = true }
            } else { message = "Playback could not start." }
        } catch { message = "Playback failed: " + error.localizedDescription }
    }

    private func stop() {
        player?.stop()
        player = nil
    }
}
