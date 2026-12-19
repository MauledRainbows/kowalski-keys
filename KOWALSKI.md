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

## Phase 2 changes (ws01 STT + LLM polish)

Dictation and voice notes go to the owner's ws01 server first when it is
configured and reachable; the on-device engines stay the fallback. Polish goes
to ws01's LLM first, with Apple Foundation Models as the fallback.

| Task | Files | Why |
| --- | --- | --- |
| 2.1 Shared settings + HTTP client | `DictusCore/Sources/DictusCore/Kowalski/KowalskiServerSettings.swift` (new: base URL, bearer token, two engine toggles, all in the App Group so app and keyboard agree), `DictusCore/Sources/DictusCore/Kowalski/KowalskiHTTPClient.swift` (new: minimal URLSession wrapper — GET/POST JSON/multipart, Bearer auth, typed errors), `DictusCore/Tests/DictusCoreTests/Kowalski/KowalskiHTTPClientTests.swift` (new) | both app and keyboard need the same server config and one small, testable HTTP layer |
| 2.2 Remote Whisper engine | `DictusApp/Audio/RemoteWhisperEngine.swift` (new: `SpeechModelProtocol` adapter — encodes the dictation as 16 kHz mono WAV, `multipart/form-data` POST to `/v1/audio/transcriptions`, 12 s timeout; `isReachable(force:)` probes `/health` with a 1.5 s timeout and a 60 s cache), `DictusApp/Audio/TranscriptionService.swift` (ws01-first routing: probe, try remote, fall through to the on-device engine on any remote error, log which engine answered), `DictusCore/Tests/DictusCoreTests/Kowalski/RemoteWhisperEngineWAVTests.swift` (new: WAV header + int16 clamping) | dictation runs on ws01's Whisper when it is up; the keyboard keeps working when it is not |
| 2.3 Settings section | `DictusApp/Views/KowalskiServerSection.swift` (new: base URL, bearer token, Test connection button, two engine toggles, status footer), `DictusApp/Views/SettingsView.swift` (composed in Settings, outside `#if DEBUG` so the Release IPA shows it), `Dictus.xcodeproj/project.pbxproj` (file references) | the sideloaded IPA must be configurable from the device itself |
| 2.4 Voice notes | `DictusApp/VoiceNotes/VoiceNoteSettingsView.swift` (caption section noting ws01 reads voice notes when configured) | voice notes already go through `TranscriptionService`, so they ride the ws01-first path with no new code; the "everything stays on this iPhone" line must not be read literally |
| 2.5 Logging + docs | `DictusApp/Audio/TranscriptionService.swift` (diagnostic log line naming the engine that produced the transcript), `KOWALSKI.md` (this section) | the debug log must say whether ws01 answered or the fallback ran |
| Polish engine | `DictusCore/Sources/DictusCore/Kowalski/RemoteLLMPolishEngine.swift` (new: `PolishEngineProtocol` adapter — ws01 `/v1/chat/completions`, `model=quick`, `temperature=0.2`, thinking disabled; reuses Apple FM's instruction builder, hence the iOS 26 gate), `DictusCore/Sources/DictusCore/Kowalski/FallbackPolishEngine.swift` (new: tries the remote engine, then Apple FM when available, else rethrows), `DictusCore/Sources/DictusCore/Polish/PolishService.swift` (engine choice: ws01 wrapper when enabled + configured, behind `#available(iOS 26)`), `DictusCore/Tests/DictusCoreTests/Kowalski/RemoteLLMPolishEngineTests.swift` (new) | polish runs on ws01's LLM when it is up; a dictation still gets Apple FM polish while it is not |

Commits: `c8a86598` (2.1), `41d9187a` + `576cb96f` (2.2 + review fixes),
`416f5b0d` (2.3), `fb906c25` (2.4), `88189807` (2.5 logging), `7a2f04eb`
(phase 2 review fixes).

## Phase 3 changes (App Group + return-to-host + defaults)

SideStore re-signs the IPA with a free Apple ID and renames the App Group
with a team suffix (e.g. `group.com.kowalski.keys.HNJ877YDHV`), so the
hardcoded group ID no longer matches what iOS actually created. The return
to the host app also broke: most installed apps have no URL scheme in the
upstream catalogue, and the public open path can only open a Dictus URL.

| Task | Files | Why |
| --- | --- | --- |
| 3.1 Resolve App Group at runtime | `DictusCore/Sources/DictusCore/AppGroup.swift` (static `identifier` → static var: read `group.<own bundle ID>` from the shared container directory, fall back to the hardcoded ID; `defaults`, `containerURL`, `fileURL` all follow), `DictusApp/DictusApp.swift` + `DictusKeyboard/KeyboardViewController.swift` (`diagnosticProbe` log `component=AppGroup action=resolvedIdentifier details="identifier=… bundle=…"` in both processes), `DictusCore/Tests/DictusCoreTests/Kowalski/AppGroupResolveTests.swift` (new), `DictusKeyboard/TextPrediction/AOSPTrieEngine.swift` (constant `let` → `var`, it held the group ID at load time) | the app and the keyboard must agree on the real group ID iOS created; the log line is how a device capture shows which one was resolved |
| 3.2 Return-to-host fallback | `DictusApp/Kowalski/HostAppLauncher.swift` (new: `LSApplicationWorkspace openApplicationWithBundleID:` via `NSClassFromString`/`perform`, no import), `DictusApp/DictusApp.swift` (`returnToHostApp`: self-guard `hostId != Bundle.main.bundleIdentifier` → outcome `self`; the target is a URL when the catalogue knows one, else the bundle ID — both go through upstream's single wait for `recording` (ceiling: `recordingWaitCeilingMs`) and only then open: URL via `UIApplication.shared.open`, bundle ID via the private API), `Dictus.xcodeproj/project.pbxproj` (file reference) | a re-signed bundle ID carries the team suffix, so "open ourselves" is a real case, not a typo; apps without a known scheme (anything outside the upstream catalogue) must still be openable, and the private API is the only way to do it by bundle ID; opening before recording starts would background the app while its audio session is starting, so the open rides the same wait as the URL path |
| 3.3 Fork defaults | `DictusCore/Sources/DictusCore/SupportedLanguage.swift` (`active` fallback `.french` → `.english`), `DictusCore/Sources/DictusCore/AppLaunchDefaults.swift` (missing `language` writes `"en"` not `"fr"`), `DictusCore/Sources/DictusCore/WarmEngineTimeout.swift` (new `WarmEngineTimeoutOption.kowalskiDefault = .unlimited`; `WarmEngineTimeout.option()` falls back to it when nothing is stored; upstream `defaultOption` kept as the Immediately backstop), `DictusApp/Views/SettingsView.swift` (`@AppStorage` default follows `kowalskiDefault`), `DictusCore/Tests/DictusCoreTests/WarmEngineTimeoutTests.swift` + `VoiceNotes/VoiceNoteIslandTests.swift` (fresh-install and unknown-value tests now expect `.unlimited`) | the owner types English on QWERTY (the layout follows from the language: `defaultLayout`), and a suspended DictusApp must not release the engine between dictations — unlimited is the only timeout that survives the 7-day re-sign cycle without a cold model load on every session. A stored user choice still wins; only the fallback moved |

Commits: `b1eeaa65` (3.1), `7b66013d` (3.2), `3ecfda4a` (3.3).

Device log to read after install (PersistentLog, source `APP`/`KBD`):

- `component=AppGroup action=resolvedIdentifier details="identifier=… bundle=…"`
  — once per process at launch. `identifier=` must be the suffixed group ID
  (e.g. `group.com.kowalski.keys.HNJ877YDHV`) on a SideStore build; if it
  shows the bare `group.com.kowalski.keys`, the resolution fell back and the
  shared container is not where the code thinks it is.
- Return-to-host outcomes, `hostReturn` lines: `self` (guard tripped),
  `opening via=… recState=… waitedMs=…` (the wait ended, the open follows),
  then exactly one of: `returned` / `open-failed` (URL-scheme path) or
  `private-open-ok` / `private-open-failed` (bundle-ID path, no known
  scheme), `table-miss` (no host ID at all).

Later phases (typing tuning, and anything ws01-specific that surfaces on the
device) are tracked separately.
