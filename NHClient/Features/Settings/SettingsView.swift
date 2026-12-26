import Nuke
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

public struct SettingsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var showStatusManager = false
    @State private var showImportPicker = false
    @State private var exportedBackupURL: URL?
    @State private var statusMessage: String?
    @State private var isWorking = false
    @State private var cacheSizeText = "Calculating…"

    public init() {}

    public var body: some View {
        @Bindable var bindableSettings = settings

        Form {
            Section("Account") {
                NavigationLink {
                    ApiKeySettingsView()
                } label: {
                    HStack {
                        Label("nhentai API Key", systemImage: "key.fill")
                        Spacer()
                        Text(settings.hasValidApiKey ? "Connected" : "Not Set")
                            .font(.caption)
                            .foregroundStyle(settings.hasValidApiKey ? .green : .secondary)
                    }
                }
            }

            Section("Appearance & Privacy") {
                Picker("Theme", selection: $bindableSettings.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }

                Picker("Title Display", selection: $bindableSettings.titleType) {
                    ForEach(TitleType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }

                Picker("App Icon Disguise", selection: Binding(
                    get: { AppIconManager.currentOption },
                    set: { newOption in
                        Task {
                            try? await AppIconManager.apply(newOption)
                            settings.selectedAppIconName = newOption.iconName
                        }
                    }
                )) {
                    ForEach(DisguiseIconOption.allCases) { option in
                        Label(option.displayName, systemImage: option.systemSymbol).tag(option)
                    }
                }

                Toggle("Hide Content in App Switcher", isOn: $bindableSettings.hideInAppSwitcher)
                Toggle("Require Face ID / Passcode", isOn: $bindableSettings.requireDeviceAuth)

                Button {
                    showStatusManager = true
                } label: {
                    Label("Manage Reading Statuses", systemImage: "tag.circle")
                }
            }

            Section("Navigation & Layout") {
                Toggle("Tap Screen Edges to Turn Pages", isOn: $bindableSettings.tapEdgeChangePage)

                Stepper("History Size: \(settings.maxHistorySize)", value: $bindableSettings.maxHistorySize, in: 0...100, step: 5)
                Stepper("Offscreen Prefetch: \(settings.offscreenPageLimit)", value: $bindableSettings.offscreenPageLimit, in: 1...20)

                NavigationLink {
                    ColumnSettingsView()
                } label: {
                    Label("Per-Screen Columns & Infinite Scroll", systemImage: "square.grid.2x2")
                }
            }

            Section("Images & Reader") {
                NavigationLink {
                    DataUsageSettingsView()
                } label: {
                    Label("Data Usage (Wi-Fi & Cellular)", systemImage: "antenna.radiowaves.left.and.right")
                }

                Picker("Reader Scroll Mode", selection: $bindableSettings.readerScrollMode) {
                    ForEach(ReaderScrollMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                Toggle("Right-to-Left Reading (RTL)", isOn: $bindableSettings.useRTL)
                Toggle("Show Gallery Titles", isOn: $bindableSettings.showTitles)
                Toggle("Keep Screen On While Reading", isOn: $bindableSettings.keepScreenOn)

                VStack(alignment: .leading) {
                    Text("Default Zoom: \(settings.defaultZoomPercent)%")
                    Slider(
                        value: Binding(
                            get: { Double(settings.defaultZoomPercent) },
                            set: { settings.defaultZoomPercent = Int($0 / 10) * 10 }
                        ),
                        in: 100...400,
                        step: 10
                    )
                }
            }

            Section("Search & Filtering") {
                Toggle("Keep Search History", isOn: $bindableSettings.keepSearchHistory)
                Toggle("Exact Tag Match", isOn: $bindableSettings.exactTagMatch)
                Toggle("Hide Galleries with Avoided Tags", isOn: $bindableSettings.removeAvoidedGalleries)
                Toggle("Ignore Global Filters in Single-Tag View", isOn: $bindableSettings.onlyTagMode)
                Stepper("Suggested Top Tags: \(settings.topTagLimit)", value: $bindableSettings.topTagLimit, in: 0...20)
            }

            Section("Backup & Tools") {
                Button {
                    runMetadataBackfill()
                } label: {
                    Label("Fetch Missing Local Metadata", systemImage: "arrow.triangle.2.circlepath.doc.on.clipboard")
                }
                .disabled(isWorking)

                Button {
                    exportBackup()
                } label: {
                    Label("Export Backup ZIP (NClientV3 Format)", systemImage: "square.and.arrow.up.on.square")
                }
                .disabled(isWorking)

                Button {
                    showImportPicker = true
                } label: {
                    Label("Import Backup ZIP (iOS / Android)", systemImage: "square.and.arrow.down.on.square")
                }
                .disabled(isWorking)

                Button {
                    UIPasteboard.general.string = settings.exportableSettingsSummary()
                    showStatus("Settings summary copied to clipboard")
                } label: {
                    Label("Copy Settings Summary", systemImage: "doc.on.doc")
                }
            }

            Section("Updates") {
                Toggle("Check for Updates on Startup", isOn: $bindableSettings.checkUpdateOnStartup)
                Toggle("Include Beta Releases", isOn: $bindableSettings.enableBetaUpdates)

                Button {
                    checkForUpdates()
                } label: {
                    Label("Check for Updates Now", systemImage: "arrow.down.circle")
                }
                .disabled(isWorking)
            }

            Section("Cache & Diagnostics") {
                Button(role: .destructive) {
                    clearImageCache()
                } label: {
                    HStack {
                        Label("Clear Image Cache", systemImage: "trash")
                        Spacer()
                        Text(cacheSizeText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Button(role: .destructive) {
                    clearCookies()
                } label: {
                    Label("Clear Cookies & Cloudflare Session", systemImage: "globe.badge.chevron.backward")
                }

                Button {
                    Task {
                        let logs = await AppLogger.shared.dumpLogs()
                        UIPasteboard.general.string = logs.isEmpty ? "No logs recorded yet." : logs
                        showStatus("Diagnostic logs copied to clipboard")
                    }
                } label: {
                    Label("Copy Diagnostic Logs", systemImage: "ladybug")
                }

                HStack {
                    Text("Version")
                    Spacer()
                    Text(appVersionString)
                        .foregroundStyle(.secondary)
                }
            }

            if let statusMessage {
                Section {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $showStatusManager) {
            StatusManagerView()
        }
        .sheet(item: Binding(
            get: { exportedBackupURL.map { BackupShareToken(url: $0) } },
            set: { exportedBackupURL = $0?.url }
        )) { token in
            ActivityShareSheet(items: [token.url])
        }
        .fileImporter(
            isPresented: $showImportPicker,
            allowedContentTypes: [UTType.zip],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                importBackup(from: url)
            case .failure(let error):
                showStatus("Import cancelled: \(error.localizedDescription)")
            }
        }
        .onAppear {
            refreshCacheSize()
        }
    }

    private var appVersionString: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    private func refreshCacheSize() {
        Task {
            let bytes: Int = await Task.detached(priority: .utility) {
                (ImagePipeline.shared.configuration.dataCache as? DataCache)?.totalSize ?? 0
            }.value
            cacheSizeText = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        }
    }

    private func clearImageCache() {
        ImagePipeline.shared.cache.removeAll()
        ImagePipeline.shared.configuration.dataCache?.removeAll()
        refreshCacheSize()
        showStatus("Image cache cleared")
    }

    private func clearCookies() {
        if let cookies = HTTPCookieStorage.shared.cookies {
            for cookie in cookies {
                HTTPCookieStorage.shared.deleteCookie(cookie)
            }
        }
        WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: .distantPast
        ) {}
        showStatus("Cookies and WebView session cleared")
    }

    private func runMetadataBackfill() {
        isWorking = true
        showStatus("Fetching missing metadata for downloaded galleries…")
        Task {
            let count = await container.metadataBackfill.backfillMissingMetadata(host: settings.siteHost)
            container.downloadManager.refreshLocalLibrary()
            showStatus("Updated metadata for \(count) local galleries")
            isWorking = false
        }
    }

    private func exportBackup() {
        isWorking = true
        let snapshot = settings.snapshotDictionary()
        Task {
            do {
                let url = try await container.backupService.exportBackup(settingsSnapshot: snapshot)
                exportedBackupURL = url
                showStatus("Backup saved to Files › NHClient › Backups")
            } catch {
                showStatus("Export failed: \(error.localizedDescription)")
            }
            isWorking = false
        }
    }

    private func importBackup(from url: URL) {
        isWorking = true
        Task {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let count = try await container.backupService.importBackup(from: url)
                await container.refreshCachedMetadata()
                showStatus("Imported \(count) database records successfully")
            } catch {
                showStatus("Import failed: \(error.localizedDescription)")
            }
            isWorking = false
        }
    }

    private func checkForUpdates() {
        isWorking = true
        Task {
            if let release = await container.updateChecker.checkForUpdate(includeBeta: settings.enableBetaUpdates) {
                container.availableUpdate = release
                showStatus("Update \(release.tagName) available")
            } else {
                showStatus("You are running the latest version.")
            }
            isWorking = false
        }
    }

    private func showStatus(_ msg: String) {
        statusMessage = msg
    }
}

private struct BackupShareToken: Identifiable {
    let id = UUID()
    let url: URL
}

public struct ColumnSettingsView: View {
    @Environment(AppSettings.self) private var settings

    public init() {}

    public var body: some View {
        @Bindable var s = settings
        Form {
            Section("Browse / Main") {
                Stepper("Portrait Columns: \(s.colPortMain)", value: $s.colPortMain, in: 1...4)
                Stepper("Landscape Columns: \(s.colLandMain)", value: $s.colLandMain, in: 1...4)
                Toggle("Infinite Scroll", isOn: $s.infiniteScrollMain)
            }
            Section("Downloads") {
                Stepper("Portrait Columns: \(s.colPortDownload)", value: $s.colPortDownload, in: 1...4)
                Stepper("Landscape Columns: \(s.colLandDownload)", value: $s.colLandDownload, in: 1...4)
            }
            Section("Favorites") {
                Stepper("Portrait Columns: \(s.colPortFavorite)", value: $s.colPortFavorite, in: 1...4)
                Stepper("Landscape Columns: \(s.colLandFavorite)", value: $s.colLandFavorite, in: 1...4)
                Toggle("Infinite Scroll", isOn: $s.infiniteScrollFavorite)
            }
            Section("History") {
                Stepper("Portrait Columns: \(s.colPortHistory)", value: $s.colPortHistory, in: 1...4)
                Stepper("Landscape Columns: \(s.colLandHistory)", value: $s.colLandHistory, in: 1...4)
            }
            Section("Statuses") {
                Stepper("Portrait Columns: \(s.colPortStatus)", value: $s.colPortStatus, in: 1...4)
                Stepper("Landscape Columns: \(s.colLandStatus)", value: $s.colLandStatus, in: 1...4)
            }
        }
        .navigationTitle("Columns & Scroll")
        .navigationBarTitleDisplayMode(.inline)
    }
}

public struct DataUsageSettingsView: View {
    @Environment(AppSettings.self) private var settings

    public init() {}

    public var body: some View {
        @Bindable var s = settings
        Form {
            Section("On Wi-Fi") {
                Picker("Image Quality", selection: $s.wifiUsage) {
                    ForEach(DataUsageType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .pickerStyle(.inline)
            }

            Section("On Cellular") {
                Picker("Image Quality", selection: $s.cellularUsage) {
                    ForEach(DataUsageType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .pickerStyle(.inline)
            }
        }
        .navigationTitle("Data Usage")
        .navigationBarTitleDisplayMode(.inline)
    }
}
