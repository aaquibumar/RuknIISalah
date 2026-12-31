<p align="center">
  <img src="RuknIISalah/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="112" alt="Rukn II Salah app icon — two pillars within a mihrab">
</p>

<h1 align="center">RUKN II : SALAH</h1>
<p align="center"><strong>الصلاة · الركن الثاني من الإسلام</strong></p>
<p align="center">A quiet companion for the second pillar of Islam.</p>
<p align="center"><strong>iOS 17+ · SwiftUI · v0.7.3 · In development</strong></p>

---

**Rukn II: Salah** is a native iPhone and iPad prayer companion created to help Muslims establish a daily Salah routine. It prioritizes clear prayer times, meaningful reminders, a simple Qaza journal, and a distraction-free experience, with an original beige, white, and navy design.

> Developed by **Aaquib Umar** for the **Sadaqah-e-Jariyah of Walidain**.  
> صدقة جارية للوالدين

## Download

> **Developer preview — v0.7.3** · iOS 17+ · iPhoneOS ARM64

<p align="center">
  <a href="https://github.com/aaquibumar/RuknIISalah/releases/download/v0.7.3/RuknIISalah-v0.7.3-unsigned.ipa"><img alt="Download unsigned IPA" src="https://img.shields.io/badge/Download-IPA%20v0.7.3-102849?style=for-the-badge&logo=apple&logoColor=white"></a>
</p>

