import Foundation

/// Removes Yappa's user data, configuration, logs, and downloaded models stored outside the app bundle.
public enum UninstallCleanup {
    /// All directories and files created by Yappa outside the app bundle.
    public static func targets(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        appSupport: URL = URL.applicationSupportDirectory
    ) -> [URL] {
        [
            appSupport.appending(path: "yappa"),
            appSupport.appending(path: "Yappa"),
            appSupport.appending(path: "FluidAudio"),
            home.appending(path: ".config/yappa"),
            home.appending(path: "Library/Logs/yappa.log"),
            home.appending(path: "Library/Preferences/\(Service.label).plist"),
        ]
    }

    /// Deletes all existing target paths and returns the ones that were removed.
    @discardableResult
    public static func removeAll(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        appSupport: URL = URL.applicationSupportDirectory,
        defaults: UserDefaults? = nil,
        deleteKeychain: Bool? = nil
    ) throws -> [URL] {
        let fm = FileManager.default
        let isRealHome = home == fm.homeDirectoryForCurrentUser
        var removed: [URL] = []
        for url in targets(home: home, appSupport: appSupport) {
            guard fm.fileExists(atPath: url.path) else { continue }
            try fm.removeItem(at: url)
            removed.append(url)
        }
        if isRealHome {
            for link in CommandInstall.folders().map({ $0.appending(path: "yappa") }) {
                guard let target = try? fm.destinationOfSymbolicLink(atPath: link.path),
                    target.hasSuffix("/Yappa.app/Contents/MacOS/yappa")
                else { continue }
                try fm.removeItem(at: link)
                removed.append(link)
            }
        }
        if let defaults {
            defaults.removeObject(forKey: "walkthrough.shown")
            defaults.synchronize()
        } else if isRealHome {
            UserDefaults.standard.removeObject(forKey: "walkthrough.shown")
            UserDefaults.standard.removePersistentDomain(forName: Service.label)
            if let bundleID = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: bundleID)
            }
            UserDefaults.standard.synchronize()
        }
        if deleteKeychain ?? isRealHome {
            KeychainKey.delete()
        }
        return removed
    }
}
