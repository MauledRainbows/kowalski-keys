// DictusCore/Tests/DictusCoreTests/Kowalski/RemoteWhisperPolishEngineTests.swift
// KOWALSKI: the ws01 LLM engine's behavior when the server is missing.
import XCTest
@testable import DictusCore

final class RemoteWhisperPolishEngineTests: XCTestCase {

    override func setUp() {
        super.setUp()
        // Isolate each test from whatever the developer's defaults hold.
        AppGroup.defaults.set("", forKey: KowalskiServerSettings.serverURLKey)
        AppGroup.defaults.set("", forKey: KowalskiServerSettings.serverTokenKey)
    }

    func test_unconfigured_throwsServerNotConfigured() async {
        AppGroup.defaults.set("", forKey: KowalskiServerSettings.serverURLKey)
        AppGroup.defaults.set("", forKey: KowalskiServerSettings.serverTokenKey)
        let engine = RemoteWhisperPolishEngine()
        do {
            _ = try await engine.polish(raw: "bonjour", targetLanguage: .french, task: .natural)
            XCTFail("expected serverNotConfigured")
        } catch {
            XCTAssertTrue(error is RemotePolishError)
        }
    }

    func test_configuredRequiresHTTPSAndToken() {
        AppGroup.defaults.set("https://host:8449", forKey: KowalskiServerSettings.serverURLKey)
        AppGroup.defaults.set("", forKey: KowalskiServerSettings.serverTokenKey)
        XCTAssertFalse(KowalskiServerSettings.isConfigured)

        AppGroup.defaults.set("http://host:8449", forKey: KowalskiServerSettings.serverURLKey)
        AppGroup.defaults.set("t", forKey: KowalskiServerSettings.serverTokenKey)
        XCTAssertFalse(KowalskiServerSettings.isConfigured)

        AppGroup.defaults.set("https://host:8449", forKey: KowalskiServerSettings.serverURLKey)
        AppGroup.defaults.set("t", forKey: KowalskiServerSettings.serverTokenKey)
        XCTAssertTrue(KowalskiServerSettings.isConfigured)
    }

    func test_identifier_isKowalskiLLM() {
        XCTAssertEqual(RemoteWhisperPolishEngine().identifier, "kowalski-llm")
    }
}
