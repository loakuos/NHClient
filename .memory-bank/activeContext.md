# Active Context

## Current Focus
The full v1.0.0 codebase for **NHClient** (43 Swift files, ~9.5k LOC), XcodeGen config, GitHub Actions `macos-26` unsigned `.ipa` workflow, asset icons, `AGENTS.md`, `CHANGELOG.md` (Keep a Changelog 1.1.0), and `.memory-bank/` have been created and statically audited on Linux.

## Recent Changes
- Completed all 8 implementation phases from the approved recreation plan.
- Audited and hardened Swift 6 strict concurrency boundaries:
  - Replaced `[String: Any]` settings transfer into `BackupService` with `Sendable` `BackupSettingValue`.
  - Moved `BackupService` JSON serialization/deserialization inside GRDB `read`/`write` closures so only `Data` crosses concurrency boundaries.
  - Upgraded `CloudflareWebView.Coordinator` to `@MainActor` async `allCookies()` and `evaluateJavaScript`.
  - Configured Nuke `DataCache` in `AppContainer` and moved `DataCache.totalSize` inspection off the main thread.
  - Added explicit `import UIKit` wherever UIKit types are referenced.
- Added `AGENTS.md`, `CHANGELOG.md` (Keep a Changelog 1.1.0), and `.memory-bank/`.

## Immediate Next Step
Push the repository to GitHub to run the first `macos-26` GitHub Actions workflow (`Build & Package Unsigned IPA`), verify real Xcode 26 compilation and `NHClientTests` execution on iOS 26 Simulator, and sideload the resulting `NHClient.ipa` onto an iOS 26 device for live testing.
