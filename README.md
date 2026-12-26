# NHClient (iOS 26 Liquid Glass)

A ground-up native **iOS 26+** Swift 6 + SwiftUI remake of [maxwai/NClientV3](https://github.com/maxwai/NClientV3), adapted to Apple's **Liquid Glass** design system and packaged as a single-target unsigned `.ipa` for self-sideloading.

## Highlights

- **iOS 26 Liquid Glass UI**: Floating `TabView` with scroll minimization (`.tabBarMinimizeBehavior(.onScrollDown)`), dedicated Search tab (`Tab(role: .search)`), `GlassEffectContainer` floating controls, full-bleed edge-to-edge reader HUD, and OLED Pure Black theme.
- **1:1 NClientV3 Feature Parity**:
  - nhentai **API v2** with Keychain-stored **API Key** auth & `WKWebView` Cloudflare cookie bridge
  - Browse, Sort (Recent / Popular All-Time, Month, Week, Day), Language filter, Infinite Scroll or Floating Page Switcher
  - Advanced Search with tri-state Tag chips (Include / Exclude / Default), Autocomplete, Page Count & Upload Date Ranges, Search History, and direct numeric ID jump
  - Full-screen 120Hz zoomable Reader (`UIScrollView` up to 8×, double-tap, configurable default zoom, tall-strip auto-scale, 90° rotation, LTR/RTL horizontal & vertical modes, 20% edge tap-to-turn, offscreen prefetching, resume bookmarks, save/share page)
  - Offline Downloads with page-range selection, pause/resume/cancel, JPEG integrity check, Files app browsing (`On My iPhone/NHClient`), multi-select **PDF** & **ZIP** export, and metadata backfill
  - Local & Online Favorites, Custom Reading Statuses (with color picker), Tag Filter Manager with 7-day `tags.json` sync, Bookmarks, History, Comments viewer, Random discovery
  - Face ID / Touch ID / Passcode app lock, App Switcher privacy blur shield, Alternate disguise icons (Calculator / Notes)
  - **Cross-Platform Backup Interoperability**: Import & export Android `NClientV3` `Backup_*.zip` archives (`Database.json`, `Settings.json`, `ScrapedTags.json`)

## Sideloading Installation

This app is **not** distributed on the App Store and uses **zero paid-only entitlements or App Extensions** (only 1 App ID on free Apple IDs).

1. **AltStore / SideStore**: Add the raw URL to `docs/apps.json` from your GitHub repository as a Source, or download `NHClient.ipa` from **GitHub Actions Artifacts** / **GitHub Releases**.
2. **Sideloadly / LiveContainer / TrollStore**: Download the unsigned `NHClient.ipa` from Releases or Actions and install directly.

## Building (No Mac Required)

Push to GitHub (or trigger **Actions → Build & Package Unsigned IPA**) — the `macos-26` workflow automatically generates the Xcode project with `xcodegen`, runs unit tests on the iOS 26 Simulator, and uploads `NHClient.ipa`.

To generate locally on a Mac with Xcode 26:
```bash
brew install xcodegen
xcodegen generate
open NHClient.xcodeproj
```
