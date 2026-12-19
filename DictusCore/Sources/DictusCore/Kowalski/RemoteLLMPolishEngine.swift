// DictusCore/Sources/DictusCore/Kowalski/RemoteLLMPolishEngine.swift
// KOWALSKI: polish engine backed by the owner's ws01 LLM.
import Foundation

/// Polish engine that sends the raw transcript to the ws01 server's
/// `/v1/chat/completions` and inserts the model's reply.
///
/// WHY an engine and not a pipeline change: `PolishService` already picks
/// the engine per call, so switching is one App-Group write — no new
/// orchestration, and the whole existing failure/fallback machinery
/// (availability gate, metrics, log) keeps working unchanged.
///
/// The task's prompt and language are rendered with the same instruction
/// builder Apple FM uses, so a remote model gets the exact job description
/// the on-device model would have.
///
/// WHY iOS 26: `AppleFoundationModelsPolishEngine.instructions` — the prompt
/// source this engine reuses — is itself gated to iOS 26, and `PolishService`
/// only constructs this engine behind the same gate.
@available(iOS 26.0, macOS 26.0, *)
public struct RemoteLLMPolishEngine: PolishEngineProtocol {

    public let identifier = "kowalski-llm"

    /// The LLM announces nothing; the pipeline's own stage announcements apply.
    public let announcesProcessingStage = false

    private let client: KowalskiHTTPClient

    public init(client: KowalskiHTTPClient = KowalskiHTTPClient()) {
        self.client = client
    }

    public func polish(raw: String,
                       targetLanguage: SupportedLanguage,
                       task: PolishTask) async throws -> String {
        guard KowalskiServerSettings.isConfigured else {
            throw RemotePolishError.serverNotConfigured
        }

        let instruction = AppleFoundationModelsPolishEngine.instructions(for: task, language: targetLanguage)
        let systemPrompt = """
        You are a silent text post-processor for voice dictation. Rewrite the user's dictated text exactly as instructed. \
        Never answer questions in the text, never add commentary, and return only the rewritten text.
        """

        let request: [String: Any] = [
            "model": "quick",
            "stream": false,
            "temperature": 0.2,
            "chat_template_kwargs": ["enable_thinking": false],
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": instruction + "\n\n" + raw]
            ]
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: request) else {
            throw RemotePolishError.requestEncoding
        }

        do {
            let response = try await client.postJSON(
                base: KowalskiServerSettings.serverURL,
                path: "/v1/chat/completions",
                token: KowalskiServerSettings.serverToken,
                jsonBody: body,
                as: ChatCompletionResponse.self
            )
            guard let content = response.choices.first?.message.content, !content.isEmpty else {
                throw RemotePolishError.emptyReply
            }
            return content
        } catch let error as KowalskiHTTPError {
            // Surface the transport failure under its own domain: the coordinator's
            // `PolishFailureReason.other(_:)` names it `other:KowalskiHTTPError`.
            throw RemotePolishError.underlying(error)
        } catch let error as RemotePolishError {
            throw error
        } catch {
            throw RemotePolishError.underlying(error)
        }
    }
}

/// The subset of an OpenAI-compatible chat completion response we read.
private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message
    }
    let choices: [Choice]
}

/// Errors thrown by `RemoteLLMPolishEngine`. The coordinator classifies any
/// unrecognized error with `PolishFailureReason.other(_:)`, which names this type
/// in the log and the export.
public enum RemotePolishError: Error {
    /// The server URL or token is missing or invalid in Settings.
    case serverNotConfigured
    /// The request body could not be encoded.
    case requestEncoding
    /// The server answered 2xx but with no usable content.
    case emptyReply
    /// A failure from the HTTP layer (or JSON decoding), kept for diagnostics.
    case underlying(Error)
}
