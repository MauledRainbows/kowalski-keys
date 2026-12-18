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
- Replace every `com.pivi.dictus` with `com.kowalski.keys` (bundle IDs in the pbxproj
  and anywhere else in the repo, Swift and plist included).
- Replace every `group.solutions.pivi.dictus` with `group.com.kowalski.keys`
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

Stop after Task 1.4 and report. Later phases (remote Whisper engine on ws01, remote
Polish engine via the ws01 LLM, typing tuning) come as separate instructions.
