// DictusCore/Sources/DictusCore/Kowalski/KowalskiServerSettings.swift
// KOWALSKI: shared settings for the owner's ws01 server (Whisper + LLM).
import Foundation

/// The ws01 server settings, in the App Group so DictusApp and DictusKeyboard
/// read the same values. The user types the URL and token into Settings;
/// neither is ever stored in the repo.
public enum KowalskiServerSettings {
    // Namespaced keys so a future upstream key cannot collide.
    public static let serverURLKey = "kowalski.server.url"
    public static let serverTokenKey = "kowalski.server.token"
    public static let remoteWhisperEnabledKey = "kowalski.remoteWhisper.enabled"
    public static let remotePolishEnabledKey = "kowalski.remotePolish.enabled"

    /// Base URL the user typed in Settings, e.g. `https://host.tailnet.ts.net:8449`.
    /// Empty when unset.
    public static var serverURL: String {
        get { AppGroup.defaults.string(forKey: serverURLKey) ?? "" }
        set { AppGroup.defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: serverURLKey) }
    }

    /// Bearer token for every request to the server. Empty when unset.
    public static var serverToken: String {
        get { AppGroup.defaults.string(forKey: serverTokenKey) ?? "" }
        set { AppGroup.defaults.set(newValue, forKey: serverTokenKey) }
    }

    /// Route dictation to ws01 Whisper before the on-device model.
    public static var remoteWhisperEnabled: Bool {
        get { AppGroup.defaults.object(forKey: remoteWhisperEnabledKey) == nil
            ? true
            : AppGroup.defaults.bool(forKey: remoteWhisperEnabledKey) }
        set { AppGroup.defaults.set(newValue, forKey: remoteWhisperEnabledKey) }
    }

    /// Route polish to ws01's LLM instead of Apple Foundation Models.
    public static var remotePolishEnabled: Bool {
        get { AppGroup.defaults.object(forKey: remotePolishEnabledKey) == nil
            ? true
            : AppGroup.defaults.bool(forKey: remotePolishEnabledKey) }
        set { AppGroup.defaults.set(newValue, forKey: remotePolishEnabledKey) }
    }

    /// A usable server is one with a valid https:// base URL and a non-empty token.
    public static var isConfigured: Bool {
        guard !serverToken.isEmpty else { return false }
        guard let url = URL(string: serverURL), url.scheme == "https", url.host != nil else {
            return false
        }
        return true
    }
}
