
import SwiftUI

@main
struct ContinentalSecurityAssistantApp: App {

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {

    @State private var registrationMessage =
        "This iPhone has not been registered."

    @State private var isRegistered = false

    @State private var showConsentConfirmation = false

    @AppStorage("location_sharing_enabled")
    private var locationSharingEnabled = false

    @State private var deviceID: Int?

    var body: some View {

        NavigationStack {

            VStack(alignment: .leading, spacing: 22) {

                VStack(alignment: .leading, spacing: 8) {

                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 42))
                        .foregroundStyle(.blue)

                    Text("Continental Security Assistant")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("Device registration and location protection")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {

                    Text("Device registration")
                        .font(.headline)

                    Text(registrationMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if let deviceID = deviceID {
                        Text("Device ID: \(deviceID)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        registerDevice()
                    } label: {
                        Label(
                            "Register this iPhone",
                            systemImage: "iphone.and.arrow.right.inward"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isRegistered)
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {

                    Text("Location sharing")
                        .font(.headline)

                    HStack {
                        Image(
                            systemName: locationSharingEnabled
                            ? "location.fill"
                            : "location.slash"
                        )

                        Text(
                            locationSharingEnabled
                            ? "Location sharing enabled"
                            : "Location sharing disabled"
                        )
                    }
                    .foregroundStyle(
                        locationSharingEnabled ? .green : .secondary
                    )

                    Text(
                        "When enabled, the app can send significant " +
                        "location changes to the security server."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Button {
                        showConsentConfirmation = true
                    } label: {
                        Label(
                            "Enable location sharing",
                            systemImage: "location.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!isRegistered || locationSharingEnabled)

                    Button(role: .destructive) {
                        LocationMonitor.shared.disableLocationSharing()
                        locationSharingEnabled = false
                    } label: {
                        Label(
                            "Stop location sharing",
                            systemImage: "location.slash"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(!locationSharingEnabled)
                }

                Spacer()

                Text("Location permissions can be changed at any time in iPhone Settings.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("Security Assistant")
            .navigationBarTitleDisplayMode(.inline)
            .alert(
                "Enable location sharing?",
                isPresented: $showConsentConfirmation
            ) {
                Button("Cancel", role: .cancel) {}

                Button("I Consent") {
                    LocationMonitor.shared.enableLocationSharing()
                }
            } message: {
                Text(
                    "Your iPhone will share significant location " +
                    "changes with the Continental Security Assistant server. " +
                    "You can stop sharing at any time."
                )
            }
            .onAppear {
                restoreRegistration()
            }
        }
    }

    private func registerDevice() {

        registrationMessage = "Registering this iPhone..."

        DeviceRegistration.shared.register { result in

            switch result {

            case .success(let registration):

                isRegistered = true
                deviceID = registration.deviceID

                registrationMessage = registration.message

            case .failure(let error):

                registrationMessage =
                    "Registration failed: \(error.localizedDescription)"
            }
        }
    }

    private func restoreRegistration() {

        if let token = DeviceTokenStore.shared.retrieve() {

            LocationMonitor.shared.configure(
                deviceToken: token
            )

            isRegistered = true
            deviceID = DeviceRegistration.shared.savedDeviceID()

            registrationMessage = "This iPhone is registered."
        }
    }
}
