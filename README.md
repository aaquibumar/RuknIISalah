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

**Installation:** This is an unsigned development build, not an App Store package. It requires a compatible signing/sideloading tool and your own Apple signing identity, including signing its Live Activity extension. Follow the [installation guide](#install-on-iphone-or-ipad) below for step-by-step instructions, or build from source in Xcode. Do not uninstall an existing app merely to install an update, as local tracker records may be lost.

## Install on iPhone or iPad

Rukn II: Salah is available as an **unsigned IPA for iOS/iPadOS 17 or later**. Downloading the IPA in Safari or Files does not install it. You need to sign it for your own device first. The options below are for personal testing; they do not require a paid Apple Developer Program membership.

### Option A — Sideloadly (Mac or Windows)

**You need:** an iPhone or iPad, a Mac or Windows PC, a USB data cable, an Apple Account, and the [IPA from Releases](https://github.com/aaquibumar/RuknIISalah/releases/tag/v0.7.3).

1. On the computer, download Sideloadly from its [official website](https://sideloadly.io/) and follow its setup instructions for your operating system. On Windows, install any Apple device software required by the official [FAQ](https://sideloadly.io/faq).
2. Download `RuknIISalah-v0.7.3-unsigned.ipa` from the release's **Assets** section.
3. Unlock the iPhone, connect it by USB, and approve the device's **Trust This Computer** prompt if shown.
4. Open Sideloadly, select the connected device, and drag the downloaded IPA into the application.
5. Enter your own Apple Account in Sideloadly, select **Start**, and complete any Apple authentication prompts. Never share your credentials or verification codes with the Rukn II project.
6. Keep the embedded Live Activity extension when signing; removing it can disable the Dynamic Island and Lock Screen countdown. Wait until Sideloadly reports that installation has completed.
7. Follow the first-launch steps below, then open Rukn II: Salah from your Home Screen.

Sideloadly is a third-party utility. Use its official download, review its permissions and privacy information, and enter credentials only if you are comfortable with its authentication process. Compatibility with this particular IPA/extension has not been independently tested by the project.

### Option B — AltStore Classic (Mac or Windows)

1. Follow AltStore's official setup guide for [macOS](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos) or [Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) to install AltServer on the computer and AltStore Classic on your device.
2. Download the IPA to the iPhone's Files app.
3. With AltServer running and your device connected as described in its guide, open AltStore Classic → **My Apps** → **+** and select the IPA.
4. When asked, retain the embedded app extension if possible; removing it means losing Live Activity support. Complete signing and installation.
5. Use AltStore's refresh feature before the signing profile expires. See the [AltStore Classic guide](https://faq.altstore.io/altstore-classic/your-altstore).

### First launch: Developer Mode and developer trust

- If iOS asks for Developer Mode, open **Settings → Privacy & Security → Developer Mode**, turn it on and follow the restart and on-device confirmation prompts. The option may only appear after attempting device pairing or developer installation. Developer Mode reduces device security; enable it only for trusted development apps. Consult [Apple's Developer Mode documentation](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/).
- If you see **Untrusted Developer**, open **Settings → General → VPN & Device Management**. Under the developer app/profile, select your own signing identity and follow the trust/verification prompts. Trust only the identity you used to sign the app.
- Open Rukn II: Salah and enable location and notification permissions as desired. Check prayer times against your local mosque and test the reminders. Live Activities require a compatible device, retained extension and enabled settings.

### Option C — Apple Xcode (Mac, recommended for developers)

Rather than sign the downloaded IPA, build the tagged source yourself:

```bash
git clone --branch v0.7.3 https://github.com/aaquibumar/RuknIISalah.git
cd RuknIISalah
open RuknIISalah.xcodeproj
```

1. In Xcode, sign in to your Apple Account under **Settings → Accounts**.
2. Select the project and configure **Signing & Capabilities → Automatically manage signing** for BOTH the `RuknIISalah` and `RuknLiveActivity` targets. Select your own development team.
3. If the existing bundle identifiers are unavailable to your team, use unique identifiers. Keep the extension's identifier under the base app identifier (for example, `com.yourname.rukniisalah` and `com.yourname.rukniisalah.liveactivity`). Keep these identifiers unchanged on later updates.
4. Connect and unlock the iPhone, select it as the run destination for the **RuknIISalah** scheme, and press **Command + R**. Follow any device trust and Developer Mode prompts.

### Refresh, update and troubleshoot

| Issue | What to do |
| :--- | :--- |
| App stops opening after approximately seven days | With a free Apple Account, development profiles expire after seven days. Refresh in AltStore, re-sign with Sideloadly (or its refresh feature), or rebuild with Xcode using the same signing identity. [Apple account limitations](https://developer.apple.com/help/account/basics/about-your-developer-account/) |
| Device not detected | Unlock it, check the USB data cable and computer trust, and follow the tool's official device-connection guide. |
| Signing or app limit error | Free accounts have limits on App IDs, devices and installed development apps. The Live Activity extension needs its own identifier/profile; retain it and use Xcode if the sideloading utility cannot sign it. |
| Dynamic Island not appearing | Confirm the device supports Dynamic Island, the Live Activity extension was retained and signed, and Live Activities are allowed in iOS and the app. |
| Updating an existing installation | Use the original signing team and bundle identifiers. Refresh or install in place rather than deleting the app. Switching identity or identifier may prevent an in-place update. |

**Protect your data:** Salah and Qaza records are stored locally in the app. Back up your device and preserve the existing installation; the app does not currently provide cloud recovery or a guaranteed tracker restore. Do not uninstall it just to refresh its signing profile.

**Optional integrity check:** On macOS, run `shasum -a 256 RuknIISalah-v0.7.3-unsigned.ipa` in the folder containing the download and compare the result with [SHA256SUMS.txt](https://github.com/aaquibumar/RuknIISalah/releases/download/v0.7.3/SHA256SUMS.txt). On Windows PowerShell, use `Get-FileHash .\RuknIISalah-v0.7.3-unsigned.ipa -Algorithm SHA256`.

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
