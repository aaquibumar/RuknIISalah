# Privacy and data handling (development notes)

Rukn II: Salah is designed to function without an account or a backend service. This is a source-code-oriented description of current behavior, not a finalized App Store privacy policy.

## Local data

The app stores prayer preferences, selected location, reminder settings, tracker records and Qaza history in local app storage. User-imported and downloaded Adhan recordings are saved in the app's own storage. A device backup may include this data according to the device's backup settings. No cloud synchronization or account recovery is implemented.

Keep tracker data private: do not include it in issue reports or screenshots. Uninstalling the app may remove the local data.

## Device permissions

- Location: requested when needed to calculate prayer times, find a readable locality and calculate Qibla bearing.
- Notifications: requested for optional prayer reminders.
- Compass/heading: used locally on supported devices for Qibla alignment.
- Live Activities: optional display of next-prayer information on supported devices.

## Network requests

The astronomical calculations, Qibla bearing, tracker, and playback of saved audio can operate offline. Apple location/geocoding and map search services may receive location or search information when used. Selecting an online recording contacts the provider (Internet Archive, AlAdhan, or Wikimedia); such servers may see network information such as IP address. The source preview link can open Masmaa in a browser.

The current app does not include a dedicated analytics SDK, ads, account service or developer-operated data collection server. Users can choose manual location selection and local audio rather than use online services.

## Before release

Review device permissions, provider terms, data retention, privacy labels, and applicable platform privacy requirements before public distribution.
