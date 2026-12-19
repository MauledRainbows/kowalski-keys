// DictusCore/Tests/DictusCoreTests/Kowalski/RemoteWhisperEngineWAVTests.swift
// KOWALSKI: the WAV container the remote Whisper engine sends.
import XCTest
@testable import DictusCore

final class RemoteWhisperEngineWAVTests: XCTestCase {

    func test_wavHeader_isCanonical() {
        let data = RemoteWhisperEngine.wavData(samples: [0, 0.5, -1])
        // RIFF size = 36 + dataSize; dataSize = 3 samples * 2 bytes.
        let bytes = Array(data)
        XCTAssertEqual(bytes.count, 44 + 6)
        XCTAssertEqual(Array(bytes[0..<4]), Array("RIFF".utf8))
        XCTAssertEqual(Array(bytes[4..<8]), withUnsafeBytes(of: UInt32(42).littleEndian) { Array($0) })
        XCTAssertEqual(Array(bytes[8..<12]), Array("WAVE".utf8))
        XCTAssertEqual(Array(bytes[12..<16]), Array("fmt ".utf8))
        XCTAssertEqual(Array(bytes[36..<40]), Array("data".utf8))
        XCTAssertEqual(Array(bytes[40..<44]), withUnsafeBytes(of: UInt32(6).littleEndian) { Array($0) })
    }

    func test_wavSamples_areClampedInt16() {
        let data = RemoteWhisperEngine.wavData(samples: [0, 1, -1, 2])
        let bytes = Array(data.dropFirst(44))
        let samples = (0..<bytes.count / 2).map { i -> Int16 in
            Int16(bitPattern: UInt16(bytes[i * 2]) | (UInt16(bytes[i * 2 + 1]) << 8))
        }
        XCTAssertEqual(samples, [0, 32_767, -32_768, 32_767])
    }
}
