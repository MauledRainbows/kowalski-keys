// DictusApp/Audio/RemoteWhisperEngine.swift
// KOWALSKI: STT engine that sends the recording to the owner's ws01 Whisper server.
import DictusCore
import Foundation

/// The ws01 Whisper server as one of the app's engines (#2.2).
///
/// WHY AN ADAPTER: `TranscriptionService` dispatches to a `SpeechModelProtocol`,
/// and every engine after `transcribe` (vocabulary, polish, Smart Modes, History)
/// is the app's usual pipeline. This class reshapes the app's 16 kHz Float32
/// recording into a 16 kHz mono Int16 WAV, POSTs it to `/v1/transcribe`, and
/// hands back the text. Nothing is loaded or warmed in this process: the model
/// runs on ws01, so `prepare` and `runWarmInference` are no-ops, exactly like
/// `AppleSpeechEngine`.
///
/// WHY a WAV body rather than raw PCM: the server's exact content type is a
/// detail of ws01; a self-describing RIFF/WAV container is unambiguous on both
/// sides and costs 44 bytes.
final class RemoteWhisperEngine: SpeechModelProtocol {
    let engineName = "ws01-whisper"

    private let client: KowalskiHTTPClient

    init(client: KowalskiHTTPClient = KowalskiHTTPClient()) {
        self.client = client
    }

    var isReady: Bool { KowalskiServerSettings.isConfigured }

    /// The model lives on ws01; there is nothing to load here.
    func prepare(modelIdentifier: String) async throws {}

    /// No Neural Engine specialization of Dictus's to pay (#426): ws01 owns it.
    func runWarmInference() async throws {}

    func transcribe(audioSamples: [Float], language: String?) async throws -> SpeechTranscription {
        guard !audioSamples.isEmpty else { throw TranscriptionError.emptyAudio }

        let settings = KowalskiServerSettings
        guard settings.isConfigured else {
            throw TranscriptionError.transcriptionFailed("ws01 server not configured")
        }

        guard let url = KowalskiHTTPClient.url(base: settings.serverURL, path: "/v1/transcribe") else {
            throw TranscriptionError.transcriptionFailed("ws01 server URL invalid")
        }
        let body = Self.wavData(samples: audioSamples)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(settings.serverToken)", forHTTPHeaderField: "Authorization")
        if let language {
            request.setValue(language, forHTTPHeaderField: "X-Dictus-Language")
        }
        request.httpBody = body

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard (200..<300).contains(status) else {
                throw TranscriptionError.transcriptionFailed("ws01 http\(status)")
            }
            struct Transcription: Decodable { let text: String }
            guard let decoded = try? JSONDecoder().decode(Transcription.self, from: data),
                  !decoded.text.isEmpty else {
                throw TranscriptionError.noSpeechDetected(context: "empty ws01 transcription")
            }
            return SpeechTranscription(text: decoded.text, confidence: nil, language: language)
        } catch TranscriptionError {
            throw $0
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
            appendU16(UInt16(clamped < 0 ? clamped * 32_768 : clamped * 32_767))
        }
        return data
    }
}
