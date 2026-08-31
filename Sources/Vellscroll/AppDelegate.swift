import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: StatusItemController?
    private var reportTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = StatusItemController()

        // Any settings change may mean the tap should start or stop.
        SettingsStore.shared.onChange = { _ in
            ScrollTap.shared.syncWithSettings()
        }

        startReporting()

        if AccessibilityPermission.isTrusted {
            ScrollTap.shared.syncWithSettings()
            Diagnostics.run()
        } else {
            statusItem?.showOnboarding()
            Diagnostics.run()
            AccessibilityPermission.waitForGrant {
                ScrollTap.shared.syncWithSettings()
                Diagnostics.run()
            }
        }
    }

    /// Refresh the report periodically so "is it actually intercepting" can be
    /// answered from outside the app, without needing the menu open.
    private func startReporting() {
        reportTask?.cancel()
        reportTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                Diagnostics.run()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        reportTask?.cancel()
        // Leaving a tap installed would keep inverting scroll after the app
        // is gone, which looks exactly like a broken mouse.
        ScrollTap.shared.stop()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
