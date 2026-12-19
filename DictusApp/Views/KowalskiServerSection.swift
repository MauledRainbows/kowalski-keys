// DictusApp/Views/KowalskiServerSection.swift
// KOWALSKI: the owner's ws01 server, as a settings section (Task 2.3).
import SwiftUI
import DictusCore

/// The ws01 server section: base URL, bearer token, and the two engine toggles.
///
/// WHY its own file: one responsibility — the remote server's configuration.
/// `SettingsView` composes it into Settings, which keeps the main view within
/// its length budget and the section testable on its own.
///
/// Strings are verbatim, not catalogue entries: this is a personal-fork section,
/// and nobody but the owner reads it (same convention as `ProTrialDebugSection`).
struct KowalskiServerSection: View {
    @AppStorage(KowalskiServerSettings.serverURLKey, store: UserDefaults(suiteName: AppGroup.identifier))
    private var serverURL: String = ""

    @AppStorage(KowalskiServerSettings.serverTokenKey, store: UserDefaults(suiteName: AppGroup.identifier))
    private var serverToken: String = ""

    @AppStorage(KowalskiServerSettings.remoteWhisperEnabledKey, store: UserDefaults(suiteName: AppGroup.identifier))
    private var remoteWhisperEnabled = true

    @AppStorage(KowalskiServerSettings.remotePolishEnabledKey, store: UserDefaults(suiteName: AppGroup.identifier))
    private var remotePolishEnabled = true

    @State private var testResult = ""

    var body: some View {
        Section {
            TextField("https://<host>.ts.net:8449" as String, text: $serverURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Bearer token" as String, text: $serverToken)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button {
                Task {
                    let ok = await RemoteWhisperEngine.isReachable(force: true)
                    testResult = ok ? "✅ ws01 reachable" : "❌ not reachable"
                }
            } label: {
                Text(verbatim: "Test connection")
            }
            if !testResult.isEmpty {
                Text(verbatim: testResult)
                    .font(.dictusCaption)
                    .foregroundColor(.secondary)
            }
            Toggle(isOn: $remoteWhisperEnabled) {
                Text(verbatim: "Use ws01 for transcription")
            }
            Toggle(isOn: $remotePolishEnabled) {
                Text(verbatim: "Use ws01 for polish")
            }
        } header: {
            Text(verbatim: "ws01 server (Kowalski)")
        } footer: {
            Text(verbatim: statusFooter)
        }
    }

    private var statusFooter: String {
        let parsed = URL(string: normalizedURL)
        guard let parsed, parsed.scheme == "https", !serverToken.isEmpty else {
            return "Not configured: enter an https base URL and a bearer token. Until then, the on-device engines are used."
        }
        var lines: [String] = []
        lines.append("Configured: \(normalizedURL)")
        lines.append(remoteWhisperEnabled ? "Transcription: ws01" : "Transcription: on-device")
        lines.append(remotePolishEnabled ? "Polish: ws01" : "Polish: on-device")
        return lines.joined(separator: "\n")
    }

    private var normalizedURL: String {
        var value = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }
}
