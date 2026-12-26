# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Declarative XcodeGen configuration (`project.yml`) targeting iOS 26.0+ with Swift 6 strict concurrency, single-target sideload packaging, Files app integration (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`), and `nhclient://` custom URL scheme.
- GitHub Actions `macos-26` CI pipeline (`.github/workflows/build-ipa.yml`) for XcodeGen project generation, iOS 26 Simulator `NHClientTests` execution, unsigned `NHClient.ipa` packaging, GitHub Release publishing, and automatic AltStore/SideStore source updates (`docs/apps.json`).
- Asset catalog (`NHClient/Resources/Assets.xcassets`) with primary app icon, accent color, and alternate disguise icons (`AppIconCalculator`, `AppIconNotes`).
- iOS 26 Liquid Glass interface and navigation shell (`RootTabView` with `.tabBarMinimizeBehavior(.onScrollDown)` and `Tab(role: .search)`, `FloatingPageSwitcher`, `CensorOverlayView`, `GalleryCardView`, and System/Light/Dark/OLED Black themes).
- nhentai API v2 client (`NHentaiAPI`, `QueryBuilder`) supporting feeds, search, tag browsing, random galleries, online favorites, gallery details with related items, comments fetching, Keychain-stored API Key authentication (`Authorization: Key <key>`), `WKWebView` Cloudflare cookie capture (`CloudflareManager`), and Wi-Fi/Cellular data usage policies (`NetworkPolicy`).
- 10-table GRDB SQLite database (`AppDatabase`) mirroring `NClientV3` (`Gallery`, `Tags`, `GalleryTags`, `Bookmark`, `Downloads`, `History`, `Favorite`, `Resume`, `Status`, `StatusManga`), weekly `tags.json` background sync (`TagScrapeService`), and Android `NClientV3`-compatible `Backup_*.zip` export/import (`BackupService`).
- Full-screen zoomable Reader (`ReaderView`, `ZoomablePageView`) featuring `UIScrollView` 8x pinch/double-tap zoom, tall-strip auto-scaling, animated GIF/WebP playback, 90-degree page rotation, horizontal (LTR/RTL) and vertical scroll modes, 20% edge tap-to-turn, Nuke offscreen prefetching, floating Liquid Glass HUD, resume bookmarking, keyboard navigation, and save/share single page.
- Complete feature screens: Browse & reusable Feeds, Gallery Detail (1–4 column layout, copyable ID/title, tag chips, related carousel, resume banner, range download sheet, status picker, comments sheet), Search (numeric ID jump, history, advanced tag chips and page/upload ranges), Random discovery queue, Library Hub, Downloads (active queue, local scanner, sort/search/random, multi-select PDF & ZIP export), Local Favorites, Tag Filter Manager, Reading Statuses viewer & manager, Bookmarks, History, and Settings (API Key, columns/scroll, data usage, metadata backfill, cache/cookie clearing, diagnostic logs, GitHub update checker).
- Privacy and security controls: Face ID / Touch ID / Passcode app lock (`AppLockManager`), App Switcher blur shield (`PrivacyBlurOverlay`), and alternate disguise app icon switching (`AppIconManager`).
- Unit test suite (`NHClientTests`) covering `QueryBuilder`, `Ranges`, page-path serialization, GRDB 10-table persistence, `BackupService` ZIP round-trip, API v2 JSON decoding, and `LocalLibraryScanner`.
- Project documentation: `README.md`, `AGENTS.md`, `CHANGELOG.md`, and `.memory-bank/`.
