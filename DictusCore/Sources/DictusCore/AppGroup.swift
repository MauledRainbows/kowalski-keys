// DictusCore/Sources/DictusCore/AppGroup.swift
import Foundation
#if os(macOS)
import Security
#endif

public enum AppGroup {
    /// KOWALSKI: resolved at runtime because SideStore (free Apple ID) rewrites the
    /// entitlements and appends the team ID, e.g. `group.com.kowalski.keys.HNJ877YDHV`.
    public static let identifier: String = resolveIdentifier()

    /// KOWALSKI: pure resolver so tests can pin every branch.
    public static func resolveIdentifier(altAppGroups: [String]?, bundleIdentifier: String?) -> String {
        let base = "group.com.kowalski.keys"
        // 1. SideStore/AltStore write the real group IDs here when they re-sign.
        if let match = altAppGroups?.first(where: { $0.hasPrefix(base) }) {
            return match
        }
        // 2. A re-signed bundle ID carries the team ID somewhere after the base,
        //    e.g. `com.kowalski.keys.<teamID>` (app) or
        //    `com.kowalski.keys.<teamID>.keyboard` (extension); the group gets the
        //    same team ID suffix. Any 10-char uppercase/number piece is a team ID —
        //    the rest of the ID is lowercase, so it cannot collide.
        let idPrefix = "com.kowalski.keys."
        if let bundleIdentifier, bundleIdentifier.hasPrefix(idPrefix) {
            let pieces = bundleIdentifier.dropFirst(idPrefix.count).split(separator: ".").map(String.init)
            if let teamID = pieces.first(where: {
                $0.count == 10 && $0.allSatisfy { $0.isUppercase || $0.isNumber }
            }) {
                return base + "." + teamID
            }
        }
        // 3. Plain build (Xcode signing, simulator, tests).
        return base
    }

    private static func resolveIdentifier() -> String {
        resolveIdentifier(
            altAppGroups: Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
            bundleIdentifier: Bundle.main.bundleIdentifier
        )
    }

    /// Shared UserDefaults for cross-process data.
    /// Force-unwrap justified: if this fails, the App Group entitlement
    /// is misconfigured and the app cannot function.
    public static var defaults: UserDefaults {
        guard let defaults = UserDefaults(suiteName: identifier) else {
            fatalError("App Group '\(identifier)' not configured. Check entitlements.")
        }
        return defaults
    }

    /// Shared file container URL for larger data (audio, models metadata).
    ///
    /// WHY `nil` on a Mac without the entitlement: iOS already answers `nil` to a
    /// process that is not in the group, but macOS hands back the path anyway, to
    /// a folder it then guards for the app that owns it. The only Mac processes
    /// running this code are the `swift test` host and `polish-harness`, and their
    /// every `open()` in there is held on an authorization prompt that, under a
    /// host with no Full Disk Access, never resolves: the test run hangs instead of
    /// failing. Answering `nil` makes them take the path every store already has
    /// for "no container".
    public static var containerURL: URL? {
        #if os(macOS)
        guard isEntitledToGroup else { return nil }
        #endif
        return FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: identifier
        )
    }

    #if os(macOS)
    /// Whether this process's signature lists the Dictus App Group.
    private static let isEntitledToGroup: Bool = {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(
                task, "com.apple.security.application-groups" as CFString, nil
              ),
              let groups = value as? [String] else { return false }
        return groups.contains(identifier)
    }()
    #endif
}
