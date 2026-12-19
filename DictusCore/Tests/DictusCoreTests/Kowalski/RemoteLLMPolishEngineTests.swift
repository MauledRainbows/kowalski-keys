// DictusCore/Tests/DictusCoreTests/Kowalski/RemoteLLMPolishEngineTests.swift
// KOWALSKI: the ws01 LLM engine's behavior when the server is missing.
import XCTest
@testable import DictusCore

final class RemoteLLMPolishEngineTests: XCTestCase {

    override func setUp() {
        super.setUp()
        // Isolate each test from whatever the developer's defaults hold.
        AppGroup.defaults.set("", forKey: KowalskiServerSettings.serverURLKey)
        AppGroup.defaults.set("", forKey: KowalskiServerSettings.serverTokenKey)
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

    func test_fallbackEngine_usesFallbackWhenPrimaryThrows() async {
        struct StubEngine: PolishEngineProtocol {
            let identifier: String
            let error: Error?
            let text: String
            func polish(raw: String, targetLanguage: SupportedLanguage,
                        task: PolishTask) async throws -> String {
                if let error { throw error }
                return text
            }
        }
        struct TError: Error {}

        let failing = StubEngine(identifier: "failing", error: TError(), text: "")
        let working = StubEngine(identifier: "working", error: nil, text: "polished")
        let engine = FallbackPolishEngine(primary: failing, fallback: working)
        let out = try await engine.polishLabelled(raw: "x", targetLanguage: .french,
                                                  task: .natural, sourceLanguageCode: nil)
        XCTAssertEqual(out.text, "polished")
        XCTAssertEqual(out.engine, "working")

        // No fallback: the primary's error surfaces.
        let lone = FallbackPolishEngine(primary: failing, fallback: nil)
        do {
            _ = try await lone.polish(raw: "x", targetLanguage: .french, task: .natural)
            XCTFail("expected the primary error")
        } catch {
            XCTAssertTrue(error is TError)
        }
    }

    func test_fallbackEngine_passesThroughWhenPrimaryWorks() async {
        struct StubEngine: PolishEngineProtocol {
            let identifier: String
            let text: String
            func polish(raw: String, targetLanguage: SupportedLanguage,
                        task: PolishTask) async throws -> String {
                return text
            }
        }
        let primary = StubEngine(identifier: "primary", text: "from primary")
        let fallback = StubEngine(identifier: "fallback", text: "from fallback")
        let engine = FallbackPolishEngine(primary: primary, fallback: fallback)
        let out = try await engine.polishLabelled(raw: "x", targetLanguage: .french,
                                                  task: .natural, sourceLanguageCode: nil)
        XCTAssertEqual(out.text, "from primary")
        XCTAssertEqual(out.engine, "primary")
    }
}
