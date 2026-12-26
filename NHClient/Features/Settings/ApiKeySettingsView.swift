import SwiftUI

public struct ApiKeySettingsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var apiKeyInput = ""
    @State private var isValidating = false
    @State private var hasStoredKey = false
    @State private var statusBanner: String?
    @State private var showSafari = false

    public init() {}

    public var body: some View {
        Form {
            Section {
                HStack {
                    Image(systemName: statusIcon)
                        .foregroundStyle(statusColor)
                    Text(statusDescription)
                        .font(.subheadline)
                }
            } header: {
                Text("Status")
            }

            Section {
                SecureField("Paste nhentai API key", text: $apiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button {
                    validateAndSave()
                } label: {
                    HStack {
                        if isValidating {
                            ProgressView().controlSize(.small)
                        }
                        Text(isValidating ? "Validating…" : "Validate & Save API Key")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .disabled(isValidating || apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    showSafari = true
                } label: {
                    Label("Open nhentai API Keys Page", systemImage: "safari")
                }

                if hasStoredKey {
                    Button(role: .destructive) {
                        clearKey()
                    } label: {
                        Label("Remove Saved API Key", systemImage: "trash")
                    }
                    .disabled(isValidating)
                }
            } footer: {
                Text("Your API key is stored in the iOS Keychain and used exclusively for nhentai API v2 authentication (online favorites & syncing).")
            }

            if let statusBanner {
                Section {
                    Text(statusBanner)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("API Key")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSafari) {
            if let url = URL(string: "https://\(settings.siteHost)/user/settings#apikeys") {
                SafariSheetView(url: url)
            }
        }
        .task {
            if let existing = await container.keychain.getApiKey() {
                apiKeyInput = existing
                hasStoredKey = !existing.isEmpty
            }
            await container.refreshApiKeyStatus()
        }
    }

    private var statusIcon: String {
        if settings.hasValidApiKey { return "checkmark.seal.fill" }
        if hasStoredKey { return "exclamationmark.triangle.fill" }
        return "key.fill"
    }

    private var statusColor: Color {
        if settings.hasValidApiKey { return .green }
        if hasStoredKey { return .orange }
        return .secondary
    }

    private var statusDescription: String {
        if settings.hasValidApiKey { return "API key is saved and valid." }
        if hasStoredKey { return "Saved API key is invalid or expired." }
        return "No API key configured. Add one to access Online Favorites."
    }

    private func validateAndSave() {
        let key = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        isValidating = true
        statusBanner = nil
        Task {
            do {
                let valid = try await container.api.validateApiKey(key, host: settings.siteHost)
                await container.refreshApiKeyStatus()
                hasStoredKey = await container.keychain.hasApiKey()
                statusBanner = valid ? "API key validated and saved to Keychain." : "API key was rejected by the server."
            } catch {
                statusBanner = error.localizedDescription
            }
            isValidating = false
        }
    }

    private func clearKey() {
        Task {
            await container.keychain.clear()
            await container.refreshApiKeyStatus()
            apiKeyInput = ""
            hasStoredKey = false
            statusBanner = "API key removed."
        }
    }
}
