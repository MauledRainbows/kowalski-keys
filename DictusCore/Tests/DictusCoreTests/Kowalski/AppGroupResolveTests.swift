// DictusCore/Tests/DictusCoreTests/Kowalski/AppGroupResolveTests.swift
// KOWALSKI: SideStore re-signing renames the App Group; pin every resolver branch.
import XCTest
@testable import DictusCore

final class AppGroupResolveTests: XCTestCase {

    func test_altAppGroups_wins() {
        let id = AppGroup.resolveIdentifier(
            altAppGroups: ["group.other", "group.com.kowalski.keys.HNJ877YDHV"],
            bundleIdentifier: "com.kowalski.keys"
        )
        XCTAssertEqual(id, "group.com.kowalski.keys.HNJ877YDHV")
    }

    func test_appBundleWithTeamSuffix() {
        let id = AppGroup.resolveIdentifier(
            altAppGroups: nil,
            bundleIdentifier: "com.kowalski.keys.HNJ877YDHV"
        )
        XCTAssertEqual(id, "group.com.kowalski.keys.HNJ877YDHV")
    }

    func test_keyboardBundleWithTeamSuffix() {
        let id = AppGroup.resolveIdentifier(
            altAppGroups: nil,
            bundleIdentifier: "com.kowalski.keys.HNJ877YDHV.keyboard"
        )
        XCTAssertEqual(id, "group.com.kowalski.keys.HNJ877YDHV")
    }

    func test_keyboardBundleWithKeyboardFirst() {
        let id = AppGroup.resolveIdentifier(
            altAppGroups: nil,
            bundleIdentifier: "com.kowalski.keys.keyboard.HNJ877YDHV"
        )
        XCTAssertEqual(id, "group.com.kowalski.keys")
    }

    func test_plainBundle_noSuffix() {
        let id = AppGroup.resolveIdentifier(
            altAppGroups: nil,
            bundleIdentifier: "com.kowalski.keys"
        )
        XCTAssertEqual(id, "group.com.kowalski.keys")
    }

    func test_nilInputs_noSuffix() {
        let id = AppGroup.resolveIdentifier(altAppGroups: nil, bundleIdentifier: nil)
        XCTAssertEqual(id, "group.com.kowalski.keys")
    }
}
