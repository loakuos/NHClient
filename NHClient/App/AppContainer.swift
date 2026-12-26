import Foundation
import Nuke
import Observation

@MainActor
@Observable
public final class AppContainer {
    public let settings: AppSettings
    public let database: AppDatabase
    public let keychain: KeychainStore
    public let cloudflare: CloudflareManager
    public let networkPolicy: NetworkPolicy
    public let api: NHentaiAPI
    public let downloadManager: DownloadManager
    public let exportConverter: ExportConverter
    public let metadataBackfill: MetadataBackfillService
    public let backupService: BackupService
    public let tagScrapeService: TagScrapeService
    public let updateChecker: UpdateChecker
    public let lockManager: AppLockManager

    public var statusColorMap: [Int: ReadingStatus] = [:]
    public var avoidedTagIds: Set<Int> = []
    public var avoidedTagNames: Set<String> = []
    public var availableUpdate: AppReleaseInfo?
    public var pendingDeepLink: DeepLinkTarget?

    public init() {
        if let dataCache = try? DataCache(name: "com.nhclient.ios.images") {
            var config = ImagePipeline.Configuration.withDataCache
            config.dataCache = dataCache
            ImagePipeline.shared = ImagePipeline(configuration: config)
        }
        let settings = AppSettings()
        let database: AppDatabase
        do {
            database = try AppDatabase.makeOnDisk()
        } catch {
            database = try! AppDatabase.makeInMemory()
        }
        let keychain = KeychainStore.shared
        let cloudflare = CloudflareManager()
        let networkPolicy = NetworkPolicy()
        let api = NHentaiAPI(database: database, keychain: keychain, cloudflare: cloudflare)
        let downloadManager = DownloadManager(database: database, api: api, settings: settings)
        let exportConverter = ExportConverter()
        let metadataBackfill = MetadataBackfillService(api: api)
        let backupService = BackupService(database: database)
        let tagScrapeService = TagScrapeService(database: database)
        let updateChecker = UpdateChecker()
        let lockManager = AppLockManager(requireAuth: settings.requireDeviceAuth)

        self.settings = settings
        self.database = database
        self.keychain = keychain
        self.cloudflare = cloudflare
        self.networkPolicy = networkPolicy
        self.api = api
        self.downloadManager = downloadManager
        self.exportConverter = exportConverter
        self.metadataBackfill = metadataBackfill
        self.backupService = backupService
        self.tagScrapeService = tagScrapeService
        self.updateChecker = updateChecker
        self.lockManager = lockManager
    }

    public func bootstrap() async {
        settings.hasValidApiKey = await keychain.isApiKeyValid()
        await refreshCachedMetadata()
        await downloadManager.restorePendingDownloads()

        Task {
            if let result = await tagScrapeService.syncIfNeeded(
                lastSyncDate: settings.lastTagSyncDate,
                lastVersion: settings.lastTagVersion
            ) {
                if result.synced {
                    settings.lastTagSyncDate = Date()
                    settings.lastTagVersion = result.newVersion
                }
            }
        }

        if settings.checkUpdateOnStartup {
            let includeBeta = settings.enableBetaUpdates
            Task {
                availableUpdate = await updateChecker.checkForUpdate(includeBeta: includeBeta)
            }
        }
    }

    public func refreshCachedMetadata() async {
        if let map = try? await database.fetchStatusColorMap() {
            statusColorMap = map
        }
        var avoided = (try? await database.fetchTags(status: .avoided)) ?? []
        avoided.append(contentsOf: (try? await database.fetchOnlineBlacklistedTags()) ?? [])
        avoidedTagIds = Set(avoided.map(\.id))
        avoidedTagNames = Set(avoided.map { $0.name.lowercased() })
    }

    public func refreshApiKeyStatus() async {
        settings.hasValidApiKey = await keychain.isApiKeyValid()
    }

    public func handleIncomingURL(_ url: URL) {
        if let target = QueryBuilder.parseDeepLink(url, hasValidApiKey: settings.hasValidApiKey) {
            pendingDeepLink = target
        }
    }
}
