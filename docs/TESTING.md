# Testing checklist

The developer confirmed the v0.7.3 application is working on an iPhone 16. The checklist below defines repeatable verification for each update; it does not imply every case has passed.

## Build

- [ ] Build the shared RuknIISalah scheme for a generic iOS Simulator destination.
- [ ] Run on a simulator and a real iPhone, with signing configured only locally.
- [ ] Check that the Live Activity extension is embedded and the app opens.
- [ ] Verify both light and dark mode.

A GitHub Actions workflow checks the unsigned simulator build when Swift app, extension or Xcode project files change. Manually invoke it from **Actions → iOS build → Run workflow**. A successful CI compile is not a substitute for real-device tests. Private-repository hosted macOS runners use the account's included Actions usage and may incur charges if paid overages are enabled. Check your account budget before running.

## Prayer times and location

- [ ] Detect a real city name with GPS and select a different city/landmark.
- [ ] Compare the five obligatory times and local time zone with a mosque timetable.
- [ ] Confirm Karachi/MWL/ISNA/Umm al-Qura methods and Asr setting.
- [ ] Confirm Ishraq starts 20 minutes after sunrise and check the configured summer/winter cutoff and Chasht buffer.
- [ ] Check date transitions, travel, DST regions and unavailable solar events.

## Reminders and audio

- [ ] Test notification permission, silent and normal alerts, and near-term scheduled delivery.
- [ ] Verify Fajr uses its dedicated sound and the other four prayers use the chosen standard recording.
- [ ] Test a local audio import and an online download, then switch offline and preview the saved sound.
- [ ] Verify an unavailable download does not replace current sound choices.
- [ ] Validate Jamaat and Iqamah fixed/relative settings with the preview and simultaneous alerts.
- [ ] Review the displayed reminder horizon; the app caps pending requests and refreshes when reopened.

## Tracker, Qibla and Live Activities

- [ ] Record offered, Jamaat, missed and made-up prayers; verify Qaza totals and history.
- [ ] Update older Qaza balances and check that existing dated records are not counted twice.
- [ ] Restart the app and verify local diary persistence.
- [ ] Test the Kaaba direction marker away from magnetic interference.
- [ ] Start a Live Activity on a supported device, background the app, check the Dynamic Island and Lock Screen display, then use Stop.
- [ ] Confirm the timer stays readable with long remaining intervals.

## Before App Store submission

- [ ] Verify calculation methods and prayer window conventions with trusted local guidance.
- [ ] Audit recordings, author attributions and reuse permissions.
- [ ] Validate privacy declarations and deployment requirements.
- [ ] Capture up-to-date light and dark device screenshots without personal information.
