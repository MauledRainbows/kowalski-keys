# Kowalski Keys: project brief for the local agent

You are working on a personal fork of **Dictus** (MIT, iOS voice + typing keyboard,
Swift). The goal is a sideloaded build for the owner's iPhone 16 Pro (iOS 26), installed
with SideStore using a free Apple ID. The owner's own ws01 server provides Whisper STT
and an LLM.

Repo: `/projects/kowalski-keys`, branch `kowalski`. The original remote is `upstream`.

## Hard rules
1. **There is no Swift/Xcode toolchain here (Linux).** Do NOT try to install Swift or
   Xcode, or run `swift build` / `xcodebuild`. Compilation happens later in GitHub Actions
   on macOS. Verify your work with `grep`, `git diff`, and careful reading.
2. Work only inside `/projects/kowalski-keys`. Never `git push`. Never delete the `.git` folder.
3. **One commit per task**, message prefixed `kowalski:`. Run `git status` before each commit.
4. `Dictus.xcodeproj/project.pbxproj` is fragile. Change it ONLY with exact string
   replacements (`sed -i 's/old/new/g'`), count the matches before and after with `grep -c`,
   and never reorder or rewrite it by hand.
5. Keep upstream code style. Add a short `// KOWALSKI:` comment above new or changed Swift
   *logic*. Mechanical renames (IDs, strings) need NO comments: just sed them.
6. When a task is done, say what you changed and paste the `grep` evidence.
7. Be decisive. Do not deliberate at length; if something is ambiguous, pick the simple option and note it in your report.

## Phase 1: sideload-ready build (do these in order)

### Task 1.1: bundle and app-group IDs
- Replace every `com.kowalski.keys` with `com.kowalski.keys` (bundle IDs in the pbxproj
  and anywhere else in the repo, Swift and plist included).
- Replace every `group.com.kowalski.keys` with `group.com.kowalski.keys`
  (entitlements files, `DictusCore/Sources/DictusCore/AppGroup.swift`, anything else).
- Check with `grep -rn "pivi" --include=*.swift --include=*.plist --include=*.entitlements --include=*.pbxproj .`
  Only comments, URLs or docs may still mention pivi. Report what is left.

### Task 1.2: unlock Pro for this personal build
- In `DictusCore/Sources/DictusCore/PremiumFlags.swift`, add
  `public static let sideloadBuild = true` with a doc comment, and set `paywallVisible = false`.
- In `DictusCore/Sources/DictusCore/Subscription/ProStatusManager.swift`,
  `isProActiveStatic` is the single entitlement decision point. Make it return
  `true` when `PremiumFlags.sideloadBuild` is true, before anything else.
- Check that nothing else gates Pro on StoreKit directly: run
  `grep -rn "Transaction.currentEntitlements\|isPaid" --include=*.swift DictusApp DictusKeyboard DictusCore/Sources`
  and report the results.

### Task 1.3: unsigned IPA workflow
Create `.github/workflows/build-ipa.yml`:
- Triggers: `push` on branch `kowalski`, and `workflow_dispatch`.
- `runs-on: macos-26`, `timeout-minutes: 60`, with `permissions: contents: write`.
- Steps: checkout. `sudo xcode-select -s /Applications/Xcode_26.4.1.app`. Use the same SwiftPM
  cache step as `ci.yml`. Then `xcodebuild -resolvePackageDependencies -project Dictus.xcodeproj -scheme DictusApp`.
- Archive: `xcodebuild archive -project Dictus.xcodeproj -scheme DictusApp -configuration Release
  -destination 'generic/platform=iOS' -archivePath build/Kowalski.xcarchive
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" | xcbeautify`
  (with `set -o pipefail`; install xcbeautify with brew if missing).
- Package: copy `build/Kowalski.xcarchive/Products/Applications/*.app` into `Payload/`.
  Remove `Payload/*.app/PlugIns/DictusWidgets.appex` and `Payload/*.app/PlugIns/DictusShare.appex`,
  because a free Apple ID allows only 10 app IDs a week and we keep just app + keyboard.
  Then `zip -qry KowalskiKeys.ipa Payload`.
- List what is left in PlugIns (`ls Payload/*.app/PlugIns`) so the log shows the keyboard is there.
- Upload `KowalskiKeys.ipa` with `actions/upload-artifact@v4`. Also publish it to a
  rolling GitHub release with tag `latest` using `softprops/action-gh-release@v2`
  (`prerelease: true`, `make_latest: true`, overwrite files).
- On failure, upload `~/Library/Logs/DiagnosticReports` and the xcodebuild log as an artifact.
- Also fix the inherited workflows for a fork: delete `.github/workflows/openbot-triage.yml`
  and `.github/workflows/project-status.yml`. In `ci.yml`, remove the `push:` trigger (keep
  `pull_request`) so every push does not run two macOS jobs.

### Task 1.4: notes
Create `KOWALSKI.md`: what this fork is, credit and link to getdictus/dictus-ios (MIT),
and a list of every change from Phase 1 (files + why). Keep it short.

