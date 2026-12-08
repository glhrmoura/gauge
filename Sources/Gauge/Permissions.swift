import AppKit
import CoreServices

enum Permissions {
    private static let automationTargets = ["com.apple.finder", "com.apple.systemevents"]

    static func requestAtLaunch() async {
        await Task.detached(priority: .userInitiated) {
            touchProtectedFolders()
            for bundleID in automationTargets { requestAutomation(of: bundleID) }
        }.value
    }

    private static func touchProtectedFolders() {
        let manager = FileManager.default
        let folders: [FileManager.SearchPathDirectory] = [.documentDirectory, .desktopDirectory, .downloadsDirectory]
        for folder in folders {
            guard let url = manager.urls(for: folder, in: .userDomainMask).first else { continue }
            _ = try? manager.contentsOfDirectory(atPath: url.path)
        }
    }

    private static func requestAutomation(of bundleID: String) {
        if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.addsToRecentItems = false
            let semaphore = DispatchSemaphore(value: 0)
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in semaphore.signal() }
            _ = semaphore.wait(timeout: .now() + 5)
        }
        var target = AEAddressDesc()
        let status = bundleID.withCString { pointer in
            AECreateDesc(typeApplicationBundleID, pointer, strlen(pointer), &target)
        }
        guard status == noErr else { return }
        defer { AEDisposeDesc(&target) }
        _ = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, true)
    }
}
