import Foundation
import Combine
import CoreLocation
import MapKit

// Use the iPhone's foreground location service. No continuous background tracking.
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var suggestedLocation: PrayerLocation?
    @Published private(set) var automaticEnabled = true
    @Published private(set) var locating = false
    @Published private(set) var status = ""
    @Published var heading: Double?
    @Published var headingIsTrue = false

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private let automaticKey = "rukn.location.automatic.v1"
    private var initialized = false
    private var waitingForPermission = false
    private var waitingForFix = false
    private var prior: PrayerLocation?
    private var lastAttempt: Date?
    private var revision = UUID()
    private var allowCachedName = true

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.headingFilter = 1
    }

    // Migrate the old generic GPS selection without resetting existing preferences.
    func configure(saved: PrayerLocation?, confirmed: Bool) {
        guard !initialized else { return }
        initialized = true
        if let persisted = UserDefaults.standard.object(forKey: automaticKey) as? Bool {
            automaticEnabled = persisted
        } else {
            automaticEnabled = !confirmed || saved?.name == "Current location" || saved?.name == "GPS location"
            UserDefaults.standard.set(automaticEnabled, forKey: automaticKey)
        }
    }

    func refreshIfNeeded(saved: PrayerLocation?, confirmed: Bool) {
        configure(saved: saved, confirmed: confirmed)
        guard automaticEnabled, !locating else { return }
        if let lastAttempt, Date().timeIntervalSince(lastAttempt) < 120 { return }
        requestLocation(saved: confirmed ? saved : nil, allowCache: true)
    }

    func useAutomaticLocation(saved: PrayerLocation?, confirmed: Bool) {
        configure(saved: saved, confirmed: confirmed)
        automaticEnabled = true
        UserDefaults.standard.set(true, forKey: automaticKey)
        guard !locating else { return }
        requestLocation(saved: confirmed ? saved : nil, allowCache: false)
    }

    func useFixedLocation() {
        initialized = true
        automaticEnabled = false
        UserDefaults.standard.set(false, forKey: automaticKey)
        revision = UUID()
        waitingForPermission = false
        waitingForFix = false
        locating = false
        geocoder.cancelGeocode()
        suggestedLocation = nil
        status = ""
    }

    private func requestLocation(saved: PrayerLocation?, allowCache: Bool) {
        prior = saved
        allowCachedName = allowCache
        lastAttempt = Date()
        revision = UUID()
        locating = true
        switch manager.authorizationStatus {
        case .notDetermined:
            waitingForPermission = true
            status = "Allow location access to find your city."
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            askForFix()
        default:
            locating = false
            status = "Location access is off. Allow it in iPhone Settings, or search for a place."
        }
    }

    private func askForFix() {
        guard automaticEnabled else { return }
        waitingForPermission = false
        waitingForFix = true
        status = "Finding your location…"
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard waitingForPermission else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            askForFix()
        case .denied, .restricted:
            waitingForPermission = false
            locating = false
            status = "Location access is off. Allow it in iPhone Settings, or search for a place."
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard waitingForFix, automaticEnabled else { return }
        waitingForFix = false
        guard let fix = locations.last(where: {
            $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) < 180
        }) else {
            locating = false
            status = "No recent GPS fix. Try again or search for a place."
            return
        }

        let deviceZone = TimeZone.current.identifier
        // A named location within 1 km can be reused during automatic refreshes.
        // Force a lookup for legacy generic labels.
        if allowCachedName, let saved = prior, saved.timeZoneID == deviceZone,
           saved.name != "Current location", saved.name != "GPS location",
           CLLocation(latitude: saved.latitude, longitude: saved.longitude).distance(from: fix) < 1000 {
            locating = false
            suggestedLocation = saved
            status = "Location is up to date."
            return
        }

        status = "Finding your city and state…"
        let token = revision
        Task { @MainActor [weak self] in
            guard let self else { return }
            let placemarks = try? await self.geocoder.reverseGeocodeLocation(fix, preferredLocale: Locale(identifier: "en"))
            guard self.revision == token, self.automaticEnabled else { return }
            let mark = placemarks?.first
            let foundName = mark.flatMap { PlaceName.cityAndState($0) }
            // If offline and still close to the last known named city, keep that
            // label instead of replacing it with a generic name.
            let nearbySavedName: String? = self.prior.flatMap { saved in
                guard saved.name != "Current location", saved.name != "GPS location",
                      CLLocation(latitude: saved.latitude, longitude: saved.longitude).distance(from: fix) < 1000 else { return nil }
                return saved.name
            }
            let display = foundName ?? nearbySavedName
            // Keep using the GPS coordinates even if Apple's name lookup is unavailable.
            // Never invent a city name for an unknown coordinate.
            let result = PrayerLocation(
                name: display ?? "GPS location",
                latitude: fix.coordinate.latitude,
                longitude: fix.coordinate.longitude,
                timeZoneID: mark?.timeZone?.identifier ?? deviceZone
            )
            self.suggestedLocation = result
            self.locating = false
            if foundName != nil {
                self.status = "Location updated automatically."
            } else if nearbySavedName != nil {
                self.status = "GPS updated. Using your saved nearby city name."
            } else {
                self.status = "GPS updated. Connect to the internet and refresh to find the city name."
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard waitingForFix else { return }
        waitingForFix = false
        locating = false
        status = "Could not get a GPS fix. Try again or search for a place."
    }

    // Used by the existing Qibla screen.
    func startHeading() {
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        } else {
            heading = nil
        }
    }

    func stopHeading() { manager.stopUpdatingHeading() }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else { heading = nil; return }
        headingIsTrue = newHeading.trueHeading >= 0
        heading = headingIsTrue ? newHeading.trueHeading : newHeading.magneticHeading
    }
}

