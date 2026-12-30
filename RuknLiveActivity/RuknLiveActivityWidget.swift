import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI

@main
struct RuknLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        RuknLiveActivityWidget()
    }
}

struct RuknLiveActivityWidget: Widget {
    private let cream = Color(red: 0.918, green: 0.847, blue: 0.733)
    private let navy = Color(red: 0.063, green: 0.157, blue: 0.286)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerLiveActivityAttributes.self) { context in
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: context.state.symbol)
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(cream)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("NEXT SALAH")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.7)
                    Text(context.state.prayer + " · " + context.state.arabic)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    prayerTime(context.state.time, size: 14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 4) {
                    // Explicit width reserves space even for 10:05:15.
                    countdown(context: context, size: 19, width: 105)
                    Text(context.isStale ? "Open Rukn II" : "Time remaining")
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                    stopButton
                }
            }
            .foregroundStyle(cream)
            .padding(14)
            .activityBackgroundTint(navy)
            .activitySystemActionForegroundColor(cream)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: context.state.symbol)
                                .font(.system(size: 12, weight: .medium))
                                .accessibilityHidden(true)
                            Text(context.state.prayer)
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        prayerTime(context.state.time, size: 16)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(cream)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Remaining")
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        countdown(context: context, size: 16, width: 90)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .foregroundStyle(cream)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(alignment: .center, spacing: 8) {
                        Text("RUKN II : SALAH")
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        stopButton
                    }
                    .foregroundStyle(cream.opacity(0.9))
                    .padding(.top, 2)
                }
            } compactLeading: {
                // The compact time is in 24-hour format, e.g. 05:30.
                Text(context.state.compactTime)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(cream)
                    .accessibilityLabel("Next prayer at " + context.state.time)
            } compactTrailing: {
                // A smaller font and fixed-width timer keep all eight characters
                // within the narrow trailing area of the compact Dynamic Island.
                countdown(context: context, size: 10.5, width: 47)
                    .foregroundStyle(cream)
            } minimal: {
                Image(systemName: context.state.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(cream)
                    .accessibilityLabel("Next prayer: " + context.state.prayer)
            }
            .keylineTint(cream)
        }
    }

    private func prayerTime(_ time: String, size: CGFloat) -> some View {
        Text(time)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .allowsTightening(true)
    }

    private var stopButton: some View {
        Button(intent: StopPrayerCountdownIntent()) {
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle")
                    .accessibilityHidden(true)
                Text("Stop").lineLimit(1)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(cream)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Stop prayer countdown")
    }

    private func countdown(
        context: ActivityViewContext<PrayerLiveActivityAttributes>,
        size: CGFloat,
        width: CGFloat
    ) -> some View {
        // Widgets do not remeasure timer text as its digits change. Keep a
        // stable width and explicit text alignment; the OS continues ticking.
        Group {
            if context.isStale {
                Text("Due")
            } else {
                Text(
                    timerInterval: context.state.startedAt...context.state.endsAt,
                    countsDown: true,
                    showsHours: true
                )
            }
        }
        .font(.system(size: size, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .allowsTightening(true)
        .multilineTextAlignment(.trailing)
        .frame(width: width, alignment: .trailing)
    }
}
