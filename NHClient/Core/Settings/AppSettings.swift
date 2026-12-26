import Foundation
import Observation
import SwiftUI

public actor AppLogger {
    public static let shared = AppLogger()

    private var entries: [String] = []
    private let maxEntries = 500
    private let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    public func log(_ level: String, _ message: String) {
        let line = "[\(formatter.string(from: Date()))] [\(level)] \(message)"
        entries.append(line)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
    }

    public func debug(_ message: String) { log("DEBUG", message) }
    public func info(_ message: String) { log("INFO", message) }
    public func warning(_ message: String) { log("WARN", message) }
    public func error(_ message: String) { log("ERROR", message) }

    public func dumpLogs() -> String {
        entries.joined(separator: "\n")
    }

    public func clear() {
        entries.removeAll()
    }
}

@MainActor
@Observable
public final class AppSettings {
    private let defaults: UserDefaults

    // MARK: Global
    public var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }
    public var siteHost: String {
        didSet { defaults.set(siteHost, forKey: Keys.siteHost) }
    }
    public var titleType: TitleType {
        didSet { defaults.set(titleType.rawValue, forKey: Keys.titleType) }
    }
    public var hideInAppSwitcher: Bool {
        didSet { defaults.set(hideInAppSwitcher, forKey: Keys.hideInAppSwitcher) }
    }
    public var requireDeviceAuth: Bool {
        didSet { defaults.set(requireDeviceAuth, forKey: Keys.requireDeviceAuth) }
    }
    public var selectedAppIconName: String? {
        didSet { defaults.set(selectedAppIconName, forKey: Keys.selectedAppIconName) }
    }
    public var maxNotifications: Int {
        didSet { defaults.set(maxNotifications, forKey: Keys.maxNotifications) }
    }

    // MARK: Navigation & Columns
    public var tapEdgeChangePage: Bool {
        didSet { defaults.set(tapEdgeChangePage, forKey: Keys.tapEdgeChangePage) }
    }
    public var maxHistorySize: Int {
        didSet { defaults.set(maxHistorySize, forKey: Keys.maxHistorySize) }
    }
    public var offscreenPageLimit: Int {
        didSet { defaults.set(offscreenPageLimit, forKey: Keys.offscreenPageLimit) }
    }
    public var colPortMain: Int {
        didSet { defaults.set(colPortMain, forKey: Keys.colPortMain) }
    }
    public var colLandMain: Int {
        didSet { defaults.set(colLandMain, forKey: Keys.colLandMain) }
    }
    public var infiniteScrollMain: Bool {
        didSet { defaults.set(infiniteScrollMain, forKey: Keys.infiniteScrollMain) }
    }
    public var colPortDownload: Int {
        didSet { defaults.set(colPortDownload, forKey: Keys.colPortDownload) }
    }
    public var colLandDownload: Int {
        didSet { defaults.set(colLandDownload, forKey: Keys.colLandDownload) }
    }
    public var colPortFavorite: Int {
        didSet { defaults.set(colPortFavorite, forKey: Keys.colPortFavorite) }
    }
    public var colLandFavorite: Int {
        didSet { defaults.set(colLandFavorite, forKey: Keys.colLandFavorite) }
    }
    public var infiniteScrollFavorite: Bool {
        didSet { defaults.set(infiniteScrollFavorite, forKey: Keys.infiniteScrollFavorite) }
    }
    public var colPortHistory: Int {
        didSet { defaults.set(colPortHistory, forKey: Keys.colPortHistory) }
    }
    public var colLandHistory: Int {
        didSet { defaults.set(colLandHistory, forKey: Keys.colLandHistory) }
    }
    public var colPortStatus: Int {
        didSet { defaults.set(colPortStatus, forKey: Keys.colPortStatus) }
    }
    public var colLandStatus: Int {
        didSet { defaults.set(colLandStatus, forKey: Keys.colLandStatus) }
    }
    public var galleryColumnCount: Int {
        didSet { defaults.set(galleryColumnCount, forKey: Keys.galleryColumnCount) }
    }

    // MARK: Images & Reader
    public var wifiUsage: DataUsageType {
        didSet { defaults.set(wifiUsage.rawValue, forKey: Keys.wifiUsage) }
    }
    public var cellularUsage: DataUsageType {
        didSet { defaults.set(cellularUsage.rawValue, forKey: Keys.cellularUsage) }
    }
    public var useRTL: Bool {
        didSet { defaults.set(useRTL, forKey: Keys.useRTL) }
    }
    public var showTitles: Bool {
        didSet { defaults.set(showTitles, forKey: Keys.showTitles) }
    }
    public var zoomOneColumn: Bool {
        didSet { defaults.set(zoomOneColumn, forKey: Keys.zoomOneColumn) }
    }
    public var defaultZoomPercent: Int {
        didSet { defaults.set(defaultZoomPercent, forKey: Keys.defaultZoomPercent) }
    }
    public var readerScrollMode: ReaderScrollMode {
        didSet { defaults.set(readerScrollMode.rawValue, forKey: Keys.readerScrollMode) }
    }
    public var keepScreenOn: Bool {
        didSet { defaults.set(keepScreenOn, forKey: Keys.keepScreenOn) }
    }

    // MARK: Search & Filtering
    public var sortType: SortType {
        didSet { defaults.set(sortType.rawValue, forKey: Keys.sortType) }
    }
    public var onlyLanguage: Language {
        didSet { defaults.set(onlyLanguage.rawValue, forKey: Keys.onlyLanguage) }
    }
    public var keepSearchHistory: Bool {
        didSet { defaults.set(keepSearchHistory, forKey: Keys.keepSearchHistory) }
    }
    public var exactTagMatch: Bool {
        didSet { defaults.set(exactTagMatch, forKey: Keys.exactTagMatch) }
    }
    public var removeAvoidedGalleries: Bool {
        didSet { defaults.set(removeAvoidedGalleries, forKey: Keys.removeAvoidedGalleries) }
    }
    public var onlyTagMode: Bool {
        didSet { defaults.set(onlyTagMode, forKey: Keys.onlyTagMode) }
    }
    public var topTagLimit: Int {
        didSet { defaults.set(topTagLimit, forKey: Keys.topTagLimit) }
    }
    public var tagMinCount: Int {
        didSet { defaults.set(tagMinCount, forKey: Keys.tagMinCount) }
    }
    public var tagSortByName: Bool {
        didSet { defaults.set(tagSortByName, forKey: Keys.tagSortByName) }
    }
    public var localSortType: LocalSortType {
        didSet {
            if let data = try? JSONEncoder().encode(localSortType) {
                defaults.set(data, forKey: Keys.localSortType)
            }
        }
    }
    public var searchHistory: [String] {
        didSet { defaults.set(searchHistory, forKey: Keys.searchHistory) }
    }

    // MARK: Updates & Sync
    public var checkUpdateOnStartup: Bool {
        didSet { defaults.set(checkUpdateOnStartup, forKey: Keys.checkUpdateOnStartup) }
    }
    public var enableBetaUpdates: Bool {
        didSet { defaults.set(enableBetaUpdates, forKey: Keys.enableBetaUpdates) }
    }
    public var lastTagSyncDate: Date? {
        didSet { defaults.set(lastTagSyncDate?.timeIntervalSince1970, forKey: Keys.lastTagSyncDate) }
    }
    public var lastTagVersion: Int {
        didSet { defaults.set(lastTagVersion, forKey: Keys.lastTagVersion) }
    }
    public var hasValidApiKey: Bool = false

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        self.siteHost = defaults.string(forKey: Keys.siteHost) ?? "nhentai.net"
        self.titleType = TitleType(rawValue: defaults.string(forKey: Keys.titleType) ?? "") ?? .pretty
        self.hideInAppSwitcher = defaults.object(forKey: Keys.hideInAppSwitcher) as? Bool ?? true
        self.requireDeviceAuth = defaults.bool(forKey: Keys.requireDeviceAuth)
        self.selectedAppIconName = defaults.string(forKey: Keys.selectedAppIconName)
        self.maxNotifications = defaults.object(forKey: Keys.maxNotifications) as? Int ?? 25

        self.tapEdgeChangePage = defaults.object(forKey: Keys.tapEdgeChangePage) as? Bool ?? true
        self.maxHistorySize = defaults.object(forKey: Keys.maxHistorySize) as? Int ?? 25
        self.offscreenPageLimit = defaults.object(forKey: Keys.offscreenPageLimit) as? Int ?? 5
        self.colPortMain = defaults.object(forKey: Keys.colPortMain) as? Int ?? 2
        self.colLandMain = defaults.object(forKey: Keys.colLandMain) as? Int ?? 4
        self.infiniteScrollMain = defaults.bool(forKey: Keys.infiniteScrollMain)
        self.colPortDownload = defaults.object(forKey: Keys.colPortDownload) as? Int ?? 2
        self.colLandDownload = defaults.object(forKey: Keys.colLandDownload) as? Int ?? 4
        self.colPortFavorite = defaults.object(forKey: Keys.colPortFavorite) as? Int ?? 2
        self.colLandFavorite = defaults.object(forKey: Keys.colLandFavorite) as? Int ?? 4
        self.infiniteScrollFavorite = defaults.bool(forKey: Keys.infiniteScrollFavorite)
        self.colPortHistory = defaults.object(forKey: Keys.colPortHistory) as? Int ?? 2
        self.colLandHistory = defaults.object(forKey: Keys.colLandHistory) as? Int ?? 4
        self.colPortStatus = defaults.object(forKey: Keys.colPortStatus) as? Int ?? 2
        self.colLandStatus = defaults.object(forKey: Keys.colLandStatus) as? Int ?? 4
        self.galleryColumnCount = defaults.object(forKey: Keys.galleryColumnCount) as? Int ?? 2

        self.wifiUsage = DataUsageType(rawValue: defaults.object(forKey: Keys.wifiUsage) as? Int ?? 2) ?? .full
        self.cellularUsage = DataUsageType(rawValue: defaults.object(forKey: Keys.cellularUsage) as? Int ?? 2) ?? .full
        self.useRTL = defaults.bool(forKey: Keys.useRTL)
        self.showTitles = defaults.object(forKey: Keys.showTitles) as? Bool ?? true
        self.zoomOneColumn = defaults.bool(forKey: Keys.zoomOneColumn)
        self.defaultZoomPercent = defaults.object(forKey: Keys.defaultZoomPercent) as? Int ?? 100
        self.readerScrollMode = ReaderScrollMode(rawValue: defaults.integer(forKey: Keys.readerScrollMode)) ?? .horizontal
        self.keepScreenOn = defaults.bool(forKey: Keys.keepScreenOn)

        self.sortType = SortType(rawValue: defaults.integer(forKey: Keys.sortType)) ?? .recentAllTime
        self.onlyLanguage = Language(rawValue: defaults.object(forKey: Keys.onlyLanguage) as? Int ?? Language.all.rawValue) ?? .all
        self.keepSearchHistory = defaults.object(forKey: Keys.keepSearchHistory) as? Bool ?? true
        self.exactTagMatch = defaults.bool(forKey: Keys.exactTagMatch)
        self.removeAvoidedGalleries = defaults.object(forKey: Keys.removeAvoidedGalleries) as? Bool ?? true
        self.onlyTagMode = defaults.object(forKey: Keys.onlyTagMode) as? Bool ?? true
        self.topTagLimit = defaults.object(forKey: Keys.topTagLimit) as? Int ?? 10
        self.tagMinCount = defaults.object(forKey: Keys.tagMinCount) as? Int ?? 20
        self.tagSortByName = defaults.bool(forKey: Keys.tagSortByName)
        if let data = defaults.data(forKey: Keys.localSortType),
           let decoded = try? JSONDecoder().decode(LocalSortType.self, from: data) {
            self.localSortType = decoded
        } else {
            self.localSortType = LocalSortType()
        }
        self.searchHistory = defaults.stringArray(forKey: Keys.searchHistory) ?? []

        self.checkUpdateOnStartup = defaults.object(forKey: Keys.checkUpdateOnStartup) as? Bool ?? true
        self.enableBetaUpdates = defaults.bool(forKey: Keys.enableBetaUpdates)
        if let ts = defaults.object(forKey: Keys.lastTagSyncDate) as? TimeInterval {
            self.lastTagSyncDate = Date(timeIntervalSince1970: ts)
        } else {
            self.lastTagSyncDate = nil
        }
        self.lastTagVersion = defaults.object(forKey: Keys.lastTagVersion) as? Int ?? -1
    }

    public func addSearchHistory(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard keepSearchHistory, !trimmed.isEmpty else { return }
        var updated = searchHistory.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        updated.insert(trimmed, at: 0)
        if updated.count > 30 { updated = Array(updated.prefix(30)) }
        searchHistory = updated
    }

    public func removeSearchHistory(_ query: String) {
        searchHistory.removeAll { $0 == query }
    }

    public func exportableSettingsSummary() -> String {
        """
        Theme: \(theme.displayName)
        Title Type: \(titleType.displayName)
        Sort: \(sortType.displayName)
        Language: \(onlyLanguage.displayName)
        Columns (Main/DL/Fav/Hist/Status): \(colPortMain)/\(colPortDownload)/\(colPortFavorite)/\(colPortHistory)/\(colPortStatus)
        Infinite Scroll (Main/Fav): \(infiniteScrollMain)/\(infiniteScrollFavorite)
        Data Usage (Wi-Fi/Cellular): \(wifiUsage.displayName)/\(cellularUsage.displayName)
        RTL: \(useRTL), Offscreen Limit: \(offscreenPageLimit), Default Zoom: \(defaultZoomPercent)%
        Remove Avoided: \(removeAvoidedGalleries), Exact Tag Match: \(exactTagMatch)
        """
    }

    public func snapshotDictionary() -> [String: BackupSettingValue] {
        [
            Keys.theme: .string(theme.rawValue),
            Keys.siteHost: .string(siteHost),
            Keys.titleType: .string(titleType.rawValue),
            Keys.hideInAppSwitcher: .bool(hideInAppSwitcher),
            Keys.requireDeviceAuth: .bool(requireDeviceAuth),
            Keys.tapEdgeChangePage: .bool(tapEdgeChangePage),
            Keys.maxHistorySize: .int(maxHistorySize),
            Keys.offscreenPageLimit: .int(offscreenPageLimit),
            Keys.colPortMain: .int(colPortMain),
            Keys.colLandMain: .int(colLandMain),
            Keys.infiniteScrollMain: .bool(infiniteScrollMain),
            Keys.colPortDownload: .int(colPortDownload),
            Keys.colLandDownload: .int(colLandDownload),
            Keys.colPortFavorite: .int(colPortFavorite),
            Keys.colLandFavorite: .int(colLandFavorite),
            Keys.infiniteScrollFavorite: .bool(infiniteScrollFavorite),
            Keys.colPortHistory: .int(colPortHistory),
            Keys.colLandHistory: .int(colLandHistory),
            Keys.colPortStatus: .int(colPortStatus),
            Keys.colLandStatus: .int(colLandStatus),
            Keys.galleryColumnCount: .int(galleryColumnCount),
            Keys.wifiUsage: .int(wifiUsage.rawValue),
            Keys.cellularUsage: .int(cellularUsage.rawValue),
            Keys.useRTL: .bool(useRTL),
            Keys.showTitles: .bool(showTitles),
            Keys.zoomOneColumn: .bool(zoomOneColumn),
            Keys.defaultZoomPercent: .int(defaultZoomPercent),
            Keys.readerScrollMode: .int(readerScrollMode.rawValue),
            Keys.keepScreenOn: .bool(keepScreenOn),
            Keys.sortType: .int(sortType.rawValue),
            Keys.onlyLanguage: .int(onlyLanguage.rawValue),
            Keys.keepSearchHistory: .bool(keepSearchHistory),
            Keys.exactTagMatch: .bool(exactTagMatch),
            Keys.removeAvoidedGalleries: .bool(removeAvoidedGalleries),
            Keys.onlyTagMode: .bool(onlyTagMode),
            Keys.topTagLimit: .int(topTagLimit),
            Keys.tagMinCount: .int(tagMinCount),
            Keys.tagSortByName: .bool(tagSortByName),
            Keys.checkUpdateOnStartup: .bool(checkUpdateOnStartup),
            Keys.enableBetaUpdates: .bool(enableBetaUpdates)
        ]
    }

    private enum Keys {
        static let theme = "nhclient.theme"
        static let siteHost = "nhclient.siteHost"
        static let titleType = "nhclient.titleType"
        static let hideInAppSwitcher = "nhclient.hideInAppSwitcher"
        static let requireDeviceAuth = "nhclient.requireDeviceAuth"
        static let selectedAppIconName = "nhclient.selectedAppIconName"
        static let maxNotifications = "nhclient.maxNotifications"
        static let tapEdgeChangePage = "nhclient.tapEdgeChangePage"
        static let maxHistorySize = "nhclient.maxHistorySize"
        static let offscreenPageLimit = "nhclient.offscreenPageLimit"
        static let colPortMain = "nhclient.colPortMain"
        static let colLandMain = "nhclient.colLandMain"
        static let infiniteScrollMain = "nhclient.infiniteScrollMain"
        static let colPortDownload = "nhclient.colPortDownload"
        static let colLandDownload = "nhclient.colLandDownload"
        static let colPortFavorite = "nhclient.colPortFavorite"
        static let colLandFavorite = "nhclient.colLandFavorite"
        static let infiniteScrollFavorite = "nhclient.infiniteScrollFavorite"
        static let colPortHistory = "nhclient.colPortHistory"
        static let colLandHistory = "nhclient.colLandHistory"
        static let colPortStatus = "nhclient.colPortStatus"
        static let colLandStatus = "nhclient.colLandStatus"
        static let galleryColumnCount = "nhclient.galleryColumnCount"
        static let wifiUsage = "nhclient.wifiUsage"
        static let cellularUsage = "nhclient.cellularUsage"
        static let useRTL = "nhclient.useRTL"
        static let showTitles = "nhclient.showTitles"
        static let zoomOneColumn = "nhclient.zoomOneColumn"
        static let defaultZoomPercent = "nhclient.defaultZoomPercent"
        static let readerScrollMode = "nhclient.readerScrollMode"
        static let keepScreenOn = "nhclient.keepScreenOn"
        static let sortType = "nhclient.sortType"
        static let onlyLanguage = "nhclient.onlyLanguage"
        static let keepSearchHistory = "nhclient.keepSearchHistory"
        static let exactTagMatch = "nhclient.exactTagMatch"
        static let removeAvoidedGalleries = "nhclient.removeAvoidedGalleries"
        static let onlyTagMode = "nhclient.onlyTagMode"
        static let topTagLimit = "nhclient.topTagLimit"
        static let tagMinCount = "nhclient.tagMinCount"
        static let tagSortByName = "nhclient.tagSortByName"
        static let localSortType = "nhclient.localSortType"
        static let searchHistory = "nhclient.searchHistory"
        static let checkUpdateOnStartup = "nhclient.checkUpdateOnStartup"
        static let enableBetaUpdates = "nhclient.enableBetaUpdates"
        static let lastTagSyncDate = "nhclient.lastTagSyncDate"
        static let lastTagVersion = "nhclient.lastTagVersion"
    }
}
