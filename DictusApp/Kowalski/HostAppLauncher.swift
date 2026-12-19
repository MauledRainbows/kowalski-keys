// DictusApp/Kowalski/HostAppLauncher.swift
import Foundation

enum HostAppLauncher {
    /// KOWALSKI: private API, sideload only. Returns true if iOS accepted the request.
    static func open(bundleID: String) -> Bool {
        guard let cls = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
              let ws = cls.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject
        else { return false }
        let sel = NSSelectorFromString("openApplicationWithBundleID:")
        guard ws.responds(to: sel) else { return false }
        let result = ws.perform(sel, with: bundleID)
        return result != nil
    }
}