- [**Download RuknIISalah-v0.7.3-unsigned.ipa**](https://github.com/aaquibumar/RuknIISalah/releases/download/v0.7.3/RuknIISalah-v0.7.3-unsigned.ipa) — approximately 1 MB.
- [Release notes and assets](https://github.com/aaquibumar/RuknIISalah/releases/tag/v0.7.3)
- [SHA-256 checksum](https://github.com/aaquibumar/RuknIISalah/releases/download/v0.7.3/SHA256SUMS.txt)

**Installation:** This is an unsigned development build, not an App Store package. It requires a compatible signing/sideloading tool and your own Apple signing identity, including signing its Live Activity extension. Alternatively, build from the source in Xcode using the instructions below. Do not uninstall an existing app merely to install an update, as local tracker records may be lost.

## Features

| Feature | What it does |
| :--- | :--- |
| Daily prayer dashboard | Five obligatory prayers, sunrise, Ishraq, Chasht and a next-prayer countdown |
| Location-aware timings | GPS with readable locality names, city/landmark search, and local time-zone support |
| Monthly timetable | Switch between calculated Hijri and Gregorian months |
| Prayer calculation | Karachi, Muslim World League, ISNA and Umm al-Qura; Hanafi or standard Asr; individual minute adjustments |
| Voluntary prayers | Ishraq and Chasht windows, seasonal cutoff options and optional reminder alerts |
| Qibla compass | Geographic bearing and live compass with a Kaaba Shareef marker |
| Salah and Qaza tracker | Daily prayer records, Jamaat, pending and completed Qaza, historical balances and prayer history |
| Adhan library | Local audio imports, opt-in online library, Haramain voices and Doha Fajr/standard selections |
| Jamaat and Iqamah | Individual prayer settings, fixed times or relative offsets and optional silent congregation reminders |
| Live Activities | Next-prayer countdown on the Lock Screen and Dynamic Island on supported devices, with a Stop control |
| Appearance | System, light and dark theme with an original two-pillar identity |

## Design

<p align="center">
  <img src="RuknIISalah/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="100" alt="Light app icon">
  &nbsp;&nbsp;&nbsp;
  <img src="RuknIISalah/Assets.xcassets/AppIcon.appiconset/AppIcon-Dark.png" width="100" alt="Dark app icon">
</p>

<p align="center"><strong>Light:</strong> warm beige and white &nbsp;·&nbsp; <strong>Dark:</strong> navy and beige</p>

| Main palette | |
| :--- | :--- |
| Navy | `#102849` |
| Warm cream | `#F7F3EB` |
| Beige | `#EAD8BB` |

The icons above are the actual project assets. Device screenshots will be added after the next capture session; see the [screenshot guide](docs/screenshots/README.md).

## Getting started

**Requirements:** A Mac with Xcode that supports the installed iOS SDK, an iPhone or iPad running iOS 17 or later (or an iOS simulator), and this public repository.

```bash
git clone https://github.com/aaquibumar/RuknIISalah.git
cd RuknIISalah
open RuknIISalah.xcodeproj
```

1. Select the **RuknIISalah** scheme and an iPhone simulator.
2. Press **Command + R**.
3. For a physical device, configure your Apple development team in **Signing & Capabilities** for the app and extension, then select your device.
4. Launch the app, choose or detect your location, confirm the local prayer settings and enable the reminders you want.

For changes pulled from GitHub:

```bash
git pull --ff-only
```

Do not uninstall the app merely to install an update; this helps preserve its local tracker and settings.

## Adhan and reminders

In **Settings → Adhan, Jamaat & Iqamah → Adhan Sound Library**, select a recording, download it if needed and preview both the full audio and notification excerpt. The Doha pairing uses a dedicated Fajr recording and a separate standard recording for the other four Farz prayers. Confirm unclassified recordings before assignment.

iOS custom notification sounds are short excerpts (the app prepares up to 29 seconds). Full-length playback is manual inside the app, and the extra Fajr words may not be within the excerpt. Internet is needed for online city searches and initial audio downloads; already saved recordings and calculated prayer times can be used offline.

See the detailed [Adhan credits and source notes](docs/ADHAN_CREDITS.md).

## Project structure

```text
RuknIISalah.xcodeproj/        # Native Xcode project and shared scheme
RuknIISalah/
├── Assets.xcassets/         # Original app branding
├── Models/                  # Prayer models and Live Activity attributes
├── Services/                # Calculation, location, reminders, audio, Live Activities
├── Views/                   # Today, timetable, Qibla, tracker and settings
└── RuknIISalahApp.swift     # App entry point
RuknLiveActivity/            # WidgetKit Live Activity extension
docs/                         # Roadmap, audio credits, privacy and testing
```

The app uses Apple frameworks including SwiftUI, Core Location, MapKit, UserNotifications, AVFoundation, ActivityKit and WidgetKit. The current Xcode project does not require third-party Swift packages.

## Privacy and important limitations

- No account, advertising or analytics SDK is included in the current source. Tracker data and preferences are saved locally; online map/geocoding requests and optional audio downloads contact their respective providers.
- Calculated prayer times are estimates, especially at high latitudes. Compare with your local mosque and configure offsets, calculation methods, and the Zawal-related Chasht buffer as appropriate.
- Calculated Hijri dates may differ from local moon sighting. Compass sensors may be affected by magnetic interference.
- iOS notification permissions, Focus, silent mode, OS scheduling limits and Live Activity lifecycle rules can affect delivery/display. Reopen the app periodically to refresh pending alerts.
- Standalone Home Screen and Lock Screen widgets (separate from Live Activities), additional voluntary prayer timings, and App Store distribution are roadmap items, not shipped features.

Read the [privacy notes](docs/PRIVACY.md) and [testing checklist](docs/TESTING.md).

## Development

- [Current version and release history](CHANGELOG.md)
- [Development roadmap](docs/ROADMAP.md)
- [Git tag v0.7.3](https://github.com/aaquibumar/RuknIISalah/tree/v0.7.3)
- [GitHub Actions](https://github.com/aaquibumar/RuknIISalah/actions)

The `v0.7.3` Git tag represents the current development checkpoint; Xcode's internal marketing version has not yet been aligned to that tag. The app remains in development, not an App Store release.

## Credits and distribution

The original project and design are maintained by Aaquib Umar. Third-party audio rights remain with the respective rights holders. This public repository does not grant an open-source licence. The unsigned developer preview contains no bundled Adhan recordings; online recording rights and permissions must still be verified before an App Store release.

<p align="center"><strong>May Allah accept this effort and make it a source of lasting benefit. Ameen.</strong></p>