// Use city/region names instead of house numbers or street addresses.
private enum PlaceName {
    static func cleaned(_ value: String?) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    static func region(_ mark: CLPlacemark) -> String? {
        guard let state = cleaned(mark.administrativeArea) else { return cleaned(mark.country) }
        if mark.isoCountryCode == "IN" && ["uttar pradesh", "up", "u.p.", "u.p"].contains(state.lowercased()) {
            return "U.P."
        }
        return state
    }

    static func unique(_ values: [String?]) -> [String] {
        var seen = Set<String>()
        return values.compactMap { cleaned($0) }.filter { seen.insert($0.lowercased()).inserted }
    }

    static func cityAndState(_ mark: CLPlacemark, fallback: String? = nil) -> String? {
        let city = cleaned(mark.locality)
            ?? cleaned(mark.subAdministrativeArea)
            ?? cleaned(mark.subLocality)
            ?? cleaned(mark.areasOfInterest?.first)
            ?? cleaned(fallback)
        guard let city else { return nil }
        return unique([city, region(mark)]).joined(separator: ", ")
    }

    static func details(_ mark: CLPlacemark) -> String {
        unique([mark.locality, region(mark), mark.postalCode, mark.country]).joined(separator: ", ")
    }
}

struct PlaceSearchResult: Identifiable {
    let id = UUID()
    let title: String
    let details: String
    let displayName: String
    let latitude: Double
    let longitude: Double
    let timeZoneID: String?

    init(preset: PrayerLocation) {
        title = preset.name
        details = "Saved city"
        displayName = preset.name
        latitude = preset.latitude
        longitude = preset.longitude
        timeZoneID = preset.timeZoneID
    }

    init?(mark: CLPlacemark, title: String?, timeZoneID: String? = nil) {
        guard let coordinate = mark.location?.coordinate,
              CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        let chosen = PlaceName.cleaned(title) ?? PlaceName.cityAndState(mark)
        guard let chosen else { return nil }
        self.title = chosen
        details = PlaceName.details(mark)
        displayName = PlaceName.cityAndState(mark, fallback: chosen) ?? chosen
        latitude = coordinate.latitude
        longitude = coordinate.longitude
        self.timeZoneID = timeZoneID ?? mark.timeZone?.identifier
    }

    func prayerLocation(zone: String) -> PrayerLocation {
        .init(name: displayName, latitude: latitude, longitude: longitude, timeZoneID: zone)
    }
}

