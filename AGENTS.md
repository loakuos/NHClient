# AGENTS.md

Instructions for AI coding agents working on **NHClient** (native iOS 26+ Liquid Glass remake of `maxwai/NClientV3`).

## 1. Start Every Session Here
Read the files in [`.memory-bank/`](.memory-bank/) before making architectural changes or large edits:
1. `.memory-bank/projectbrief.md` — Scope, parity target, and hard constraints.
2. `.memory-bank/systemPatterns.md` — Architecture, Swift 6 concurrency patterns, DB schema, and API v2 contracts.
3. `.memory-bank/techContext.md` — XcodeGen, SPM versions, and GitHub Actions `macos-26` CI workflow.
4. `.memory-bank/activeContext.md` & `.memory-bank/progress.md` — Current status and open items.

After completing meaningful work, update `.memory-bank/activeContext.md`, `.memory-bank/progress.md`, and `CHANGELOG.md` (Keep a Changelog 1.1.0).

## 2. Hard Project Constraints (Do Not Violate)
- **Target OS**: **iOS 26.0+** exclusively. Use native iOS 26 Liquid Glass APIs directly without `#available` fallbacks for older iOS versions.
- **Strict 1:1 NClientV3 Parity**: Match `maxwai/NClientV3` features faithfully; do not add unrequested feature bloat (e.g., extra export formats or Live Activities) unless explicitly asked.
- **Sideload-First / Zero Paid Entitlements**:
  - Keep the app **single-target** (`NHClient` + `NHClientTests`). Do **not** add App Extensions (Share Extension, Widget, Live Activities), iCloud/CloudKit, Push Notifications, or Associated Domains—free Apple ID sideloaders (AltStore/SideStore) are limited to 3 active apps and 10 App IDs.
  - Keep `CODE_SIGN_STYLE: Manual` and `DEVELOPMENT_TEAM: ""` in `project.yml`.
- **Declarative Project Only**: Never commit a generated `.xcodeproj`. All target, Info.plist, asset, and SPM changes belong in `project.yml` (XcodeGen).

## 3. Coding Standards (Swift 6 + Liquid Glass)
- **Swift 6 Strict Concurrency (`SWIFT_STRICT_CONCURRENCY: complete`)**:
  - All model types crossing concurrency boundaries must be `Sendable`.
  - Never pass `[String: Any]` or non-`Sendable` values into `actor` methods or `GRDB` async `read`/`write` closures—use typed `Sendable` enums/structs or serialize to `Data` inside the closure.
  - Mark UI ViewModels/state managers `@MainActor @Observable final class`.
  - Explicitly `import UIKit` in any file referencing `UIImage`, `UIColor`, `UIPasteboard`, `UIApplication`, `UIScrollView`, or `UIActivityViewController`.
- **iOS 26 Liquid Glass HIG**:
  - Apply `.glassEffect(...)`, `GlassEffectContainer`, `.buttonStyle(.glass)`, and `.buttonStyle(.glassProminent)` **only on floating chrome, navigation, and controls** (toolbars, page switchers, reader HUD, multi-select bars, censor pills).
  - **Never** apply `.glassEffect()` to content cards (`GalleryCardView`) or scrolling list cells.
- **Data & Backup Interoperability**:
  - Preserve the 10-table SQLite schema in `NHClient/Core/Database/AppDatabase.swift` (`Gallery`, `Tags`, `GalleryTags`, `Bookmark`, `Downloads`, `History`, `Favorite`, `Resume`, `Status`, `StatusManga`) so Android `NClientV3` `Backup_*.zip` archives remain 100% importable and exportable via `BackupService`.
  - Preserve the local download folder format (`Documents/Downloads/<Title>/` with `.<id>` and `.nomedia` JSON metadata) and keep `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace` enabled.
- **Security & Compliance**:
  - Store nhentai API keys only in `KeychainStore` (never `UserDefaults` or logs).
  - Never implement automated CAPTCHA/PoW solvers; open web views (`CloudflareChallengeSheet` or `SafariSheetView`) for user interaction.

## 4. Verification on Linux (No Local Mac)
This repository is authored on Linux without Xcode. Before committing or finishing a task:
1. Run static checks on all `.swift`, `.json`, and `.yml` files (JSON/YAML parse validation, delimiter/string balance, explicit `UIKit`/framework imports, Swift 6 `Sendable` boundary audit).
2. Real compilation, `NHClientTests` execution on iOS 26 Simulator, and unsigned `NHClient.ipa` packaging run in `.github/workflows/build-ipa.yml` on `macos-26`.

## 5. Changelog Convention
Maintain `CHANGELOG.md` strictly in **Keep a Changelog 1.1.0** format (`Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Security`) using **Semantic Versioning 2.0.0**. Record changes under `[Unreleased]` until a `vX.Y.Z` tag is cut.
