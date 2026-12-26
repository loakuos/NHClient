# Project Brief

## Goal
Build **NHClient**, a complete, ground-up native **iOS 26+** remake of [maxwai/NClientV3](https://github.com/maxwai/NClientV3) in **Swift 6 + SwiftUI**, adapting its UI to Apple's **Liquid Glass** design system while maintaining **strict 1:1 feature parity** with the Android original.

## Distribution Model
- **Self-sideloaded only** (not distributed on the App Store).
- Users install unsigned `.ipa` builds via **AltStore**, **SideStore**, **Sideloadly**, **LiveContainer**, or **TrollStore**.
- Automated GitHub Actions builds produce unsigned `.ipa` artifacts on every run and maintain an AltStore/SideStore JSON source (`docs/apps.json`) on tagged releases.

## Locked-In Parameters
- **App Name / Bundle ID**: `NHClient` / `com.nhclient.ios` (parameterized in `project.yml` so sideload signers can remap freely).
- **Minimum iOS Version**: **iOS 26.0+** exclusively (pure native Liquid Glass, zero legacy UI fallbacks).
- **Feature Scope**: Strict 1:1 parity with `maxwai/NClientV3` (PDF & ZIP exports; no extra extensions like Live Activities or Share Extensions).
- **Host Development Environment**: Linux workstation without a local Mac; compilation, Simulator tests, and `.ipa` archiving execute on GitHub Actions `macos-26` runners.