@MainActor
final class PlaceSearchService: ObservableObject {
    @Published private(set) var results: [PlaceSearchResult] = []
    @Published private(set) var searching = false
    @Published private(set) var message = ""
    private let geocoder = CLGeocoder()
    private var currentSearch: MKLocalSearch?
    private var revision = UUID()

    func cancel() {
        revision = UUID()
        currentSearch?.cancel()
        currentSearch = nil
        geocoder.cancelGeocode()
        searching = false
    }

    func clear() {
        cancel()
        results = []
        message = ""
    }

    func search(_ raw: String, near: PrayerLocation?) async {
        clear()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        searching = true
        let token = revision
        defer {
            if revision == token {
                searching = false
                currentSearch = nil
            }
        }
        var resolved: [PlaceSearchResult] = []
        // Search the user's location as a regional hint, not a hard boundary.
        let request = MKLocalSearch.Request()
        let isIndianPIN = query.count == 6 && query.allSatisfy(\.isNumber) &&
            (Locale.current.region?.identifier == "IN" || TimeZone.current.identifier == "Asia/Kolkata")
        request.naturalLanguageQuery = isIndianPIN ? query + ", India" : query
        request.resultTypes = [.address, .pointOfInterest]
        if let near {
            request.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: near.latitude, longitude: near.longitude),
                latitudinalMeters: 100_000, longitudinalMeters: 100_000
            )
        }

        // Postal-code geocoding first, because map searches may also return
        // points of interest that happen to contain the same digits.
        if isIndianPIN {
            let address = request.naturalLanguageQuery ?? query
            if let marks = try? await geocoder.geocodeAddressString(address, in: nil, preferredLocale: Locale(identifier: "en")) {
                guard revision == token, !Task.isCancelled else { return }
                resolved = marks.compactMap { PlaceSearchResult(mark: $0, title: nil) }
            }
        }
        guard revision == token, !Task.isCancelled else { return }
        if resolved.isEmpty {
            let search = MKLocalSearch(request: request)
            currentSearch = search
            if let response = try? await search.start() {
                guard revision == token, !Task.isCancelled else { return }
                resolved = response.mapItems.compactMap {
                    PlaceSearchResult(mark: $0.placemark, title: $0.name, timeZoneID: $0.timeZone?.identifier)
                }
            }
        }
        guard revision == token, !Task.isCancelled else { return }

        // A forward-geocode fallback helps with small towns and non-Indian postcodes.
        if resolved.isEmpty && !isIndianPIN {
            let address = request.naturalLanguageQuery ?? query
            if let marks = try? await geocoder.geocodeAddressString(address, in: nil, preferredLocale: Locale(identifier: "en")) {
                guard revision == token, !Task.isCancelled else { return }
                resolved = marks.compactMap { PlaceSearchResult(mark: $0, title: nil) }
            }
        }
        guard revision == token, !Task.isCancelled else { return }
        if resolved.isEmpty {
            resolved = PrayerLocation.presets.filter {
                $0.name.localizedCaseInsensitiveContains(query)
            }.map { PlaceSearchResult(preset: $0) }
            message = resolved.isEmpty
                ? "No places found. Check your connection or try a city, PIN code or landmark with its state or country."
                : "Showing offline saved cities."
        }
        var seen = Set<String>()
        results = Array(resolved.filter {
            let key = "\($0.title)-\($0.latitude)-\($0.longitude)"
            return seen.insert(key).inserted
        }.prefix(20))
    }

    // Never assume the phone's time zone for a manually selected remote city.
    func resolve(_ place: PlaceSearchResult) async -> PrayerLocation? {
        if let zone = place.timeZoneID, TimeZone(identifier: zone) != nil {
            return place.prayerLocation(zone: zone)
        }
        searching = true
        let token = revision
        defer { if revision == token { searching = false } }
        let point = CLLocation(latitude: place.latitude, longitude: place.longitude)
        let marks = try? await geocoder.reverseGeocodeLocation(point, preferredLocale: Locale(identifier: "en"))
        guard revision == token, !Task.isCancelled else { return nil }
        guard let zone = marks?.first?.timeZone?.identifier, TimeZone(identifier: zone) != nil else {
            message = "The time zone could not be verified. Try again or choose a more specific place."
            return nil
        }
        return place.prayerLocation(zone: zone)
    }
}
