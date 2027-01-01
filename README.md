# Rukn II: Salah • Android

A native Android companion to the original Rukn II: Salah iOS app. Built with Java and Android SDK, with beige/white and navy/beige themes.

Developed by Aaquib Umar for Sadaqah-e-Jariyah of Walidaen.

## License and privacy

The Android project on this branch, including its original assets, is licensed under **GPL-3.0-or-later**. See [LICENSE](LICENSE) and [COPYRIGHT](COPYRIGHT). This license does not change the iOS branch.

[Android privacy information](PRIVACY.md). No ads or analytics SDKs are included; optional city search uses Android's geocoding provider.

## Android preview (0.1.0)

- Prayer dashboard, live countdown, Gregorian and Hijri timetable.
- GPS and reverse geocoding, city/landmark search, saved cities and timezone selection.
- Karachi, MWL, ISNA and Umm al-Qura methods; Hanafi and standard Asr; minute adjustments.
- Seasonal Ishraq and Chasht windows, Tahajjud, Awabeen and Zawal guidance.
- Qibla compass with Kaaba direction and a numerical bearing.
- Daily Salah and Qaza tracking with a historical balance.
- Optional Farz, Ishraq, Chasht, Jamaat and Iqamah notifications.
- Separate Fajr and standard Adhan imports, preview, silent mode and test alert.
- Home screen widget and optional ongoing countdown notification visible on supported lock screens.
- No accounts or analytics. Prayer calculations and tracker work locally. Android's geocoding provider may need internet.

## Download and install

The Android preview is built by [GitHub Actions](https://github.com/aaquibumar/RuknIISalah/actions/workflows/android-build.yml?query=branch%3Aandroid-preview). Open a successful run for this branch and download the APK artifact ZIP (GitHub sign-in may be required).

1. Extract the ZIP and transfer the APK to your Android phone.
2. Open the APK from your file manager. If asked, allow installing unknown apps for that specific file manager.
3. Install and launch Rukn II: Salah; disable the file manager's unknown-app permission again.
4. Select your city or allow phone location. Grant notifications and Alarms & reminders access if you want timely prayer alerts.
5. To add the widget, long-press a free area on the home screen, select Widgets, then Rukn II: Salah.

Android 8.0+ (API 26), built targeting Android 15 (API 35). Device and manufacturer restrictions may delay background alerts or limit how long notification sounds play. Lock-screen display depends on Android privacy settings. Force-stopping the app prevents background reminders until it is reopened.

This preview is debug-signed, not a Play Store signed release. Future CI debug builds may use a different signing key; do not uninstall a working copy without preserving your tracker if you want to update it. Use a dedicated release signing key for production. No online Adhan recordings are bundled; import an audio file you have permission to use. In Android 8–9, audio import supports preview and sound selection through system settings. Current native notification limits apply.

The offline solar calculation is an approximation, not a mosque timetable. High-latitude twilight may be unavailable; verify times and Hijri dates against the local mosque. Ishraq cutoff follows civil seasons (April–October north, October–April south), with a manual override. Chasht ends before Dhuhr by a configurable precaution buffer. Zawal guidance is not a precise religious ruling.

## Build

Open this branch in Android Studio with JDK 17, Android SDK 35 and Gradle 8.9. Sync Gradle and run the app, or run:

```sh
gradle :app:assembleDebug
```

APK: `app/build/outputs/apk/debug/app-debug.apk`. The GitHub Actions workflow tests the pure Java prayer engine before assembling the APK. The iOS main branch is unchanged.

### F-Droid build preparation

Use the command-line Android SDK, a free OpenJDK 17 distribution and Gradle 8.9:

```sh
gradle --no-daemon :app:assembleRelease
```

This produces an unsigned release APK at `app/build/outputs/apk/release/app-release-unsigned.apk`. F-Droid builds and signs its own APK from source. A debug-signed preview is not suitable for direct release signing or signature-compatible updates. Inclusion is subject to F-Droid review; the app is not currently listed there.
