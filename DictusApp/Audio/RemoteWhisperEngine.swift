// DictusApp/Audio/RemoteWhisperEngine.swift
// KOWALSKI: STT engine that sends the recording to the owner's ws01 Whisper server.
import DictusCore
import Foundation

/// The ws01 Whisper server as a dictation source (#2.2).
///
/// WHY AN ADAPTER: `TranscriptionService` dispatches to a `SpeechModelProtocol`,
/// and every engine after `transcribe` (vocabulary, polish, Smart Modes, History)
/// is the app's usual pipeline. This class reshapes the app's 16 kHz Float32
/// recording into a 16 kHz mono Int16 WAV, POSTs it to ws01's
/// `/v1/audio/transcriptions` as multipart/form-data, and hands back the text.
/// Nothing is loaded or warmed in this process: the model runs on ws01, so
/// `prepare` and `runWarmInference` are no-ops, exactly like `AppleSpeechEngine`.
///
/// WHY a WAV body rather than raw PCM: a self-describing RIFF/WAV container is
/// unambiguous to the server's audio decoder and costs 44 bytes.
final class RemoteWhisperEngine: SpeechModelProtocol {
    let engineName = "ws01-whisper"

    /// The remote request's budget. ws01 dual-boots Windows and is often off;
    /// a hung request must not hold the dictation path.
    static let requestTimeout: TimeInterval = 12

    /// The reachability probe's budget, and how long its answer is trusted.
    static let healthTimeout: TimeInterval = 1.5
    private static var healthCache: (reachable: Bool, at: Date)?

    init() {}

    var isReady: Bool { KowalskiServerSettings.isConfigured }

    /// The model lives on ws01; there is nothing to load here.
    func prepare(modelIdentifier: String) async throws {}

    /// No Neural Engine specialization of Dictus's to pay (#426): ws01 owns it.
    func runWarmInference() async throws {}

    /// Whether ws01 answers `/health` right now, cached for 60 s so a dictation
    /// burst pays the probe once. A probe failure reads as unreachable: the
    /// caller falls back to the on-device engine.
    static func isReachable(force: Bool = false) async -> Bool {
        let now = Date()
        if !force, let cache = healthCache, now.timeIntervalSince(cache.at) < 60 {
            return cache.reachable
        }
        guard KowalskiServerSettings.isConfigured,
              let url = KowalskiHTTPClient.url(base: KowalskiServerSettings.serverURL, path: "/health") else {
            healthCache = (false, now)
            return false
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = healthTimeout
        request.setValue("Bearer \(KowalskiServerSettings.serverToken)", forHTTPHeaderField: "Authorization")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            let reachable = (200..<300).contains(code)
            healthCache = (reachable, now)
            return reachable
        } catch {
            healthCache = (false, now)
            return false
        }
    }

    func transcribe(audioSamples: [Float], language: String?) async throws -> SpeechTranscription {
        guard !audioSamples.isEmpty else { throw TranscriptionError.emptyAudio }
        guard KowalskiServerSettings.isConfigured else {
            throw TranscriptionError.transcriptionFailed("ws01 server not configured")
        }
        guard let url = KowalskiHTTPClient.url(base: KowalskiServerSettings.serverURL, path: "/v1/audio/transcriptions") else {
            throw TranscriptionError.transcriptionFailed("ws01 server URL invalid")
        }

        let wav = Self.wavData(samples: audioSamples)
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n")
        append("Content-Type: audio/wav\r\n\r\n")
        body.append(wav)
        append("\r\n--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"response_format\"\r\n\r\n")
        append("json\r\n")
        if let language {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"language\"\r\n\r\n")
            append(language)
            append("\r\n")
        }
        append("--\(boundary)--\r\n")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.requestTimeout
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(KowalskiServerSettings.serverToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = body

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard (200..<300).contains(status) else {
                throw TranscriptionError.transcriptionFailed("ws01 http\(status)")
            }
            struct Transcription: Decodable { let text: String }
            guard let decoded = try? JSONDecoder().decode(Transcription.self, from: data) else {
                throw TranscriptionError.transcriptionFailed("ws01 bad JSON")
            }
            let text = decoded.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                throw TranscriptionError.noSpeechDetected(context: "empty ws01 transcription")
            }
            return SpeechTranscription(text: text, confidence: nil, language: language)
        } catch let error as TranscriptionError {
            throw error
        } catch {
            throw TranscriptionError.transcriptionFailed(LoggedError.domainAndCode(error))
        }
    }

    /// 16 kHz mono Int16 little-endian PCM in a minimal RIFF/WAV container.
    static func wavData(samples: [Float]) -> Data {
        let byteRate = 16_000 * 2
        let dataSize = samples.count * 2
        var data = Data(capacity: 44 + dataSize)
        func appendASCII(_ string: String) { data.append(Data(string.utf8)) }
        func appendU32(_ value: UInt32) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func appendU16(_ value: UInt16) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        appendASCII("RIFF")
        appendU32(UInt32(36 + dataSize))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendU32(16)                    // fmt chunk size: PCM
        appendU16(1)                     // audio format: PCM
        appendU16(1)                     // channels: mono
        appendU32(16_000)                // sample rate
        appendU32(UInt32(byteRate))      // byte rate
        appendU16(2)                     // block align
        appendU16(16)                    // bits per sample
        appendASCII("data")
        appendU32(UInt32(dataSize))
        for sample in samples {
            let clamped = max(-1, min(1, sample))
            let v = Int16(clamped < 0 ? clamped * 32_768 : clamped * 32_767)
            appendU16(UInt16(bitPattern: v))
        }
        return data
    }
}
