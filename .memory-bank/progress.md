# Progress

## Completed
- [x] **Phase 1 — Project Scaffold & CI**: `project.yml` (XcodeGen), `.gitignore`, `.github/workflows/build-ipa.yml`, `docs/apps.json`, `README.md`, and Asset Catalog icons (`AppIcon`, `AppIconCalculator`, `AppIconNotes`, `docs/icon.png`).
- [x] **Phase 2 — Liquid Glass Design System & Shell**: `Theme.swift`, `LiquidGlassComponents.swift`, `GalleryCardView.swift`, `AppContainer.swift`, `NHClientApp.swift`, `RootTabView.swift`, `AppLockManager.swift`.
- [x] **Phase 3 — Core Models, GRDB & API v2**: `Enums.swift`, `Tag.swift`, `Gallery.swift`, `UserData.swift`, `KeychainStore.swift`, `AppSettings.swift`, `AppDatabase.swift` (10 tables), `QueryBuilder.swift`, `NetworkPolicy.swift`, `CloudflareManager.swift`, `NHentaiAPI.swift`, `TagScrapeService.swift`.
- [x] **Phase 4 — Browse, Detail & Comments**: `FeedView.swift`, `GalleryDetailView.swift`, `DownloadRangeSheet.swift`, `CommentsSheetView.swift`, `StatusPickerSheet.swift`.
- [x] **Phase 5 — Full-Screen Liquid Glass Reader**: `ZoomablePageView.swift`, `ReaderView.swift`.
- [x] **Phase 6 — Search, Random & Library Hub**: `SearchView.swift`, `RandomView.swift`, `LibraryHubView.swift`, `DownloadsView.swift`, `FavoritesView.swift`, `TagFilterView.swift`, `StatusViewerView.swift`, `BookmarksAndHistoryView.swift`.
- [x] **Phase 7 — Downloads, Converters & Backup**: `LocalLibraryScanner.swift`, `DownloadManager.swift`, `ExportConverter.swift`, `MetadataBackfillService.swift`, `BackupService.swift`, `UpdateChecker.swift`.
- [x] **Phase 8 — Privacy, Settings, Tests & Docs**: `SettingsView.swift`, `ApiKeySettingsView.swift`, `NHClientTests.swift`, static Swift 6/JSON/YAML validation, `AGENTS.md`, `CHANGELOG.md` (1.1.0), `.memory-bank/`.

## Pending Verification (Requires GitHub Actions `macos-26` + iOS 26 Device)
- [ ] First GitHub Actions `macos-26` compilation & `xcodebuild test` run of `NHClientTests`.
- [ ] Unsigned `NHClient.ipa` sideload smoke test via SideStore / AltStore / LiveContainer / TrollStore.
- [ ] Live API v2 & Cloudflare `WKWebView` challenge verification against `nhentai.net`.
- [ ] Live Android `NClientV3` `Backup_*.zip` cross-import verification on device.
- [x] Updated `UpdateChecker` default `repositorySlug` to `loakuos/NHClient`.
