import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = StatusItemController()

        // Any settings change may mean the tap should start or stop.
        SettingsStore.shared.onChange = { _ in
            ScrollTap.shared.syncWithSettings()
        }

        if AccessibilityPermission.isTrusted {
            ScrollTap.shared.syncWithSettings()
        } else {
            statusItem?.showOnboarding()
            AccessibilityPermission.waitForGrant {
                ScrollTap.shared.syncWithSettings()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Leaving a tap installed would keep inverting scroll after the app
        // is gone, which looks exactly like a broken mouse.
        ScrollTap.shared.stop()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
