# Rukn II: Salah — The Second Pillar of Islam

A native SwiftUI starter app for iPhone and iPad (iOS 17 or later), with original design, offline prayer calculation and no external packages, ads, accounts or analytics.

Developed by Aaquib Umar for the Sadaqah-e-Jariyah of Walidain.

## Open and run
1. Unzip the downloaded archive on your Mac.
2. Open `RuknIISalah.xcodeproj` in Xcode.
3. Select the **RuknIISalah** scheme and an iPhone simulator. Press Cmd+R.
4. For a physical iPhone, select the app target → Signing & Capabilities → select your personal team. Connect the iPhone, select it as the run destination, enable Developer Mode if prompted, then press Cmd+R.
5. Open Settings in the app to confirm/select your city. Hyderabad is a sample, not a detected location. Enable notifications if desired.

## Included
- Original two-pillar app icon, beige/white light theme, navy/beige dark theme, system/manual appearance.
- Daily prayer schedule including sunrise, next-prayer countdown, calculated Hijri date, and monthly timetable.
- Offline approximate solar calculation, four calculation methods, Hanafi/standard Asr, per-prayer minute offsets.
- Preset cities, GPS on demand (uses the device time zone), and manual coordinates/time zone.
- Local prayer notifications with standard notification sound; schedules ten days on enable/refresh or opening the app. No notifications scheduled until you confirm a location and enable them.
- Qibla bearing and live compass on supported hardware.
- Dedication on the dashboard and About page.

## Important limitations
This is a first SwiftUI project, not a released or production-validated app. The astronomical calculator is an approximation, not a certified prayer timetable. Compare all times against your local mosque, and use adjustment settings if appropriate. No high-latitude twilight rule is applied: unavailable times are shown as a dash; some available times may still need local adjustment. Hijri dates are calculated and may differ from local moon sighting. The Umm al-Qura interval is approximate, including Ramadan. Qibla bearing is geographic; compass sensors and magnetic interference affect live alignment. The notification horizon is limited to ten days and is refreshed when the app is opened; iOS may delay or suppress notifications. Full Adhan audio, widgets, Live Activities, Iqama and multilingual UI are not included yet. There is no bundled audio or internet dependency.

This project was assembled and structurally checked in a Linux environment; Xcode compilation, signing, simulator appearance and on-device notification/compass behavior still require testing on a Mac.
