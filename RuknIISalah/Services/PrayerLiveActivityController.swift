import ActivityKit
import SwiftUI
import UIKit

@MainActor
final class PrayerLiveActivityController: ObservableObject {
    @Published private(set) var enabled: Bool
    @Published private(set) var status = ""
    private let key = "rukn.liveActivity.enabled.v1"
    private var busy = false
    private var lastActivityKey: String?

    init() {
        // The feature is enabled by default for this requested update.
        enabled = UserDefaults.standard.object(forKey: "rukn.liveActivity.enabled.v1") as? Bool ?? true
    }

    func setEnabled(_ flag: Bool) {
        enabled = flag
        if flag { lastActivityKey = nil }
        UserDefaults.standard.set(flag, forKey: key)
    }

    func stop() async {
        for activity in Activity<PrayerLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        status = "Live Activity stopped."
    }

    func sync(store: PrayerStore) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        if let saved = UserDefaults.standard.object(forKey: key) as? Bool, saved != enabled {
            enabled = saved
        }
        guard enabled else {
            await stop()
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            status = "Live Activities are disabled in iPhone Settings."
            return
        }

        guard store.preferences.hasConfirmedLocation else {
            status = "Choose a prayer location to start the countdown."
            return
        }

        let now = Date()
        guard let event = store.calculator.nextPrayer(after: now),
              let end = event.date, end > now else {
            await stop()
            status = "No upcoming prayer time is available."
            return
        }

        let name = event.prayer.name
        let time = store.format(end)
        let compactTime = store.format(end, pattern: "HH:mm")
        let timerKey = name + "|" + String(end.timeIntervalSince1970)
        let existing = Activity<PrayerLiveActivityAttributes>.activities
        if existing.isEmpty && lastActivityKey == timerKey {
            status = "Countdown dismissed. Turn the setting off and on to restart it."
            return
        }

        // Keep only one activity, and do not recreate the same countdown on each tick.
        if let matching = existing.first(where: {
            $0.content.state.prayer == name &&
            $0.content.state.endsAt == end &&
            $0.content.state.time == time &&
            $0.activityState == .active
        }) {
            for other in existing where other.id != matching.id {
                await other.end(nil, dismissalPolicy: .immediate)
            }
            lastActivityKey = timerKey
            if enabled { status = "Countdown active." }
            else { await stop() }
            return
        }

        // Request a Live Activity only while the app is active.
        guard UIApplication.shared.applicationState == .active else { return }
        for old in existing {
            await old.end(nil, dismissalPolicy: .immediate)
        }
        guard enabled, UserDefaults.standard.object(forKey: key) as? Bool != false,
              UIApplication.shared.applicationState == .active else { return }

        let state = PrayerLiveActivityAttributes.ContentState(
            prayer: name,
            arabic: event.prayer.arabic,
            symbol: event.prayer.icon,
            time: time,
            compactTime: compactTime,
            startedAt: now,
            endsAt: end
        )
        do {
            // At the deadline iOS marks the activity stale. A stale date is NOT
            // a guaranteed removal deadline if the app has been suspended.
            let content = ActivityContent(state: state, staleDate: end)
            _ = try Activity<PrayerLiveActivityAttributes>.request(
                attributes: .init(appName: "Rukn II: Salah"),
                content: content,
                pushType: nil
            )
            lastActivityKey = timerKey
            status = "Countdown active."
        } catch {
            status = "Could not start the Live Activity. Check the app’s Live Activities permission."
        }
    }
}
