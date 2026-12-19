// DictusCore/Sources/DictusCore/Kowalski/FallbackPolishEngine.swift
// KOWALSKI: a polish engine that tries the remote LLM first, then Apple FM.
import Foundation

/// Tries `primary` and, on any error, `fallback` — so a dictation gets Apple
/// Foundation Models polish while ws01 is off, instead of raw text.
///
/// WHY a wrapper and not a change to `PolishService`: the service's engine
/// choice feeds the availability gate, metrics and the polish record's
/// `engine` field; a wrapper keeps all of those seeing one engine, and the
/// labelled call reports whichever half actually wrote the text.
public struct FallbackPolishEngine: PolishEngineProtocol {

    public let identifier = "kowalski-llm-fallback"

    private let primary: any PolishEngineProtocol
    private let fallback: (any PolishEngineProtocol)?

    public init(primary: any PolishEngineProtocol, fallback: (any PolishEngineProtocol)?) {
        self.primary = primary
        self.fallback = fallback
    }

    public func polish(raw: String,
                       targetLanguage: SupportedLanguage,
                       task: PolishTask) async throws -> String {
        do {
            return try await primary.polish(raw: raw, targetLanguage: targetLanguage, task: task)
        } catch {
            guard let fallback else { throw error }
            return try await fallback.polish(raw: raw, targetLanguage: targetLanguage, task: task)
        }
    }

    public func polishLabelled(raw: String,
                               targetLanguage: SupportedLanguage,
                               task: PolishTask,
                               sourceLanguageCode: String?) async throws -> PolishEngineOutput {
        do {
            return try await primary.polishLabelled(raw: raw, targetLanguage: targetLanguage,
                                                    task: task, sourceLanguageCode: sourceLanguageCode)
        } catch {
            guard let fallback else { throw error }
            return try await fallback.polishLabelled(raw: raw, targetLanguage: targetLanguage,
                                                     task: task, sourceLanguageCode: sourceLanguageCode)
        }
    }

    public func prewarm(task: PolishTask, targetLanguage: SupportedLanguage) async {
        await primary.prewarm(task: task, targetLanguage: targetLanguage)
        await fallback?.prewarm(task: task, targetLanguage: targetLanguage)
    }

    public func contextFit(input: String,
                           targetLanguage: SupportedLanguage,
                           task: PolishTask) -> PolishContextFit {
        // The primary decides: it is what runs first, and a remote window is
        // not the on-device model's.
        primary.contextFit(input: input, targetLanguage: targetLanguage, task: task)
    }

    public func inputLanguageSupport(countedCodes: Set<String>) -> PolishInputLanguageSupport {
        primary.inputLanguageSupport(countedCodes: countedCodes)
    }

    public func failureReason(for error: Error) -> PolishFailureReason {
        primary.failureReason(for: error)
    }
}
