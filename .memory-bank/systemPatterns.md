# System Patterns & Architecture

## High-Level Structure
- **Dependency Injection**: `AppContainer` (`@MainActor @Observable`) owns all services (`AppSettings`, `AppDatabase`, `KeychainStore`, `CloudflareManager`, `NetworkPolicy`, `NHentaiAPI`, `DownloadManager`, `ExportConverter`, `MetadataBackfillService`, `BackupService`, `TagScrapeService`, `UpdateChecker`, `AppLockManager`) and injects itself via SwiftUI `.environment(...)`.
- **Concurrency Model (Swift 6 Strict)**:
  - All domain models (`Gallery`, `SimpleGallery`, `LocalGallery`, `Tag`, `Page`, `Ranges`, `Comment`, `Bookmark`, `HistoryEntry`, `ReadingStatus`, `FeedQuery`, `BackupSettingValue`) are `Sendable` value types.
  - Background services (`NHentaiAPI`, `BackupService`, `ExportConverter`, `MetadataBackfillService`, `TagScrapeService`, `UpdateChecker`, `KeychainStore`, `AppLogger`) are `actor`-isolated.
  - Observable UI state (`AppContainer`, `AppSettings`, `DownloadManager`, `CloudflareManager`, `NetworkPolicy`, `AppLockManager`) is `@MainActor @Observable`.

## nhentai API v2 Contract
- `GET /api/v2/galleries?page={p}` (Main recent feed)
- `GET /api/v2/search?query={q}&page={p}&sort={popular|popular-month|popular-week|popular-today}` (Uses `-nclientv3` query fallback when sorting all galleries by popularity)
- `GET /api/v2/galleries/{id}?include=related,favorite` (Full detail + related + online favorite flag)
- `GET /api/v2/galleries/random` & `GET /api/v2/favorites/random` (Returns `{"id": N}`, followed by detail fetch)
- `GET /api/v2/favorites?page={p}&q={q}` & `POST`/`DELETE /api/v2/galleries/{id}/favorite`
- `GET /api/v2/galleries/{id}/comments`
- **CDN**: Pages on `https://i1.<host>/<path>`; covers/thumbs on `https://t1.<host>/<path>`.
- **Auth**: `Authorization: Key <apiKey>` on `/api/v2/` routes; validated against `/api/v2/favorites`; auto-invalidated on `401`/`403`.
- **Cloudflare**: On `403`/`503` challenge markers, `CloudflareManager` presents `CloudflareChallengeSheet` (`WKWebView`), waits for `cf_clearance` via `WKHTTPCookieStore.allCookies()`, copies cookies into `HTTPCookieStorage.shared`, captures `navigator.userAgent`, and retries.

## Persistence & Backup Interoperability (GRDB)
- **Database**: `Entries.db` in Application Support (`DatabasePool` with `foreignKeysEnabled = true`; `DatabaseQueue` in-memory for tests).
- **10-Table Schema** (1:1 with `NClientV3` `Queries.java`):
  `Gallery`, `Tags`, `GalleryTags`, `Bookmark`, `Downloads`, `History`, `Favorite`, `Resume`, `Status`, `StatusManga`.
- **Tag Sync**: `TagScrapeService` syncs `raw.githubusercontent.com/maxwai/NClientV3/main/data/tags.json` + `tagsVersion` every 7 days in 5,000-row transactions while preserving local user `status` (`accepted`/`avoided`).
- **Backup Interop**: `BackupService` exports/imports `Backup_*.zip` containing `Database.json` (all 10 tables) and Android-typed `Settings.json`. JSON serialization/deserialization happens inside GRDB `read`/`write` closures so only `Sendable` `Data` crosses actor boundaries.

## Reader & Local Storage Patterns
- **Reader**: `ZoomablePageView` wraps `UIScrollView` + `UIImageView` (`UIViewRepresentable`) for 8x pinch zoom, double-tap zoom, tall-strip auto-scaling (`height >= width * 2`), 90° rotation, animated GIF/WebP decoding via `ImageIO`, and 20% edge tap zones. `ReaderView` coordinates horizontal (LTR/RTL) or vertical paging, `Nuke.ImagePrefetcher` offscreen window `[page - limit ... page + limit]`, and floating Liquid Glass HUD.
- **Downloads**: Saved under `Documents/Downloads/<SanitizedTitle>/` (with `.DUP<n>` collision resolution, `.<id>` marker, `.nomedia` JSON metadata, and JPEG SOI/EOI corruption check). Exports write to `Documents/PDF/` (`UIGraphicsPDFRenderer` with per-page `autoreleasepool`) and `Documents/ZIP/` (`ZIPFoundation`).

## Liquid Glass Styling Rule
- Keep `.glassEffect(...)`, `GlassEffectContainer`, `.buttonStyle(.glass)`, and `.buttonStyle(.glassProminent)` strictly on floating navigation, toolbars, HUD overlays, and controls.
- Keep content surfaces (`GalleryCardView`, list rows, reader canvas) solid/crisp with OLED Pure Black (`#000000`) theme support.
