
import Foundation
import CoreLocation

final class LocationMonitor: NSObject, CLLocationManagerDelegate {

    static let shared = LocationMonitor()

    private let manager = CLLocationManager()

    private let baseURL =
        "https://erp360.4cz.co.za/security-assistant/api"

    private let consentKey = "location_sharing_enabled"

    private var deviceToken: String?
    private var sharingEnabled = false

    private override init() {
        super.init()

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = kCLDistanceFilterNone

        sharingEnabled = UserDefaults.standard.bool(
            forKey: consentKey
        )
    }

    // Call after the user has registered the iPhone.
    // The token must come from the registration API.
    func configure(deviceToken: String) {
        self.deviceToken = deviceToken
    }

    // Call only after the user explicitly agrees to location sharing.
    func enableLocationSharing() {

        guard deviceToken != nil else {
            print("Location sharing failed: device is not registered.")
            return
        }

        updateServerConsent(enabled: true) { [weak self] success in

            guard let self = self else { return }

            guard success else {
                print("Could not save location consent on the server.")
                return
            }

            self.sharingEnabled = true

            UserDefaults.standard.set(
                true,
                forKey: self.consentKey
            )

            DispatchQueue.main.async {

                let status = self.manager.authorizationStatus

                switch status {

                case .notDetermined:
                    self.manager.requestAlwaysAuthorization()

                case .authorizedWhenInUse:
                    self.manager.requestAlwaysAuthorization()

                case .authorizedAlways:
                    self.startMonitoring()

                case .denied, .restricted:
                    print("Location permission is denied or restricted.")

                @unknown default:
                    print("Unknown location permission status.")
                }
            }
        }
    }

    // Stop monitoring and revoke consent.
    func disableLocationSharing() {

        sharingEnabled = false

        UserDefaults.standard.set(
            false,
            forKey: consentKey
        )

        manager.stopMonitoringSignificantLocationChanges()

        updateServerConsent(enabled: false) { success in
            print(
                success
                ? "Location sharing disabled."
                : "Local sharing stopped; server consent update failed."
            )
        }
    }

    private func startMonitoring() {

        guard sharingEnabled else { return }

        guard CLLocationManager.locationServicesEnabled() else {
            print("iPhone location services are disabled.")
            return
        }

        guard manager.authorizationStatus == .authorizedAlways else {
            print("Always location permission is required.")
            return
        }

        guard CLLocationManager.significantLocationChangeMonitoringAvailable() else {
            print("Significant location monitoring is unavailable.")
            return
        }

        manager.startMonitoringSignificantLocationChanges()

        print("Significant location monitoring started.")
    }

    // Called when iOS changes the location authorization.
    func locationManagerDidChangeAuthorization(
        _ manager: CLLocationManager
    ) {

        guard sharingEnabled else { return }

        if manager.authorizationStatus == .authorizedAlways {
            startMonitoring()
        } else {
            print("Always location permission has not been granted.")
        }
    }

    // Called by iOS when a significant location change is detected.
    func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {

        guard sharingEnabled else { return }

        guard let location = locations.last else { return }

        guard location.horizontalAccuracy >= 0 else { return }

        sendLocation(location)
    }

    func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {
        print("Location monitoring error: \(error.localizedDescription)")
    }

    private func sendLocation(_ location: CLLocation) {

        guard sharingEnabled, let token = deviceToken else {
            return
        }

        guard let url = URL(
            string: "\(baseURL)/location.php"
        ) else {
            return
        }

        var request = URLRequest(url: url)

        request.httpMethod = "POST"
        request.timeoutInterval = 30

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [
            .withInternetDateTime,
            .withFractionalSeconds
        ]

        let payload: [String: Any] = [
            "latitude": location.coordinate.latitude,
            "longitude": location.coordinate.longitude,
            "accuracy_m": location.horizontalAccuracy,
            "captured_at": formatter.string(from: location.timestamp),
        ]

        do {
            request.httpBody = try JSONSerialization.data(
                withJSONObject: payload
            )
        } catch {
            print("Could not encode location data: \(error)")
            return
        }

        URLSession.shared.dataTask(with: request) {
            data, response, error in

            if let error = error {
                print("Location upload failed: \(error.localizedDescription)")
                return
            }

            guard let httpResponse = response as? HTTPURLResponse else {
                print("Invalid server response.")
                return
            }

            if (200...299).contains(httpResponse.statusCode) {
                print("Location successfully uploaded.")
            } else {
                print("Location server returned HTTP \(httpResponse.statusCode).")

                if let data = data,
                   let responseText = String(data: data, encoding: .utf8) {
                    print(responseText)
                }
            }
        }.resume()
    }

    private func updateServerConsent(
        enabled: Bool,
        completion: @escaping (Bool) -> Void
    ) {

        guard let token = deviceToken else {
            completion(false)
            return
        }

        guard let url = URL(
            string: "\(baseURL)/location-consent.php"
        ) else {
            completion(false)
            return
        }

        var request = URLRequest(url: url)

        request.httpMethod = "POST"
        request.timeoutInterval = 30

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )

        request.httpBody = try? JSONSerialization.data(
            withJSONObject: ["enabled": enabled]
        )

        URLSession.shared.dataTask(with: request) {
            data, response, error in

            guard error == nil,
                  let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode)
            else {
                completion(false)
                return
            }

            completion(true)
        }.resume()
    }
}

