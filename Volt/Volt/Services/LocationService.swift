import CoreLocation

final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isHome: Bool = true
    @Published private(set) var lastCoordinate: CLLocationCoordinate2D? = nil
    @Published private(set) var homeAddressString: String = "Loading…"
    @Published private(set) var currentAddressString: String = "Locating…"

    private(set) var homeCoordinate: CLLocationCoordinate2D
    private let locationManager = CLLocationManager()

    // Called when isHome flips; ViewModel triggers haptic here to keep UIKit out of services
    var onIsHomeChanged: (() -> Void)?

    init(homeCoordinate: CLLocationCoordinate2D) {
        self.homeCoordinate = homeCoordinate
        super.init()
        locationManager.delegate = self
    }

    func requestAuthorization() {
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
    }

    func setHomeCoordinate(_ coordinate: CLLocationCoordinate2D) {
        homeCoordinate = coordinate
        UserDefaults.standard.set(coordinate.latitude, forKey: "homeLat")
        UserDefaults.standard.set(coordinate.longitude, forKey: "homeLon")
        if let current = locationManager.location { checkGeofence(currentLocation: current) }
        reverseGeocodeHome()
    }

    func setHomeToCurrentLocation() {
        guard let coordinate = locationManager.location?.coordinate else { return }
        setHomeCoordinate(coordinate)
        refreshCurrentAddress()
    }

    func geocodeAndSetHome(_ address: String, completion: @escaping (Bool) -> Void) {
        CLGeocoder().geocodeAddressString(address) { [weak self] placemarks, _ in
            DispatchQueue.main.async {
                if let coordinate = placemarks?.first?.location?.coordinate {
                    self?.setHomeCoordinate(coordinate)
                    self?.homeAddressString = address
                    completion(true)
                } else {
                    completion(false)
                }
            }
        }
    }

    func refreshCurrentAddress() {
        guard let loc = locationManager.location else { return }
        CLGeocoder().reverseGeocodeLocation(loc) { [weak self] placemarks, _ in
            guard let p = placemarks?.first else { return }
            let addr = [p.subThoroughfare, p.thoroughfare, p.locality]
                .compactMap { $0 }.joined(separator: " ")
            DispatchQueue.main.async {
                self?.currentAddressString = addr.isEmpty ? "Unknown Area" : addr
            }
        }
    }

    var currentLocation: CLLocation? { locationManager.location }

    // MARK: - CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let current = locations.last else { return }
        lastCoordinate = current.coordinate
        checkGeofence(currentLocation: current)
    }

    // MARK: - Private

    private func checkGeofence(currentLocation: CLLocation) {
        let homeCL = CLLocation(latitude: homeCoordinate.latitude, longitude: homeCoordinate.longitude)
        let wasHome = isHome
        isHome = currentLocation.distance(from: homeCL) <= 100.0
        if wasHome != isHome { onIsHomeChanged?() }
    }

    private func reverseGeocodeHome() {
        let loc = CLLocation(latitude: homeCoordinate.latitude, longitude: homeCoordinate.longitude)
        CLGeocoder().reverseGeocodeLocation(loc) { [weak self] placemarks, _ in
            guard let p = placemarks?.first else { return }
            let addr = [p.subThoroughfare, p.thoroughfare, p.locality]
                .compactMap { $0 }.joined(separator: " ")
            DispatchQueue.main.async {
                self?.homeAddressString = addr.isEmpty ? "Unknown Location" : addr
            }
        }
    }
}