Phase 1 is DONE (reviewed and pushed).

## Phase 2: ws01 Whisper first, on-device fallback (do these in order)

The owner's server ("ws01") is reachable from the phone over Tailscale at a URL the user types in Settings
(like `https://<host>.<tailnet>.ts.net:8449`). All requests need the header `Authorization: Bearer <token>`.
- `GET /health` → `ok` (no token needed).
- `POST /v1/audio/transcriptions`: multipart/form-data, field `file` = **16 kHz mono 16-bit PCM WAV**,
  plus field `response_format` = `json`. Reply: `{"text":"..."}` (may have a leading space and a trailing newline: trim it).
  Typical latency is 0.3 to 1.5 s. Model: Whisper large-v3-turbo, English.
- `POST /v1/chat/completions`: OpenAI-compatible. Use model `"quick"` (a 14B LLM). The first call after
  idle can take 10 s while the model loads.

**Never hardcode the token or the server hostname in the repo (it is public).** The user types it into Settings.

### Task 2.1: shared settings + client in DictusCore (pure Foundation, no UIKit)
Create `DictusCore/Sources/DictusCore/Kowalski/`:
- `KowalskiServerSettings.swift`: stored in `AppGroup.defaults`. Keys `kowalski.server.url` (default empty), `kowalski.server.token` (default empty), `kowalski.remoteWhisper.enabled`
  (default true), `kowalski.remotePolish.enabled` (default true). A computed `isConfigured` = url valid && token non-empty.
- `WAVEncoder.swift`: `static func wav16kMono(from samples: [Float]) -> Data`. Clamp to -1...1, convert to Int16
  little-endian, 44-byte RIFF header (PCM fmt 1, 1 channel, 16000 Hz, 16 bits). The app records at 16 kHz Float
  (WhisperKit input), so no resampling is needed.
- `RemoteWhisperClient.swift`: `final class RemoteWhisperClient: Sendable` with
  `func transcribe(samples: [Float], language: String?) async throws -> String`. It builds the multipart
  body by hand (boundary, `file` named `audio.wav`, `Content-Type: audio/wav`, `response_format=json`, plus
  `language` if non-nil), uses a `URLSession` with a 12 s request timeout, decodes `{"text"}` and trims whitespace.
  Throws a typed `RemoteWhisperError` (notConfigured, unreachable, http(Int), badResponse).
  Also `func isReachable() async -> Bool`: `GET /health` with a 1.5 s timeout, result cached for 60 s.
- Tests in `DictusCore/Tests/DictusCoreTests/Kowalski/`: a WAV header test (size fields, sample rate bytes,
  first sample value) and a multipart-body test (contains the boundary, the field names and the WAV bytes).
  They must be pure (no network).

### Task 2.2: use it in the transcription path
In `DictusApp/Audio/TranscriptionService.swift`, at the start of the multi-engine path (`if let activeEngine {`):
if `KowalskiServerSettings.remoteWhisper.enabled && isConfigured` and `await client.isReachable()`, call
`RemoteWhisperClient.transcribe`. On success, use that text in place of `result.text`, still passing it
through the same `NonSpeechMarkers.spokenText` / empty-check / logging code below (do not duplicate that code:
restructure minimally, e.g. compute `rawText` from either source first). On ANY remote error, log it with
`PersistentLog` and fall through to the existing on-device `activeEngine.transcribe`. The on-device model must still
be prepared as before, because it is the fallback.

### Task 2.3: Settings UI
Find the app's settings screen (`DictusApp/Views` or `DictusApp/Settings*`; grep for an existing `Toggle(`
in a settings view). Add a section "ws01 server" with: a URL `TextField`, a `SecureField` for the token,
toggles "Use ws01 Whisper" and "Use ws01 for Polish", and a "Test connection" button that calls `isReachable()`
and then does a tiny chat call, showing ✅/❌ text. English strings only (do not edit `.xcstrings` files).

### Task 2.4: remote Polish engine
`DictusCore/Sources/polish-harness/LocalHTTPPolishEngine.swift` is a working OpenAI-compatible polish
engine, but it lives in a macOS-only harness target. Create `DictusCore/Sources/DictusCore/Kowalski/RemoteLLMPolishEngine.swift`,
a copy adapted for the app: uses `KowalskiServerSettings` (url + `/v1/chat/completions`, bearer token, model `quick`),
a 20 s timeout, `temperature` 0.2, and sends `"chat_template_kwargs": {"enable_thinking": false}` in the body.
Keep the same prompt framing it uses. Then in `DictusCore/Sources/DictusCore/Polish/PolishService.swift`
(around the `AppleFoundationModelsPolishEngine()` construction), pick the remote engine when
`remotePolish.enabled && isConfigured`, otherwise keep Apple's. Check the `@available` annotations still make sense,
and check whether `PolishAvailabilityGate` blocks polish when Apple Intelligence is unavailable. If it does, make
it treat a configured remote engine as available.

### Task 2.5: update KOWALSKI.md
List every Phase 2 file and change.

Stop after Task 2.5 and report.
