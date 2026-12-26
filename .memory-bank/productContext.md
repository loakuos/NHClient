# Product Context

## Why This Remake Exists
`maxwai/NClientV3` is a mature, feature-rich Android client for nhentai (forked from `NClientV2`) supporting API v2, API Key auth, offline downloads, tag filtering, custom reading statuses, and Android backup archives. There is no equivalent native iOS 26 Liquid Glass client with full feature and backup parity.

## UX & Navigation Adaptation (Android → iOS 26 Liquid Glass)
Instead of porting Android's Material 3 side `DrawerLayout`, navigation is structured as a native **iOS 26 `TabView`** with `.tabBarMinimizeBehavior(.onScrollDown)` and a dedicated **`Tab(role: .search)`**:

1. **Browse**: Main feed, sort (`Recent`, `Popular All/Month/Week/Day`), language filter (`All`/`EN`/`JP`/`ZH`), tag/bookmark/online-favorite feeds, infinite scroll toggle, or floating Liquid Glass `FloatingPageSwitcher`.
2. **Library**: Centralized hub replacing the Android drawer items — Local Favorites, Online Favorites (when API key is valid), Downloads (active queue + local library + multi-select PDF/ZIP export), Statuses viewer, Tag Filter Manager, Bookmarks, History, and a Recently Viewed strip.
3. **Random**: Full-bleed card with ambient blurred backdrop, censor overlay for avoided tags, and a bottom `GlassEffectContainer` action cluster (Favorite, Shuffle, Share).
4. **Settings**: Complete 1:1 preference coverage (API Key, Themes including OLED Black, Disguise Icon, Face ID/Passcode lock, App Switcher shield, Per-Screen Columns & Infinite Scroll, Wi-Fi/Cellular Data Usage, Reader options, Search/Filter rules, Backup ZIP Import/Export, Metadata Backfill, Cache/Cookie reset, Diagnostic Logs, Update Checker).
5. **Search (`role: .search`)**: Native detached Liquid Glass search bar with direct numeric gallery ID jump, search history, and expandable Advanced Search (tri-state tag chips + autocomplete + page count & upload date ranges).

## Platform-Specific Differences (Honest Adaptations)
- **App Lock**: Face ID / Touch ID / device passcode via `LocalAuthentication` (`LAContext`) replaces Android `BiometricPrompt`.
- **Privacy Shield**: Automatic blur overlay on `scenePhase != .active` replaces Android `FLAG_SECURE` multitasking hiding (iOS does not allow blocking OS screenshots without DRM).
- **Disguise Icon**: Alternate app icons (`AppIconCalculator`, `AppIconNotes`) via `UIApplication.setAlternateIconName`; iOS cannot dynamically rename the Home Screen app label at runtime.
- **Reader Controls**: 20% edge tap zones, swipe gestures, and Bluetooth keyboard arrows/Space are supported; hardware volume-button interception is omitted as a non-public iOS API.
- **Comments**: Full native comment viewer via `/api/v2/galleries/{id}/comments` plus "Post on Web" via `SFSafariViewController` (posting comments is also disabled upstream in `NClientV3` due to PoW/CAPTCHA).
