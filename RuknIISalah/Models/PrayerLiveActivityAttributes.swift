import ActivityKit
import AppIntents
import Foundation

// Shared target membership: RuknIISalah and RuknLiveActivity.
struct PrayerLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let prayer: String
        let arabic: String
        let symbol: String
        let time: String
        let compactTime: String
        let startedAt: Date
        let endsAt: Date
    }

    let appName: String
}


// An explicit stop action is available directly from the expanded Dynamic Island.
// LiveActivityIntent executes in the app process, so the saved toggle is shared.
struct StopPrayerCountdownIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop Salah countdown"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(false, forKey: "rukn.liveActivity.enabled.v1")
        for activity in Activity<PrayerLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}
