
import Foundation

final class DeviceRegistration {

    static let shared = DeviceRegistration()

    private let registerURL =
        "https://erp360.4cz.co.za/security-assistant/api/register.php"

    private let deviceUIDKey = "continental_asa_ios_device_uid_v2"
    private let deviceIDKey = "continental_asa_ios_device_id"

    private init() {}

    private struct RegistrationRequest: Encodable {
        let device_uid: String
        let platform: String
        let device_name: String
        let platform_version: String
        let app_version: String
    }

    private struct RegistrationResponse: Decodable {
        let registered: Bool
        let device_id: Int
        let device_token: String
    }

    struct RegistrationResult {
        let deviceID: Int
        let message: String
    }

    enum RegistrationError: LocalizedError {
        case invalidURL
        case invalidResponse
        case serverError(String)
        case tokenStorageFailed

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid registration server URL."
            case .invalidResponse:
                return "The server returned an invalid registration response."
            case .serverError(let message):
                return message
            case .tokenStorageFailed:
                return "Could not securely save the device token."
            }
        }
    }

    // Creates and retains one stable device UID.
    private func getDeviceUID() -> String {

        if let existingUID = UserDefaults.standard.string(
            forKey: deviceUIDKey
        ) {
            return existingUID
        }

        let newUID = UUID().uuidString

        UserDefaults.standard.set(
            newUID,
            forKey: deviceUIDKey
        )

        return newUID
    }

    // Register this iPhone with the existing PHP backend.
    func register(
        completion: @escaping (Result<RegistrationResult, Error>) -> Void
    ) {

        guard let url = URL(string: registerURL) else {
            completion(.failure(RegistrationError.invalidURL))
            return
        }

        let payload = RegistrationRequest(
            device_uid: getDeviceUID(),
            platform: "ios",
            device_name: "iPhone",
            platform_version: "iOS",
            app_version: "1.0.0"
        )

        var request = URLRequest(url: url)

        request.httpMethod = "POST"
        request.timeoutInterval = 30

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Accept"
        )

        do {
            request.httpBody = try JSONEncoder().encode(payload)
        } catch {
            completion(.failure(error))
            return
        }

        URLSession.shared.dataTask(with: request) {
            data, response, error in

            if let error = error {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
                return
            }

            guard let httpResponse = response as? HTTPURLResponse,
                  let data = data else {

                DispatchQueue.main.async {
                    completion(.failure(
                        RegistrationError.invalidResponse
                    ))
                }
                return
            }

            guard (200...299).contains(httpResponse.statusCode) else {

                let message = String(
                    data: data,
                    encoding: .utf8
                ) ?? "Registration server error."

                DispatchQueue.main.async {
                    completion(.failure(
                        RegistrationError.serverError(message)
                    ))
                }
                return
            }

            do {
                let result = try JSONDecoder().decode(
                    RegistrationResponse.self,
                    from: data
                )

                guard result.registered,
                      !result.device_token.isEmpty else {

                    throw RegistrationError.invalidResponse
                }

                // Store the API token securely in Apple's Keychain.
                guard DeviceTokenStore.shared.save(
                    token: result.device_token
                ) else {
                    throw RegistrationError.tokenStorageFailed
                }

                // Store the non-secret database device ID.
                UserDefaults.standard.set(
                    result.device_id,
                    forKey: self.deviceIDKey
                )

                // Make the token available to the location monitor.
                LocationMonitor.shared.configure(
                    deviceToken: result.device_token
                )

                DispatchQueue.main.async {
                    completion(.success(
                        RegistrationResult(
                            deviceID: result.device_id,
                            message: "iPhone registered successfully."
                        )
                    ))
                }

            } catch {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }

        }.resume()
    }

    func savedDeviceID() -> Int? {
        let id = UserDefaults.standard.integer(forKey: deviceIDKey)
        return id == 0 ? nil : id
    }
}
