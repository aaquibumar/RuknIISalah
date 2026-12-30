import SwiftUI
import UIKit
import UserNotifications

@main
@MainActor
struct RuknIISalahApp: App {
    @UIApplicationDelegateAdaptor(RuknNotificationDelegate.self) private var notificationDelegate
    @StateObject private var store = PrayerStore()
    @StateObject private var location = LocationService()
    @StateObject private var liveActivity = PrayerLiveActivityController()
    @Environment(\.scenePhase) private var scenePhase

    // Observe a location or confirmation change globally, not just in Settings.
    private struct LocationKey: Equatable {
        let place: PrayerLocation
        let confirmed: Bool
    }

    private struct CalculationKey: Equatable {
        let location: LocationKey
        let method: CalculationMethod
        let asr: AsrMethod
        let offsets: [String: Int]
        let ishraqSeason: IshraqSeasonMode?
        let chashtBuffer: Int?
    }

    private var calculationKey: CalculationKey {
        .init(location: .init(place: store.preferences.location, confirmed: store.preferences.hasConfirmedLocation),
              method: store.preferences.method, asr: store.preferences.asrMethod,
              offsets: store.preferences.offsets,
              ishraqSeason: store.preferences.ishraqSeasonMode,
              chashtBuffer: store.preferences.chashtEndBufferMinutes)
    }

    private struct ReminderKey: Equatable {
        let calculation: CalculationKey
        let prayers: Set<Prayer>
        let options: PrayerReminderOptions
    }

    private var reminderKey: ReminderKey {
        .init(calculation: calculationKey, prayers: store.preferences.enabledPrayers, options: store.reminderOptions)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(location)
                .environmentObject(liveActivity)
                .preferredColorScheme(store.preferences.appearance == .system ? nil : (store.preferences.appearance == .dark ? .dark : .light))
                .onReceive(location.$suggestedLocation) { suggested in
                    guard location.automaticEnabled, let suggested else { return }
                    if store.preferences.location != suggested || !store.preferences.hasConfirmedLocation {
                        store.choose(location: suggested)
                    }
                }
                .onChange(of: calculationKey) { _ in
                    Task {
                        await liveActivity.sync(store: store)
                    }
                }
                .onChange(of: reminderKey) { _ in
                    store.enqueueReminderRefresh()
                }
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    location.configure(saved: store.preferences.location, confirmed: store.preferences.hasConfirmedLocation)
                    location.refreshIfNeeded(saved: store.preferences.location, confirmed: store.preferences.hasConfirmedLocation)
                    await liveActivity.sync(store: store)
                    await store.refreshReminders()

                    // Foreground only: check prayer boundaries and periodically
                    // request a fresh GPS fix. No background location entitlement.
                    var ticks = 0
                    while !Task.isCancelled {
                        do { try await Task.sleep(nanoseconds: 20_000_000_000) }
                        catch { break }
                        guard !Task.isCancelled else { break }
                        await liveActivity.sync(store: store)
                        ticks += 1
                        if ticks >= 30 {
                            ticks = 0
                            location.refreshIfNeeded(saved: store.preferences.location, confirmed: store.preferences.hasConfirmedLocation)
                        }
                    }
                }
        }
    }
}


// Install the delegate on launch so prayer alerts can appear and sound even
// when the app is open. Normal iOS sound/Focus settings still apply.
final class RuknNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
