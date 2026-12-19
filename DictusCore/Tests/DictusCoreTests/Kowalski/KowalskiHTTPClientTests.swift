// DictusCore/Tests/DictusCoreTests/Kowalski/KowalskiHTTPClientTests.swift
// KOWALSKI: URL normalization rules for the ws01 client.
import XCTest
@testable import DictusCore

final class KowalskiHTTPClientTests: XCTestCase {

    func test_bareHost_getsHTTPS() {
        let url = KowalskiHTTPClient.url(base: "host.tailnet.ts.net:8449", path: "/v1/chat/completions")
        XCTAssertEqual(url?.absoluteString, "https://host.tailnet.ts.net:8449/v1/chat/completions")
    }

    func test_fullURL_isKept() {
        let url = KowalskiHTTPClient.url(base: "https://host.tailnet.ts.net:8449", path: "/v1/transcribe")
        XCTAssertEqual(url?.absoluteString, "https://host.tailnet.ts.net:8449/v1/transcribe")
    }

    func test_trailingSlash_isStripped() {
        let url = KowalskiHTTPClient.url(base: "https://host.tailnet.ts.net:8449/", path: "/v1/transcribe")
        XCTAssertEqual(url?.absoluteString, "https://host.tailnet.ts.net:8449/v1/transcribe")
    }

    func test_whitespace_isTrimmed() {
        let url = KowalskiHTTPClient.url(base: "  https://host.tailnet.ts.net:8449\n", path: "/v1/transcribe")
        XCTAssertEqual(url?.absoluteString, "https://host.tailnet.ts.net:8449/v1/transcribe")
    }

    func test_httpURL_isRejected() {
        XCTAssertNil(KowalskiHTTPClient.url(base: "http://host:8449", path: "/v1/transcribe"))
    }

    func test_emptyBase_isRejected() {
        XCTAssertNil(KowalskiHTTPClient.url(base: "   ", path: "/v1/transcribe"))
    }
}
