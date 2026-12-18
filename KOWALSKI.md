# Kowalski Keys

Personal fork of [Dictus](https://github.com/getdictus/dictus-ios) (MIT, © PIVI
Solutions — thank you) for sideloading onto an iPhone 16 Pro (iOS 26) via SideStore
with a free Apple ID. STT runs locally (WhisperKit); later phases move the Whisper
engine and a Polish engine to the owner's own ws01 server.

## Phase 1 changes (sideload-ready build)

| Task | Files | Why |
| --- | --- | --- |
| 1.1 Bundle & app-group IDs | every `com.pivi.dictus` → `com.kowalski.keys` and `group.solutions.pivi.dictus` → `group.com.kowalski.keys` across `Dictus.xcodeproj/project.pbxproj`, all `.entitlements`, `DictusApp/Info.plist`, Swift sources (AppGroup, DarwinNotifications, Logger, queue labels, StoreKit product IDs, tests) and scripts | a free Apple ID has no PIVI team; the fork needs its own bundle IDs and App Group so app, keyboard and shared data agree |
| 1.2 Unlock Pro | `DictusCore/Sources/DictusCore/PremiumFlags.swift` (`sideloadBuild = true`, `paywallVisible = false`), `DictusCore/Sources/DictusCore/Subscription/ProStatusManager.swift` (`isProActiveStatic` returns `true` when `sideloadBuild`) | no StoreKit purchase behind a free-ID sideload; Pro features (e.g. Smart Modes) are simply on |
| 1.3 Unsigned IPA workflow | `.github/workflows/build-ipa.yml` (new); `.github/workflows/openbot-triage.yml`, `project-status.yml` (deleted); `.github/workflows/ci.yml` (`push:` trigger removed) | builds an unsigned `KowalskiKeys.ipa` on every push to `kowalski` (macos-26, Xcode 26.4.1), keeps only app + keyboard in `Payload/PlugIns` (free-ID limit of 10 app IDs/week), uploads it as an artifact and to a rolling `latest` prerelease; inherited upstream workflows are useless in a fork and would double-run macOS jobs on every push |
| 1.4 Notes | `KOWALSKI.md` (this file) | record what the fork is and what changed |

Later phases (remote Whisper on ws01, remote Polish engine, typing tuning) are
tracked separately.
