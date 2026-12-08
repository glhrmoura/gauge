import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var onTerminate: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        onTerminate?()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct GaugeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Gauge") {
            ContentView()
                .environment(model)
                .frame(minWidth: 1080, minHeight: 720)
                .preferredColorScheme(.dark)
                .task {
                    delegate.onTerminate = { [model] in MainActor.assumeIsolated { model.shutdown() } }
                    await Permissions.requestAtLaunch()
                    await model.boot()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 820)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Analyze") { model.analyze() }
                    .keyboardShortcut("r")
                    .disabled(model.isRunning)
            }
        }
    }
}
